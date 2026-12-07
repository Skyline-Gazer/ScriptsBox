#!/bin/sh
# NATVPS_Init: interactive install and maintenance for Alpine Linux / OpenRC.
set -eu
umask 077

BIN=/usr/local/bin/xray
CONF=/etc/xray
SERVICE=/etc/init.d/xray
CLIENT=/root/xray-client.txt
LOCK=/run/natvps-init.lock

die() { printf 'ERROR: %s\n' "$*" >&2; exit 1; }
usage() {
    cat <<'EOF'
Usage: sh init.sh [install|probe|network|reconfigure|update|self-update|status|link|--help]
  install       Interactive fresh installation (default, root + terminal)
  probe         Detect IPv4/IPv6 egress and test candidate SNI hosts
  network       Enable dual-stack listener and optionally add an IPv6 link
  reconfigure   Change only SNI on an existing managed installation
  update        Update Xray binary in place, with rollback
  self-update   Update this script from repository main
  status    Show Xray version, OpenRC status and TCP listeners
  link      Print the private VLESS import URL (root only)
  --help    Show this help
EOF
}
[ "$#" -le 1 ] || { usage >&2; exit 2; }
case "$#" in 0) set -- install ;; esac
case "$1" in
    -h|--help|help) usage; exit 0 ;;
    status)
        "$BIN" version
        rc-service xray status
        netstat -lnt
        exit 0 ;;
    link)
        [ "$(id -u)" = 0 ] || die "Run as root."
        cat "$CLIENT"
        exit 0 ;;
    install|probe|network|reconfigure|update|self-update) action=$1 ;;
    *) usage >&2; exit 2 ;;
esac

[ "$(id -u)" = 0 ] || die "Run as root."
[ -f /etc/alpine-release ] || die "Alpine Linux is required."
command -v rc-service >/dev/null && command -v rc-update >/dev/null ||
    die "OpenRC is required."
[ -t 0 ] && [ -t 1 ] || die "Download this script, then run it in an interactive terminal."
case "$(uname -m)" in
    x86_64) arch=64 ;;
    aarch64) arch=arm64-v8a ;;
    *) die "Only x86_64 and aarch64 are supported." ;;
esac

# Accept only DNS names / IPv4-style host strings, not URLs or IPv6 literals.
valid_host() {
    printf '%s\n' "$1" | grep -Eq '^[A-Za-z0-9]([A-Za-z0-9.-]*[A-Za-z0-9])?$' &&
        [ "${#1}" -le 253 ] && ! printf '%s\n' "$1" | grep -q '\.\.'
}
normalize_port() {
    case "$1" in ''|*[!0-9]*) return 1 ;; esac
    [ "${#1}" -le 5 ] || return 1
    awk -v p="$1" 'BEGIN { if (p < 1 || p > 65535) exit 1; printf "%d", p }'
}

# Direct IPv4/IPv6 HTTPS probes send no node credentials.
deps() { apk add --no-cache curl ca-certificates openssl unzip jq; }
trace_family() {
    curl "-$1" -fsS --noproxy '*' --connect-timeout 4 --max-time 8 \
        https://www.cloudflare.com/cdn-cgi/trace
}
detect_network() {
    trace4=$(trace_family 4 2>/dev/null) || trace4=''
    trace6=$(trace_family 6 2>/dev/null) || trace6=''
    ip4=$(printf '%s\n' "$trace4" | awk -F= '$1=="ip" && $2 ~ /^[0-9.]+$/ {print $2; exit}')
    ip6=$(printf '%s\n' "$trace6" | awk -F= '$1=="ip" && $2 ~ /^[0-9A-Fa-f:]+$/ && $2 ~ /:/ {print $2; exit}')
    country4=$(printf '%s\n' "$trace4" | awk -F= '$1=="loc" && $2 ~ /^[A-Z][A-Z]$/ {print $2; exit}')
    country6=$(printf '%s\n' "$trace6" | awk -F= '$1=="loc" && $2 ~ /^[A-Z][A-Z]$/ {print $2; exit}')
    net4=0; net6=0
    [ -z "$ip4" ] || net4=1
    [ -z "$ip6" ] || net6=1
    printf '\nIPv4 egress: %s (%s)\nIPv6 egress: %s (%s)\n' \
        "${ip4:-UNVERIFIED}" "${country4:-UNKNOWN}" "${ip6:-UNVERIFIED}" "${country6:-UNKNOWN}" >&2
    case "$net4:$net6" in
        1:1) echo 'Network: DUAL-STACK egress verified.' >&2 ;;
        1:0) echo 'Network: IPv4 verified; IPv6 unverified.' >&2 ;;
        0:1) echo 'Network: IPv6 verified; IPv4 unverified (NAT ingress is separate).' >&2 ;;
        *) die "Neither address family passed the direct HTTPS probe; check DNS, connectivity and retry." ;;
    esac
    country=${country4:-$country6}
    if [ -n "$country4" ] && [ -n "$country6" ] && [ "$country4" != "$country6" ]; then
        echo 'IPv4/IPv6 country estimates differ; using IPv4 for the regional candidate pool.' >&2
    fi
}
probe_tls_family() {
    tls_output=$(timeout -k 3 8 openssl s_client "-$2" -connect "$1:443" -servername "$1" \
        -verify_hostname "$1" -verify_return_error -tls1_3 -alpn h2 </dev/null 2>&1) || return 1
    printf '%s\n' "$tls_output" | grep -q 'ALPN protocol: h2' &&
        printf '%s\n' "$tls_output" | grep -q 'Verify return code: 0 (ok)'
}
probe_tls() {
    [ "$net4" = 0 ] || { probe_tls_family "$1" 4 && return 0; }
    [ "$net6" = 0 ] || { probe_tls_family "$1" 6 && return 0; }
    return 1
}
probe_candidates() {
    case "$country" in
        SG) candidates='www.singtel.com www.starhub.com www.m1.com.sg www.dbs.com.sg' ;;
        JP) candidates='www.softbank.jp www.ntt.com www.kddi.com www.sony.jp' ;;
        HK) candidates='www.hkt.com www.csl.com.hk www.hsbc.com.hk' ;;
        US) candidates='www.microsoft.com www.apple.com www.cloudflare.com' ;;
        DE) candidates='www.telekom.de www.siemens.com www.bosch.de' ;;
        GB) candidates='www.bt.com www.vodafone.co.uk www.bbc.co.uk' ;;
        TW) candidates='www.cht.com.tw www.taiwanmobile.com www.fetnet.net' ;;
        KR) candidates='www.samsung.com www.kt.com www.lg.com' ;;
        *) candidates='' ;;
    esac
    printf '\nRegional candidate country (Cloudflare estimate): %s\n' "${country:-UNKNOWN}" >&2
    printf 'Testing regional candidates, then global alternatives (TLS 1.3 / h2 / certificate)...\n' >&2
    results=''
    for candidate in $candidates www.microsoft.com www.apple.com www.cloudflare.com; do
        if printf '%s\n' "$results" | awk -v h="$candidate" '$2==h {f=1} END {exit !f}'; then continue; fi
        passes=0
        families=''
        best=999999
        for family in 4 6; do
            case "$family" in
                4) [ "$net4" = 1 ] || continue ;;
                6) [ "$net6" = 1 ] || continue ;;
            esac
            if probe_tls_family "$candidate" "$family"; then
                passes=$((passes+1))
                families="$families IPv$family"
                timing=$(curl "-$family" -sS --noproxy '*' -I --tlsv1.3 --tls-max 1.3 \
                    --connect-timeout 4 --max-time 8 -o /dev/null -w '%{time_appconnect}' \
                    "https://$candidate/" 2>/dev/null) || timing=''
                ms=$(printf '%s\n' "$timing" | awk '/^[0-9]+(\.[0-9]+)?$/ && $1>0 {printf "%.0f", $1*1000}')
                ms=${ms:-999999}
                [ "$ms" -ge "$best" ] || best=$ms
            fi
        done
        if [ "$passes" -gt 0 ]; then
            # Prefer more verified families, then regional hosts, then measured latency.
            case " $candidates " in *" $candidate "*) tier=0 ;; *) tier=1 ;; esac
            tier=$(( (2-passes)*2 + tier ))
            results=$(printf '%s\n%s %s %s\n' "$results" "$tier" "$candidate" "$best")
            if [ "$best" = 999999 ]; then display='unknown'; else display="${best}ms"; fi
            printf '  PASS %-30s %s [%s ]\n' "$candidate" "$display" "$families" >&2
        else
            printf '  FAIL %s\n' "$candidate" >&2
        fi
    done
    printf '%s\n' "$results" | awk 'NF==3' | sort -k1,1n -k3,3n
}
select_sni() {
    ranked=$(probe_candidates)
    recommended=$(printf '%s\n' "$ranked" | awk 'NF==3 {print $2; exit}')
    if [ -n "$recommended" ]; then
        printf 'Recommended candidate: %s (verified address families first; regional tier second; measured handshake third)\n' "$recommended" >&2
        printf 'REALITY SNI hostname [%s], or enter custom: ' "$recommended" >&2
    else
        printf 'No candidate passed. Enter a custom SNI hostname: ' >&2
    fi
    read -r chosen || die "No SNI selection received."
    chosen=${chosen:-$recommended}
    valid_host "$chosen" || die "Invalid SNI."
    case "$chosen" in *.*) ;; *) die "SNI must be a qualified hostname." ;; esac
    probe_tls "$chosen" || die "Selected SNI failed live TLS verification."
    printf '%s\n' "$chosen"
}
release_prompt() {
    printf 'Xray release tag [latest stable]: '
    read -r input
    tag=${input:-latest}
    case "$tag" in
        latest) base=https://github.com/XTLS/Xray-core/releases/latest/download ;;
        *) printf '%s\n' "$tag" | grep -Eq '^v[0-9]+\.[0-9]+\.[0-9]+$' || die "Invalid release tag."
           base=https://github.com/XTLS/Xray-core/releases/download/$tag ;;
    esac
}
download_xray() {
    url="$base/Xray-linux-$arch.zip"
    curl -fL --retry 2 --connect-timeout 15 --max-time 180 "$url" -o "$tmp/xray.zip"
    curl -fL --retry 2 --connect-timeout 15 --max-time 60 "$url.dgst" -o "$tmp/xray.zip.dgst"
    expected=$(awk -F '= *' '/256=/ {print $2}' "$tmp/xray.zip.dgst" | tr -d '\r' | tr 'A-F' 'a-f')
    actual=$(sha256sum "$tmp/xray.zip" | awk '{print $1}')
    [ "$expected" = "$actual" ] || die "SHA256 mismatch or missing digest."
    unzip -q "$tmp/xray.zip" xray -d "$tmp"
    chmod 755 "$tmp/xray"
    "$tmp/xray" version
}
confirm() {
    printf '%s [y/N]: ' "$1"
    read -r answer
    case "$answer" in y|Y|yes|YES) return 0 ;; *) return 1 ;; esac
}

# Use a real TCP connection test rather than assuming a wildcard socket is dual-stack.
tcp_local() {
    connected=$(curl -g -s --noproxy '*' --connect-timeout 2 --max-time 3 \
        -o /dev/null -w '%{remote_ip}' "http://$1:$local_port/" 2>/dev/null) || :
    [ -n "$connected" ]
}
# IPv6 egress IP is not automatically an inbound address. Only offer local global-unicast candidates.
choose_ipv6_link() {
    v6host=''
    v6port="$local_port"
    [ "$net6" = 1 ] || return 0
    assigned=$(ip -6 addr show scope global 2>/dev/null |
        awk '$1=="inet6" && $2 ~ /^[23][0-9a-fA-F]*:/ && $0 !~ /tentative|dadfailed|deprecated/ {sub(/\/.*/,"",$2);print $2}' | sort -u)
    if [ -z "$assigned" ]; then
        echo 'No local global-unicast IPv6 address detected. Keep NAT IPv4 link; IPv6 egress remains usable.'
        return 0
    fi
    printf 'Local global-unicast IPv6 addresses (public inbound not verified):\n%s\n' "$assigned"
    printf 'IPv6 address to advertise for direct ingress (blank = keep existing link, if any): '
    read -r v6host || die "No IPv6 selection received."
    [ -n "$v6host" ] || return 0
    printf '%s\n' "$assigned" | grep -Fxq "$v6host" || die "Select an exact locally assigned IPv6 address."
    printf 'IPv6 public TCP port [%s]: ' "$local_port"
    read -r input || die "No IPv6 port received."
    v6port=$(normalize_port "${input:-$local_port}") || die "Invalid IPv6 port."
}
append_ipv6_link() {
    [ -n "$v6host" ] || return 0
    awk -v h="$v6host" -v p="$v6port" '
        NR==1 {
            if ($0 !~ /^vless:\/\/[^@]+@[^?]+\?/) exit 1
            sub(/@[^?]+\?/, "@[" h "]:" p "?")
            sub(/#NAT-REALITY$/, "#NAT-REALITY-IPv6")
            print
        }
    ' "$1" > "$tmp/ipv6-link"
    [ -s "$tmp/ipv6-link" ] || die "Unable to generate IPv6 client link."
    cat "$tmp/ipv6-link" >> "$1"
}
do_network() {
    maintenance_begin
    managed
    detect_network
    [ "$net6" = 1 ] || die "IPv6 egress unverified; preserving current service and links."
    choose_ipv6_link
    if [ -n "$v6host" ]; then
        head -n 1 "$CLIENT" > "$tmp/client"
        append_ipv6_link "$tmp/client"
    else
        cp "$CLIENT" "$tmp/client"
    fi
    jq '.inbounds[0].listen="::" |
        .inbounds[0].streamSettings.sockopt.v6only=false' "$CONF/config.json" > "$tmp/config.json"
    "$BIN" run -test -config "$tmp/config.json"
    confirm 'Enable IPv4 + IPv6 wildcard listening and update selected links? Verify provider firewall first' || return 0
    make_backup
    changed=1
    rc-service xray stop
    install -m 640 -o root -g xray "$tmp/config.json" "$CONF/config.json"
    install -m 600 "$tmp/client" "$CLIENT"
    rc-service xray start
    health || die "Dual-stack local health check failed."
    complete=1
    printf 'Dual-stack local TCP verified. Existing IPv4 NAT endpoint retained. Backup: %s\n' "$backup"
    echo 'Use sh init.sh link; verify public IPv4 and IPv6 ingress independently from a client.'
}
health() {
    sleep 2
    rc-service xray status || return 1
    tcp_local 127.0.0.1 || return 1
    current_listen=$(jq -er '.inbounds[0].listen' "$CONF/config.json") || return 1
    if [ "$current_listen" = "::" ]; then tcp_local '[::1]' || return 1; echo "Local IPv4 and IPv6 TCP checks passed."; else echo "Local IPv4 TCP check passed."; fi
    return 0
}
managed() {
    for path in "$BIN" "$CONF/config.json" "$SERVICE" "$CLIENT"; do
        [ -f "$path" ] && [ ! -L "$path" ] || die "Missing or unsupported path: $path"
    done
    jq -e '
        (.inbounds | length)==1 and
        .inbounds[0].protocol=="vless" and
        (.inbounds[0].listen=="0.0.0.0" or .inbounds[0].listen=="::") and
        .inbounds[0].streamSettings.security=="reality" and
        (.inbounds[0].streamSettings.realitySettings.serverNames | length)==1
    ' "$CONF/config.json" >/dev/null || die "Not a supported installer-managed configuration."
    local_port=$(jq -er '.inbounds[0].port' "$CONF/config.json")
    local_port=$(normalize_port "$local_port") || die "Invalid configured port."
    rc-service xray status >/dev/null || die "Start the existing service before maintenance."
}
maintenance_begin() {
    mkdir "$LOCK" || die "Another operation is running (or stale lock: $LOCK)."
    tmp=''
    changed=0
    complete=0
    backup=''
    trap maintenance_cleanup EXIT
    trap 'exit 130' INT
    trap 'exit 143' TERM
    trap 'exit 129' HUP
    tmp=$(mktemp -d)
}
maintenance_cleanup() {
    result=$?
    trap - EXIT HUP INT TERM
    set +e
    if [ "$changed" = 1 ] && [ "$complete" = 0 ]; then
        printf 'Maintenance failed; restoring %s\n' "$backup" >&2
        rc-service xray stop >/dev/null 2>&1
        restored=1
        case "$action" in
            update) cp -p "$backup/xray" "$BIN" || restored=0 ;;
            reconfigure|network)
                cp -p "$backup/config.json" "$CONF/config.json" || restored=0
                cp -p "$backup/xray-client.txt" "$CLIENT" || restored=0 ;;
        esac
        if [ "$restored" = 1 ] && rc-service xray start && health; then
            printf 'Local rollback health check passed.\n' >&2
        else
            printf 'ROLLBACK FAILED: inspect %s manually.\n' "$backup" >&2
            result=1
        fi
    fi
    [ -z "$tmp" ] || rm -rf "$tmp"
    rmdir "$LOCK"
    exit "$result"
}
make_backup() {
    mkdir -p /root/natvps-backups
    chmod 700 /root/natvps-backups
    backup=$(mktemp -d /root/natvps-backups/"$action"-XXXXXX)
    cp -p "$CONF/config.json" "$CLIENT" "$backup/"
}
do_update() {
    maintenance_begin
    managed
    release_prompt
    printf 'Current version:\n'
    "$BIN" version
    download_xray
    "$tmp/xray" run -test -config "$CONF/config.json"
    if cmp -s "$tmp/xray" "$BIN"; then echo 'Already on the requested binary.'; complete=1; return; fi
    confirm 'Replace Xray binary and restart service?' || return 0
    make_backup
    cp -p "$BIN" "$backup/xray"
    changed=1
    rc-service xray stop
    install -m 755 "$tmp/xray" "$BIN"
    rc-service xray start
    health || die "Local health check failed."
    complete=1
    printf 'Update complete. Credentials and SNI unchanged. Backup: %s\n' "$backup"
    echo 'Verify a real proxy request from your client.'
}
do_reconfigure() {
    maintenance_begin
    managed
    old=$(jq -er '.inbounds[0].streamSettings.realitySettings.serverNames[0]' "$CONF/config.json")
    valid_host "$old" || die "Unsupported existing SNI."
    printf 'Current SNI: %s\n' "$old"
    detect_network
    sni=$(select_sni)
    if [ "$sni" = "$old" ]; then echo 'SNI unchanged.'; complete=1; return; fi
    # Refuse stale/custom links rather than silently replacing mismatched credentials.
    jq -e --arg old "$old" '.inbounds[0].streamSettings.realitySettings.target == ($old + ":443")' "$CONF/config.json" >/dev/null ||
        die "Unsupported custom REALITY target."
    awk -v old="$old" -v new="$sni" '
        NR>2 {exit 1}
        {needle="&sni=" old "&"; pos=index($0,needle);
         if ($0 !~ /^vless:\/\// || pos==0) exit 1;
         print substr($0,1,pos-1) "&sni=" new "&" substr($0,pos+length(needle))}
        END {if (NR<1 || NR>2) exit 1}
    ' "$CLIENT" > "$tmp/client"
    jq --arg sni "$sni" '.inbounds[0].streamSettings.realitySettings |=
        (.target=($sni+":443") | .serverNames=[$sni])' "$CONF/config.json" > "$tmp/config.json"
    "$BIN" run -test -config "$tmp/config.json"
    confirm "Change SNI from $old to $sni and restart? Clients must reimport" || return 0
    make_backup
    changed=1
    rc-service xray stop
    install -m 640 -o root -g xray "$tmp/config.json" "$CONF/config.json"
    install -m 600 "$tmp/client" "$CLIENT"
    rc-service xray start
    health || die "Local health check failed."
    complete=1
    printf 'SNI changed. Backup: %s\nReimport using: sh init.sh link\n' "$backup"
    echo 'Verify a real proxy request from your client.'
}
do_self_update() (
    case "$0" in /*) destination=$0 ;; *) destination="$(pwd)/$0" ;; esac
    [ -f "$destination" ] && [ ! -L "$destination" ] || die "Run from a regular downloaded script file."
    temp=$(mktemp "$destination.new.XXXXXX")
    trap 'rm -f "$temp"' EXIT
    trap 'exit 130' INT
    trap 'exit 143' TERM
    curl -fL --connect-timeout 10 --max-time 60 \
        https://raw.githubusercontent.com/Skyline-Gazer/ScriptsBox/main/scripts/networking/natvps-init/init.sh -o "$temp"
    sh -n "$temp"
    grep -q '^# NATVPS_Init:' "$temp" || die "Unexpected downloaded file."
    if cmp -s "$temp" "$destination"; then echo 'Script is already up to date.'; exit 0; fi
    confirm "Replace $destination with current GitHub main? Review the repository first" || exit 0
    chmod 700 "$temp"
    mv -f "$temp" "$destination"
    echo 'Script updated. Run it again to use the new version.'
)

case "$action" in
    probe) deps; detect_network; ranked=$(probe_candidates); [ -n "$ranked" ] || die "No candidate passed."; printf 'Tier Host TLS-ms (999999 = unmeasured)\n%s\n' "$ranked"; exit 0 ;;
    self-update) apk add --no-cache curl ca-certificates; do_self_update; exit 0 ;;
    update) deps; do_update; exit 0 ;;
    reconfigure) deps; do_reconfigure; exit 0 ;;
    network) deps; do_network; exit 0 ;;
esac

for path in "$BIN" "$CONF" "$SERVICE" "$CLIENT" /etc/runlevels/default/xray; do
    if [ -e "$path" ] || [ -L "$path" ]; then
        die "Existing path: $path. This installer will not overwrite it."
    fi
done
if command -v xray >/dev/null 2>&1 || id xray >/dev/null 2>&1 ||
   grep -q '^xray:' /etc/group; then
    die "Existing Xray binary or service account; inspect manually before installing."
fi

printf '\nNAT VPS Init / Alpine %s / %s\n\n' "$(cat /etc/alpine-release)" "$(uname -m)"
printf 'Public IPv4 address or DNS hostname: '
read -r host
valid_host "$host" || die "Invalid public address."
printf 'External TCP port assigned by provider: '
read -r input
public_port=$(normalize_port "$input") || die "Invalid external port."
printf 'Internal TCP listen port [20876]: '
read -r input
local_port=$(normalize_port "${input:-20876}") || die "Invalid local port."
[ "$local_port" -ge 1024 ] || die "Use an unprivileged internal port (1024-65535)."
if netstat -lnt | awk -v p="$local_port" '$1 ~ /^tcp/ && $4 ~ (":" p "$") {found=1} END {exit !found}'; then
    die "Internal TCP port $local_port is already listening."
fi
deps
detect_network
listen=0.0.0.0
if [ "$net6" = 1 ]; then listen=::; fi
choose_ipv6_link
sni=$(select_sni)
release_prompt
printf '\nPublic endpoint: %s:%s\nInternal listener: %s port %s\nTLS target: %s:443\nRelease: %s\n' \
    "$host" "$public_port" "$listen" "$local_port" "$sni" "$tag"
printf 'Confirm fresh installation? [y/N]: '
read -r answer
case "$answer" in y|Y|yes|YES) ;; *) echo 'Cancelled.'; exit 0 ;; esac

mkdir "$LOCK" || die "Another installation is running (or stale lock: $LOCK)."
tmp=''
committed=0
group_created=0
user_created=0
conf_created=0
bin_created=0
service_created=0
client_created=0
cleanup() {
    result=$?
    trap - EXIT HUP INT TERM
    set +e
    if [ "$committed" = 0 ]; then
        if [ "$service_created" = 1 ]; then
            rc-service xray stop >/dev/null 2>&1
            rc-update del xray default >/dev/null 2>&1
            rm -f "$SERVICE"
        fi
        [ "$client_created" = 0 ] || rm -f "$CLIENT"
        [ "$conf_created" = 0 ] || { rm -f "$CONF/config.json"; rmdir "$CONF"; }
        [ "$bin_created" = 0 ] || rm -f "$BIN"
        [ "$user_created" = 0 ] || deluser xray
        [ "$group_created" = 0 ] || delgroup xray
        printf 'Installation not completed; attempted rollback of newly created Xray resources. APK dependencies are retained.\n' >&2
    fi
    [ -z "$tmp" ] || rm -rf "$tmp"
    rmdir "$LOCK"
    exit "$result"
}
trap cleanup EXIT
trap 'exit 130' INT
trap 'exit 143' TERM
trap 'exit 129' HUP
# Check again after taking the lock.
for path in "$BIN" "$CONF" "$SERVICE" "$CLIENT" /etc/runlevels/default/xray; do
    [ ! -e "$path" ] && [ ! -L "$path" ] || die "Existing path: $path"
done

tmp=$(mktemp -d)
probe_tls "$sni" || die "Selected SNI no longer passes TLS verification."
download_xray

uuid=$("$tmp/xray" uuid)
keys=$("$tmp/xray" x25519)
private=$(printf '%s\n' "$keys" | awk -F ': *' 'tolower($1) ~ /^private/ {print $2; exit}')
password=$(printf '%s\n' "$keys" | awk -F ': *' 'tolower($1) ~ /^(password|public)/ {print $2; exit}')
sid=$(openssl rand -hex 8)
printf '%s\n' "$uuid" | grep -Eq '^[0-9a-fA-F-]{36}$' || die "Invalid generated UUID."
for key in "$private" "$password"; do
    printf '%s\n' "$key" | grep -Eq '^[A-Za-z0-9_-]{43}$' || die "Unexpected x25519 output."
done

cat > "$tmp/config.json" <<EOF
{
  "log": {"loglevel": "warning"},
  "inbounds": [{
    "listen": "$listen",
    "port": $local_port,
    "protocol": "vless",
    "settings": {
      "clients": [{"id": "$uuid", "flow": "xtls-rprx-vision"}],
      "decryption": "none"
    },
    "streamSettings": {
      "network": "raw",
      "sockopt": {"v6only": false},
      "security": "reality",
      "realitySettings": {
        "show": false,
        "target": "$sni:443",
        "xver": 0,
        "serverNames": ["$sni"],
        "privateKey": "$private",
        "shortIds": ["$sid"]
      }
    }
  }],
  "outbounds": [{"protocol": "freedom", "tag": "direct"}]
}
EOF
"$tmp/xray" run -test -config "$tmp/config.json"

addgroup -S xray
group_created=1
adduser -S -D -H -s /sbin/nologin -G xray xray
user_created=1
mkdir "$CONF"
conf_created=1
chown root:xray "$CONF"
chmod 750 "$CONF"
install -m 640 -o root -g xray "$tmp/config.json" "$CONF/config.json"
mkdir -p /usr/local/bin
bin_created=1
install -m 755 "$tmp/xray" "$BIN"

service_created=1
cat > "$SERVICE" <<'EOF'
#!/sbin/openrc-run
name="Xray"
description="Xray VLESS REALITY proxy"
command="/usr/local/bin/xray"
command_args="run -config /etc/xray/config.json"
command_user="xray:xray"
supervisor="supervise-daemon"
respawn_delay=5
respawn_max=5
respawn_period=60
depend() {
    need net
    after firewall
}
start_pre() {
    "$command" run -test -config /etc/xray/config.json
}
EOF
chmod 755 "$SERVICE"
rc-service xray start
health || die "Expected local TCP listener(s) not reachable."
rc-update add xray default

client_created=1
printf 'vless://%s@%s:%s?encryption=none&security=reality&sni=%s&fp=chrome&pbk=%s&sid=%s&type=tcp&flow=xtls-rprx-vision#NAT-REALITY\n' \
    "$uuid" "$host" "$public_port" "$sni" "$password" "$sid" > "$CLIENT"
append_ipv6_link "$CLIENT"
chmod 600 "$CLIENT"
committed=1

printf '\nLocal deployment successful. Configure provider TCP mapping %s -> %s.\n' "$public_port" "$local_port"
printf 'Client link saved to %s (root only). Public IPv4/IPv6 connectivity is not yet verified.\n' "$CLIENT"
printf 'Display private import URL now? [y/N]: '
if read -r answer; then
    case "$answer" in y|Y|yes|YES) cat "$CLIENT" ;; esac
fi
exit 0
