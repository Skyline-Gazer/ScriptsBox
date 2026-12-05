#!/bin/bash
# Run one validated matrix row in a disposable environment.
set -euo pipefail
umask 077
: "$TEST" "$SCRIPT" "$OS" "$VERSION" "$ARCH" "$PROVIDER" "$SECONDS_LIMIT"
case "$ARCH" in amd64) expected_arch=x86_64;; arm64) expected_arch=aarch64;; *) exit 2;; esac
test "$(uname -m)" = "$expected_arch"
case "$TEST" in scripts/*/tests/*.sh|.github/tools/tests/*.sh) ;; *) exit 2;; esac
test -f "$TEST"
case "$SECONDS_LIMIT" in ''|*[!0-9]*) exit 2;; esac
[ "$SECONDS_LIMIT" -ge 1 ]
# Boot allowance for the host-side QEMU watchdog; tests may shorten it.
qemu_overhead=${QEMU_OVERHEAD:-420}
case "$qemu_overhead" in ''|*[!0-9]*) exit 2;; esac
[ "$qemu_overhead" -ge 30 ] && [ "$qemu_overhead" -le 900 ]
# Infrastructure regression tests select fixture behavior; the product matrix leaves this unset.
fixture_mode=${SCRIPTSBOX_FIXTURE_MODE:-pass}
case "$fixture_mode" in pass|fail|term|hang|kill-parent) ;; *) exit 2;; esac
# Test-only delay before the guest starts the test, so the host watchdog can be exercised.
guest_delay=${SCRIPTSBOX_GUEST_DELAY:-0}
case "$guest_delay" in ''|*[!0-9]*) exit 2;; esac
[ "$guest_delay" -le 300 ]
echo "Test: $SCRIPT | $OS $VERSION | $ARCH | $PROVIDER | commit $(git rev-parse HEAD)"
case "$PROVIDER" in
  docker)
    case "$IMAGE" in alpine:*|ubuntu:*|debian:*) ;; *) exit 2;; esac
    run_id=${SCRIPTSBOX_RUN_ID:-$$}
    case "$run_id" in ''|*[!A-Za-z0-9_.-]*) exit 2;; esac
    cidfile=$(mktemp)
    rm -f "$cidfile"
    cleanup_docker() {
      if [ -s "$cidfile" ]; then
        docker rm -f "$(cat "$cidfile")" >/dev/null 2>&1 || :
      fi
      docker ps -aq --filter "label=scriptsbox-run=$run_id" | xargs -r docker rm -f >/dev/null 2>&1 || :
      rm -f "$cidfile"
    }
    # Kill-after bounds a test that ignores SIGTERM; the trap also removes the
    # container because killing the Docker client does not stop its container.
    trap cleanup_docker EXIT
    set +e
    timeout -k 10 "$SECONDS_LIMIT" docker run --name "scriptsbox-$run_id" --cidfile "$cidfile" \
      --label "scriptsbox-run=$run_id" --pull always \
      --mount "type=bind,src=$PWD,dst=/repo,readonly" -w /repo \
      -e "EXPECTED_OS=$OS" -e "EXPECTED_VERSION=$VERSION" -e "EXPECTED_ARCH=$expected_arch" \
      -e "SCRIPTSBOX_FIXTURE_MODE=$fixture_mode" \
      "$IMAGE" sh -eu -c 'cat /etc/os-release; uname -m; . /etc/os-release; test "$ID" = "$EXPECTED_OS"; case "$VERSION_ID" in "$EXPECTED_VERSION"|"$EXPECTED_VERSION".*) ;; *) exit 1;; esac; test "$(uname -m)" = "$EXPECTED_ARCH"; exec sh "$1"' sh "$TEST"
    docker_status=$?
    set -e
    if [ "$docker_status" -ne 0 ]; then
      echo "SCRIPTSBOX_DIAG=DOCKER_EXIT=$docker_status"
      exit "$docker_status"
    fi
    ;;
  github-hosted)
    expected_os=$OS
    expected_version=$VERSION
    (
      . /etc/os-release
      test "$ID" = "$expected_os"
      test "$VERSION_ID" = "$expected_version"
    )
    cat /etc/os-release
    set +e
    timeout -k 5 "$SECONDS_LIMIT" env -i PATH="$PATH" HOME="$HOME" CI=true \
      SCRIPTSBOX_FIXTURE_MODE="$fixture_mode" sh "$TEST"
    hosted_status=$?
    set -e
    if [ "$hosted_status" -ne 0 ]; then
      echo "SCRIPTSBOX_DIAG=HOSTED_EXIT=$hosted_status"
      exit "$hosted_status"
    fi
    ;;
  qemu)
    test "$OS" = alpine
    case "$VERSION" in 3.22.6|3.23.6) ;; *) exit 2;; esac
    tmp=$(mktemp -d)
    trap 'rm -rf -- "$tmp"' EXIT
    sudo apt-get update -qq
    case "$ARCH" in
      amd64) firmware=bios; serial=ttyS0; sudo apt-get install -y qemu-system-x86 cloud-image-utils ;;
      arm64) firmware=uefi; serial=ttyAMA0; sudo apt-get install -y qemu-system-arm qemu-efi-aarch64 cloud-image-utils ;;
    esac
    base="https://dl-cdn.alpinelinux.org/alpine/v${VERSION%.*}/releases/cloud"
    file="alpine-$VERSION-$expected_arch-$firmware-cloudinit-r0.qcow2"
    curl -fSL --retry 2 --max-time 300 "$base/$file" -o "$tmp/disk.qcow2"
    curl -fSL --retry 2 --max-time 60 "$base/$file.sha512" -o "$tmp/digest"
    digest=$(awk 'NR==1 {print $1}' "$tmp/digest")
    [[ "$digest" =~ ^[0-9a-fA-F]{128}$ ]]
    printf '%s  %s\n' "$digest" "$tmp/disk.qcow2" | sha512sum -c -
    git archive --format=tar.gz HEAD > "$tmp/repo.tar.gz"
    python3 - "$tmp" "$TEST" "$VERSION" "$expected_arch" "$serial" "$SECONDS_LIMIT" "$fixture_mode" "$guest_delay" <<'PY'
import base64
import json
import shlex
import sys
from pathlib import Path

root, test, version, arch, serial, limit, mode, delay = sys.argv[1:]
root = Path(root)
guest = """#!/bin/sh
set -eu
exec > /dev/%s 2>&1
echo SCRIPTSBOX_GUEST_STARTED
echo SCRIPTSBOX_STAGE=delay
delay=%s
if [ "$delay" -gt 0 ]; then sleep "$delay"; fi
echo SCRIPTSBOX_STAGE=extract
mkdir /repo
tar -xzf /root/scriptsbox.tar.gz -C /repo
cd /repo
echo SCRIPTSBOX_STAGE=verify
test "$(cat /etc/alpine-release)" = %s
test "$(uname -m)" = %s
echo "SCRIPTSBOX_OS=$(cat /etc/alpine-release)"
echo "SCRIPTSBOX_ARCH=$(uname -m)"
echo SCRIPTSBOX_STAGE=test
if SCRIPTSBOX_FIXTURE_MODE=%s timeout -k 10 %s sh %s; then
    echo SCRIPTSBOX_TEST_RESULT=PASS
else
    echo SCRIPTSBOX_TEST_RESULT=FAIL
fi
poweroff
""" % (serial, delay, shlex.quote(version), shlex.quote(arch), shlex.quote(mode), limit, shlex.quote(test))
data = {"write_files": [
    {"path": "/root/scriptsbox.tar.gz", "encoding": "b64", "permissions": "0600",
     "content": base64.b64encode((root / "repo.tar.gz").read_bytes()).decode()},
    {"path": "/root/run-test.sh", "permissions": "0700", "content": guest}],
    "runcmd": [["/bin/sh", "/root/run-test.sh"]]}
(root / "user-data").write_text("#cloud-config\n" + json.dumps(data))
(root / "meta-data").write_text("instance-id: scriptsbox-ci\nlocal-hostname: scriptsbox-ci\n")
PY
    cloud-localds "$tmp/seed.img" "$tmp/user-data" "$tmp/meta-data"
    qemu-img resize "$tmp/disk.qcow2" 8G
    budget=$((SECONDS_LIMIT + qemu_overhead))
    qemu_start=$(date +%s)
    set +e
    if [ "$ARCH" = amd64 ]; then
      timeout -k 30 "$budget" qemu-system-x86_64 -machine q35,accel=tcg -cpu max -smp 2 -m 2048 \
        -display none -monitor none -serial stdio -no-reboot \
        -drive "file=$tmp/disk.qcow2,format=qcow2,if=virtio" -drive "file=$tmp/seed.img,format=raw,if=virtio,readonly=on" \
        -nic user,model=virtio-net-pci > "$tmp/serial.log" 2>&1
    else
      timeout -k 30 "$budget" qemu-system-aarch64 -machine virt,accel=tcg -cpu cortex-a72 -smp 2 -m 2048 \
        -bios /usr/share/AAVMF/AAVMF_CODE.fd -display none -monitor none -serial stdio -no-reboot \
        -drive "file=$tmp/disk.qcow2,format=qcow2,if=virtio" -drive "file=$tmp/seed.img,format=raw,if=virtio,readonly=on" \
        -nic user,model=virtio-net-pci > "$tmp/serial.log" 2>&1
    fi
    qemu_status=$?
    set -e
    qemu_elapsed=$(( $(date +%s) - qemu_start ))
    echo "SCRIPTSBOX_QEMU_ELAPSED=$qemu_elapsed"
    if [ "$qemu_elapsed" -ge "$budget" ]; then echo "SCRIPTSBOX_QEMU_BUDGET=OK"; else echo "SCRIPTSBOX_QEMU_BUDGET=SHORT"; fi
    tr -d '\r' < "$tmp/serial.log" > "$tmp/result.log"
    pass_markers=$(grep -xc 'SCRIPTSBOX_TEST_RESULT=PASS' "$tmp/result.log" || true)
    fail_markers=$(grep -xc 'SCRIPTSBOX_TEST_RESULT=FAIL' "$tmp/result.log" || true)
    if [ "$qemu_status" -ne 0 ] || [ "$pass_markers" != 1 ] || [ "$fail_markers" != 0 ]; then
      echo "SCRIPTSBOX_DIAG=QEMU_EXIT=$qemu_status PASS_MARKERS=$pass_markers FAIL_MARKERS=$fail_markers"
      # Print only fixed SCRIPTSBOX markers: no serial console, configuration,
      # credentials or UUIDs reach the uploaded workflow log.
      grep -E '^SCRIPTSBOX_GUEST_STARTED$|^SCRIPTSBOX_[A-Z_]+=[A-Za-z0-9_.:/ +=-]+$' "$tmp/result.log" | tail -n 200 || :
      exit 1
    fi
    grep -E '^SCRIPTSBOX_GUEST_STARTED$|^SCRIPTSBOX_[A-Z_]+=[A-Za-z0-9_.:/ +=-]+$' "$tmp/result.log" || true
    ;;
  *) echo "Unsupported provider" >&2; exit 2 ;;
esac
echo "E2E PASS"