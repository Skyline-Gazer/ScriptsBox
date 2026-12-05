#!/bin/bash
# Regression tests for the compatibility runner and its providers.
set -euo pipefail
umask 077
cd "$(dirname "$0")/../.."
test "${CI:-}" = true || { echo "Run this only in GitHub Actions" >&2; exit 2; }
test "$(uname -m)" = x86_64 || { echo "Runs on the amd64 Ubuntu CI runner" >&2; exit 2; }
fixture=.github/tools/tests/fixture.sh
tmp=$(mktemp -d)
trap 'rm -rf -- "$tmp"' EXIT
failures=0

pass() { printf 'INFRA_PASS: %s\n' "$1"; }
fail() { printf 'INFRA_FAIL: %s\n' "$1"; failures=$((failures + 1)); }

run_case() {
  local name=$1 start
  shift
  start=$(date +%s)
  set +e
  env SCRIPT=scripts/networking/natvps-init/init.sh TEST="$fixture" "$@" \
    bash .github/tools/run_compatibility.sh >"$tmp/$name.log" 2>&1
  status=$?
  set -e
  elapsed=$(( $(date +%s) - start ))
  printf 'INFRA_CASE: %s exit=%s seconds=%s\n' "$name" "$status" "$elapsed"
  sed -n '1,120p' "$tmp/$name.log"
}

assert_zero() { [ "$status" -eq 0 ] && pass "$1 exit 0" || fail "$1 expected exit 0, got $status"; }
assert_nonzero() { [ "$status" -ne 0 ] && pass "$1 nonzero exit" || fail "$1 expected nonzero exit"; }
assert_exit() { [ "$status" -eq "$2" ] && pass "$1 exit $2" || fail "$1 expected exit $2, got $status"; }
assert_contains() { grep -q -- "$2" "$tmp/$1.log" && pass "$1 contains $2" || fail "$1 missing $2"; }
assert_under() { [ "$elapsed" -lt "$2" ] && pass "$1 finished in ${elapsed}s" || fail "$1 took ${elapsed}s (limit ${2}s)"; }
assert_host_timeout() { grep -qE 'QEMU_EXIT=(124|137)' "$tmp/$1.log" && pass "$1 host watchdog fired" || fail "$1 host watchdog did not fire"; }

# GitHub-hosted runner provider.
run_case hosted-pass PROVIDER=github-hosted OS=ubuntu VERSION=24.04 ARCH=amd64 SECONDS_LIMIT=30 SCRIPTSBOX_FIXTURE_MODE=pass
assert_zero hosted-pass
run_case hosted-fail PROVIDER=github-hosted OS=ubuntu VERSION=24.04 ARCH=amd64 SECONDS_LIMIT=30 SCRIPTSBOX_FIXTURE_MODE=fail
assert_nonzero hosted-fail
assert_contains hosted-fail 'SCRIPTSBOX_DIAG=HOSTED_EXIT=3'
run_case hosted-term PROVIDER=github-hosted OS=ubuntu VERSION=24.04 ARCH=amd64 SECONDS_LIMIT=5 SCRIPTSBOX_FIXTURE_MODE=term
assert_nonzero hosted-term
assert_under hosted-term 30
run_case hosted-version PROVIDER=github-hosted OS=ubuntu VERSION=22.04 ARCH=amd64 SECONDS_LIMIT=30 SCRIPTSBOX_FIXTURE_MODE=pass
assert_nonzero hosted-version

# Docker provider.
run_case docker-pass PROVIDER=docker IMAGE=alpine:3.22 OS=alpine VERSION=3.22 ARCH=amd64 SECONDS_LIMIT=30 SCRIPTSBOX_FIXTURE_MODE=pass
assert_zero docker-pass
run_case docker-fail PROVIDER=docker IMAGE=alpine:3.22 OS=alpine VERSION=3.22 ARCH=amd64 SECONDS_LIMIT=30 SCRIPTSBOX_FIXTURE_MODE=fail
assert_nonzero docker-fail
assert_contains docker-fail 'SCRIPTSBOX_DIAG=DOCKER_EXIT=3'
docker_id="infra-$$"
run_case docker-term PROVIDER=docker IMAGE=alpine:3.22 OS=alpine VERSION=3.22 ARCH=amd64 SECONDS_LIMIT=15 SCRIPTSBOX_FIXTURE_MODE=term SCRIPTSBOX_RUN_ID="$docker_id"
assert_nonzero docker-term
assert_under docker-term 60
if [ -n "$(docker ps -aq --filter "label=scriptsbox-run=$docker_id")" ]; then
  fail "docker-term container still present after timeout"
else
  pass "docker-term container removed after timeout"
fi

# QEMU provider: boot and pass, failure marker, missing marker, host timeout.
run_case qemu-pass PROVIDER=qemu OS=alpine VERSION=3.22.6 ARCH=amd64 SECONDS_LIMIT=120 QEMU_OVERHEAD=420 SCRIPTSBOX_FIXTURE_MODE=pass
assert_zero qemu-pass
assert_contains qemu-pass 'SCRIPTSBOX_OS=3.22.6'
assert_contains qemu-pass 'SCRIPTSBOX_ARCH=x86_64'
assert_contains qemu-pass 'SCRIPTSBOX_TEST_RESULT=PASS'
run_case qemu-fail PROVIDER=qemu OS=alpine VERSION=3.22.6 ARCH=amd64 SECONDS_LIMIT=60 QEMU_OVERHEAD=240 SCRIPTSBOX_FIXTURE_MODE=fail
assert_nonzero qemu-fail
assert_contains qemu-fail 'FAIL_MARKERS=1'
run_case qemu-missing-marker PROVIDER=qemu OS=alpine VERSION=3.22.6 ARCH=amd64 SECONDS_LIMIT=60 QEMU_OVERHEAD=90 SCRIPTSBOX_FIXTURE_MODE=kill-parent
assert_nonzero qemu-missing-marker
assert_contains qemu-missing-marker 'PASS_MARKERS=0 FAIL_MARKERS=0'
assert_contains qemu-missing-marker 'SCRIPTSBOX_DIAG=QEMU_EXIT='
run_case qemu-timeout PROVIDER=qemu OS=alpine VERSION=3.22.6 ARCH=amd64 SECONDS_LIMIT=10 QEMU_OVERHEAD=240 SCRIPTSBOX_FIXTURE_MODE=hang SCRIPTSBOX_GUEST_DELAY=300
assert_nonzero qemu-timeout
assert_host_timeout qemu-timeout
assert_contains qemu-timeout 'SCRIPTSBOX_STAGE=delay'
assert_contains qemu-timeout 'SCRIPTSBOX_QEMU_BUDGET=OK'
run_case qemu-guest-timeout PROVIDER=qemu OS=alpine VERSION=3.22.6 ARCH=amd64 SECONDS_LIMIT=5 QEMU_OVERHEAD=420 SCRIPTSBOX_FIXTURE_MODE=hang SCRIPTSBOX_GUEST_DELAY=0
assert_nonzero qemu-guest-timeout
assert_contains qemu-guest-timeout 'QEMU_EXIT=0 PASS_MARKERS=0 FAIL_MARKERS=1'
assert_contains qemu-guest-timeout 'SCRIPTSBOX_STAGE=test'
if pgrep -f '^qemu-system-x86_64( |$)' >/dev/null; then
  fail "qemu process remains after timeout"
else
  pass "qemu process removed after timeout"
fi

# Unsupported inputs fail closed.
run_case unsupported-provider PROVIDER=bare-metal OS=alpine VERSION=3.22.6 ARCH=amd64 SECONDS_LIMIT=30
assert_exit unsupported-provider 2
run_case unsupported-arch PROVIDER=qemu OS=alpine VERSION=3.22.6 ARCH=riscv64 SECONDS_LIMIT=30
assert_exit unsupported-arch 2
run_case invalid-timeout PROVIDER=github-hosted OS=ubuntu VERSION=24.04 ARCH=amd64 SECONDS_LIMIT=abc
assert_exit invalid-timeout 2

if [ "$failures" -ne 0 ]; then
  echo "INFRA_RESULT=FAIL failures=$failures"
  exit 1
fi
echo "INFRA_RESULT=PASS"