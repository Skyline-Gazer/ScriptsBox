#!/bin/bash
# Regression tests for fixed-marker QEMU diagnostics. Uses synthetic logs only.
set -euo pipefail
root=$(cd "$(dirname "${BASH_SOURCE[0]}")/../../.." && pwd)
cd "$root"
source "$root/.github/tools/lib/qemu_diagnostics.sh"
test "${CI:-}" = true || { echo "Run this only in GitHub Actions" >&2; exit 2; }
tmp=$(mktemp -d)
trap 'rm -rf -- "$tmp"' EXIT
failures=0
pass() { printf 'DIAG_TEST_PASS: %s\n' "$1"; }
fail() { printf 'DIAG_TEST_FAIL: %s\n' "$1"; failures=$((failures + 1)); }
assert_eq() { [ "$2" = "$3" ] && pass "$1" || fail "$1 expected '$3', got '$2'"; }
assert_contains() { printf '%s\n' "$2" | grep -Fq -- "$3" && pass "$1" || fail "$1 missing '$3'"; }
assert_not_contains() { if printf '%s\n' "$2" | grep -Fq -- "$3"; then fail "$1 leaked '$3'"; else pass "$1 excludes '$3'"; fi; }
validate() {
  local name=$1 status=$2 os=$3 arch=$4 log=$5
  set +e
  out=$(qemu_validate_result "$log" "$status" "$os" "$arch" 2>&1)
  rc=$?
  set -e
  printf '%s\n' "$out" > "$tmp/$name.out"
  printf 'DIAG_CASE: %s exit=%s\n' "$name" "$rc"
}
rc=0; out=

cat > "$tmp/valid.log" <<'LOG'
SCRIPTSBOX_GUEST_STARTED
SCRIPTSBOX_STAGE=delay
SCRIPTSBOX_STAGE=extract
SCRIPTSBOX_STAGE=verify
SCRIPTSBOX_OS=3.22.6
SCRIPTSBOX_ARCH=x86_64
SCRIPTSBOX_STAGE=test
FIXTURE=PASS
SCRIPTSBOX_TEST_RESULT=PASS
SCRIPTSBOX_TOKEN=secret
SCRIPTSBOX_OS=../../etc/passwd
SCRIPTSBOX_STAGE=SECRET
SCRIPTSBOX_CURL_EXIT=999
SCRIPTSBOX_PUBLIC_PROXY=SECRET
SCRIPTSBOX_XRAY_BEFORE=26.7.11-extra
LOG
validate valid-success 0 3.22.6 x86_64 "$tmp/valid.log"
assert_eq "valid-success status" "$rc" 0
assert_not_contains "valid-success diagnostics" "$out" "SCRIPTSBOX_DIAG"
assert_not_contains "valid-success token" "$out" "SCRIPTSBOX_TOKEN"
assert_not_contains "valid-success invalid OS" "$out" "../../etc/passwd"
assert_not_contains "valid-success invalid stage" "$out" "SCRIPTSBOX_STAGE=SECRET"
assert_not_contains "valid-success invalid curl" "$out" "SCRIPTSBOX_CURL_EXIT=999"
assert_not_contains "valid-success invalid proxy" "$out" "SCRIPTSBOX_PUBLIC_PROXY=SECRET"
assert_not_contains "valid-success invalid xray version" "$out" "SCRIPTSBOX_XRAY_BEFORE=26.7.11-extra"
assert_contains "valid-success valid stage" "$out" "SCRIPTSBOX_STAGE=test"
assert_contains "valid-success result" "$out" "SCRIPTSBOX_TEST_RESULT=PASS"

validate valid-failure-exit 7 3.22.6 x86_64 "$tmp/valid.log"
assert_eq "valid-failure-exit status" "$rc" 7
assert_contains "valid-failure-exit diag" "$out" "SCRIPTSBOX_DIAG=QEMU_EXIT=7"
assert_not_contains "valid-failure-exit token" "$out" "SCRIPTSBOX_TOKEN"

validate valid-watchdog-exit 124 3.22.6 x86_64 "$tmp/valid.log"
assert_eq "valid-watchdog-exit status" "$rc" 124

cp "$tmp/valid.log" "$tmp/missing.log"
sed -i '/SCRIPTSBOX_TEST_RESULT=PASS/d' "$tmp/missing.log"
validate missing 0 3.22.6 x86_64 "$tmp/missing.log"
assert_eq "missing status" "$rc" 1
assert_contains "missing diag" "$out" "PASS_MARKERS=0"

cp "$tmp/valid.log" "$tmp/duplicate.log"
printf 'SCRIPTSBOX_TEST_RESULT=PASS\n' >> "$tmp/duplicate.log"
validate duplicate 0 3.22.6 x86_64 "$tmp/duplicate.log"
assert_eq "duplicate status" "$rc" 1
assert_contains "duplicate diag" "$out" "PASS_MARKERS=2"

cp "$tmp/valid.log" "$tmp/fail.log"
sed -i '/SCRIPTSBOX_TEST_RESULT=PASS/d' "$tmp/fail.log"
printf 'SCRIPTSBOX_TEST_RESULT=FAIL\n' >> "$tmp/fail.log"
validate fail 0 3.22.6 x86_64 "$tmp/fail.log"
assert_eq "fail status" "$rc" 1
assert_contains "fail diag" "$out" "FAIL_MARKERS=1"

cp "$tmp/valid.log" "$tmp/wrong-os.log"
sed -i 's/SCRIPTSBOX_OS=3.22.6/SCRIPTSBOX_OS=3.23.6/' "$tmp/wrong-os.log"
validate wrong-os 0 3.22.6 x86_64 "$tmp/wrong-os.log"
assert_eq "wrong-os status" "$rc" 1

cp "$tmp/valid.log" "$tmp/no-stage.log"
sed -i '/SCRIPTSBOX_STAGE=test/d' "$tmp/no-stage.log"
validate no-stage 0 3.22.6 x86_64 "$tmp/no-stage.log"
assert_eq "no-stage status" "$rc" 1

if [ "$failures" -ne 0 ]; then
  echo "DIAG_TEST_RESULT=FAIL failures=$failures"
  exit 1
fi
echo "DIAG_TEST_RESULT=PASS"
