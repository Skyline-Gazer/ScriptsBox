#!/bin/sh
# Actual installation and update in a disposable Alpine OpenRC VM.
set -eu
umask 077
cd "$(dirname "$0")/.."
test "$(id -u)" = 0
test -f /etc/alpine-release
rc-status >/dev/null
apk add --no-cache expect curl ca-certificates jq python3
echo "SCRIPTSBOX_STAGE=install"
expect <<'TCL'
log_user 0
set timeout 300
expect_before timeout {exit 1}
spawn sh init.sh install
expect "Public IPv4 address or DNS hostname:"
send "127.0.0.1\r"
expect "External TCP port assigned by provider:"
send "20876\r"
expect "Internal TCP listen port"
send "\r"
expect {
    "IPv6 address to advertise" {send "\r"; exp_continue}
    "REALITY SNI hostname" {send "\r"}
    "No candidate passed" {exit 1}
    eof {exit 1}
}
expect "Xray release tag"
send "v26.7.11\r"
expect "Confirm fresh installation?"
send "y\r"
expect "Display private import URL now?"
send "n\r"
expect eof
set result [wait]
exit [lindex $result 3]
TCL
echo "SCRIPTSBOX_STAGE=verify-install"
rc-service xray status >/dev/null
rc-update show default | grep -q xray
/usr/local/bin/xray run -test -config /etc/xray/config.json >/dev/null 2>&1
test "$(stat -c '%a' /root/xray-client.txt)" = 600
test "$(stat -c '%a' /etc/xray/config.json)" = 640
test "$(id -u xray)" != 0
echo "SCRIPTSBOX_XRAY_BEFORE=26.7.11"
/usr/local/bin/xray version | head -n 1 | grep -q '26.7.11'
tmp=$(mktemp -d)
client_pid=""
http_pid=""
cleanup() {
    [ -z "$client_pid" ] || kill "$client_pid" 2>/dev/null || :
    [ -z "$http_pid" ] || kill "$http_pid" 2>/dev/null || :
    rm -rf "$tmp"
}
trap cleanup EXIT
cp /etc/xray/config.json "$tmp/server.before"
cp /root/xray-client.txt "$tmp/link.before"
mkdir "$tmp/www"
printf 'scriptsbox-e2e\n' > "$tmp/www/index.html"
python3 -m http.server 18080 --bind 127.0.0.1 --directory "$tmp/www" >/dev/null 2>&1 &
http_pid=$!
echo "SCRIPTSBOX_STAGE=verify-http-fixture"
i=0
while :; do
    kill -0 "$http_pid"
    if result=$(curl -fsS --max-time 2 --noproxy '*' http://127.0.0.1:18080/ 2>/dev/null) &&
       [ "$result" = scriptsbox-e2e ]; then break; fi
    i=$((i+1))
    [ "$i" -lt 10 ] || { echo "SCRIPTSBOX_HTTP_FIXTURE=FAIL"; exit 1; }
    sleep 1
done
# Public HTTPS target: Xray Freedom deliberately blocks private/loopback
# destinations for VLESS inbound traffic, and GitHub-hosted runners have no
# public ingress, so no controlled endpoint inside CI is reachable through the
# installed outbound. example.com is the IANA reserved documentation endpoint;
# failures are reported separately from proxy failures and still fail the test.
public_url=https://example.com/
echo "SCRIPTSBOX_STAGE=verify-public-fixture"
if ! curl -fsS --retry 2 --max-time 15 --noproxy '*' "$public_url" > "$tmp/public.html" 2>"$tmp/direct.err"; then
    echo "SCRIPTSBOX_EXTERNAL_DEPENDENCY=DIRECT_HTTPS_UNREACHABLE"
    exit 1
fi
if ! grep -q 'Example Domain' "$tmp/public.html"; then
    echo "SCRIPTSBOX_EXTERNAL_DEPENDENCY=UNEXPECTED_RESPONSE"
    exit 1
fi
link=$(head -n 1 /root/xray-client.txt)
password=$(printf '%s\n' "$link" | sed -n 's/.*&pbk=\([^&]*\)&.*/\1/p')
test -n "$password"
jq --arg password "$password" '
  .inbounds[0] as $i |
  {log:{loglevel:"info"},inbounds:[{listen:"127.0.0.1",port:10808,protocol:"socks",settings:{auth:"noauth"}}],
  outbounds:[{protocol:"vless",settings:{vnext:[{address:"127.0.0.1",port:$i.port,users:[{id:$i.settings.clients[0].id,encryption:"none",flow:"xtls-rprx-vision"}]}]},
  streamSettings:{network:"raw",security:"reality",realitySettings:{fingerprint:"chrome",serverName:$i.streamSettings.realitySettings.serverNames[0],password:$password,shortId:$i.streamSettings.realitySettings.shortIds[0]}}}]}
' /etc/xray/config.json > "$tmp/client.json"
echo "SCRIPTSBOX_STAGE=validate-client"
if ! /usr/local/bin/xray run -test -config "$tmp/client.json" >"$tmp/client-validation.log" 2>&1; then
    echo "SCRIPTSBOX_CLIENT_CONFIG=INVALID"
    exit 1
fi
/usr/local/bin/xray run -config "$tmp/client.json" >"$tmp/client.log" 2>&1 &
client_pid=$!
diagnose_client() {
    if kill -0 "$client_pid" 2>/dev/null; then
        echo "SCRIPTSBOX_CLIENT_PROCESS=RUNNING"
    else
        echo "SCRIPTSBOX_CLIENT_PROCESS=EXITED"
    fi
    # Report only fixed categories, never configuration, credentials or raw logs.
    if grep -Eiq 'authentication failed|verification failed|invalid connection|reality.*failed' "$tmp/client.log"; then
        echo "SCRIPTSBOX_CLIENT_ERROR=REALITY_AUTH_OR_HANDSHAKE"
    fi
    if grep -Eiq 'connection refused|failed to dial|failed to find an available destination' "$tmp/client.log"; then
        echo "SCRIPTSBOX_CLIENT_ERROR=CONNECTION_FAILED"
    fi
    if grep -Eiq 'timeout|deadline exceeded' "$tmp/client.log"; then
        echo "SCRIPTSBOX_CLIENT_ERROR=TIMEOUT"
    fi
}
probe() {
    i=0
    while [ "$i" -lt 5 ]; do
        kill -0 "$client_pid" 2>/dev/null || { diagnose_client; return 1; }
        if curl -fsS --max-time 15 --noproxy '' --socks5-hostname 127.0.0.1:10808 "$public_url" >"$tmp/proxy.html" 2>"$tmp/proxy.err"; then
            if grep -q 'Example Domain' "$tmp/proxy.html"; then
                echo "SCRIPTSBOX_PUBLIC_PROXY=PASS"
                return 0
            fi
            echo "SCRIPTSBOX_PUBLIC_PROXY=UNEXPECTED_RESPONSE"
        else
            rc=$?
            echo "SCRIPTSBOX_CURL_EXIT=$rc"
        fi
        i=$((i+1))
        sleep 2
    done
    diagnose_client
    return 1
}
verify_private_block() {
    # The direct fixture is reachable but the proxy must not expose it.
    curl -fsS --max-time 3 --noproxy '*' http://127.0.0.1:18080/ | grep -qx scriptsbox-e2e
    if curl -fsS --max-time 5 --noproxy '' --socks5-hostname 127.0.0.1:10808 http://127.0.0.1:18080/ >"$tmp/private-proxy.html" 2>"$tmp/private-proxy.err"; then
        echo "SCRIPTSBOX_PRIVATE_PROXY=UNEXPECTED_SUCCESS"
        return 1
    fi
    # A failed private request alone is not proof of a working proxy.
    # Bracket it with a successful public request.
    probe
    echo "SCRIPTSBOX_PRIVATE_PROXY=BLOCKED"
}
echo "SCRIPTSBOX_STAGE=proxy-before-update"
probe
verify_private_block
echo "SCRIPTSBOX_STAGE=update"
expect <<'TCL'
log_user 0
set timeout 300
expect_before timeout {exit 1}
spawn sh init.sh update
expect "Xray release tag"
send "v26.9.9\r"
expect "Replace Xray binary and restart service?"
send "y\r"
expect eof
set result [wait]
exit [lindex $result 3]
TCL
cmp -s "$tmp/server.before" /etc/xray/config.json
cmp -s "$tmp/link.before" /root/xray-client.txt
rc-service xray status >/dev/null
/usr/local/bin/xray version | head -n 1 | grep -q '26.9.9'
echo "SCRIPTSBOX_XRAY_AFTER=26.9.9"
echo "SCRIPTSBOX_STAGE=proxy-after-update"
probe
verify_private_block
echo "SCRIPTSBOX_STAGE=reject-reinstall"
expect <<'TCL'
log_user 0
set timeout 30
expect_before timeout {exit 1}
spawn sh init.sh install
expect eof
set result [wait]
if {[lindex $result 3] == 0} {exit 1}
exit 0
TCL
cmp -s "$tmp/server.before" /etc/xray/config.json
cmp -s "$tmp/link.before" /root/xray-client.txt
probe
echo "SCRIPTSBOX_STAGE=passed"
