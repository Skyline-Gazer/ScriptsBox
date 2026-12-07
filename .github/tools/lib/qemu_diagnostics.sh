#!/bin/bash
# Fixed-marker diagnostics for QEMU guest logs.
# Only marker names and values emitted by the guest wrapper or the product
# entrypoint are forwarded. Everything else is dropped before upload.

sanitize_diagnostics() {
  local log=$1 line key value
  while IFS= read -r line; do
    case "$line" in
      SCRIPTSBOX_GUEST_STARTED) printf '%s\n' "$line" ;;
      FIXTURE=PASS|FIXTURE=FAIL|FIXTURE=TERM_IGNORED|FIXTURE=HANG|FIXTURE=KILL_PARENT)
        printf '%s\n' "$line" ;;
      SCRIPTSBOX_*=*)
        key=${line%%=*}
        value=${line#*=}
        case "$key" in
          SCRIPTSBOX_STAGE)
            case "$value" in
              delay|extract|verify|test|install|verify-install|verify-http-fixture|verify-public-fixture|validate-client|proxy-before-update|update|proxy-after-update|reject-reinstall|passed)
                printf '%s\n' "$line" ;;
            esac ;;
          SCRIPTSBOX_OS)
            case "$value" in 3.22.6|3.23.6) printf '%s\n' "$line" ;; esac ;;
          SCRIPTSBOX_ARCH)
            case "$value" in x86_64|aarch64) printf '%s\n' "$line" ;; esac ;;
          SCRIPTSBOX_TEST_RESULT)
            case "$value" in PASS|FAIL) printf '%s\n' "$line" ;; esac ;;
          SCRIPTSBOX_XRAY_BEFORE|SCRIPTSBOX_XRAY_AFTER)
            if [[ "$value" =~ ^26\.[0-9]+\.[0-9]+$ ]]; then printf '%s\n' "$line"; fi ;;
          SCRIPTSBOX_EXTERNAL_DEPENDENCY)
            case "$value" in DIRECT_HTTPS_UNREACHABLE|UNEXPECTED_RESPONSE) printf '%s\n' "$line" ;; esac ;;
          SCRIPTSBOX_HTTP_FIXTURE)
            if [ "$value" = FAIL ]; then printf '%s\n' "$line"; fi ;;
          SCRIPTSBOX_CLIENT_CONFIG)
            if [ "$value" = INVALID ]; then printf '%s\n' "$line"; fi ;;
          SCRIPTSBOX_CLIENT_PROCESS)
            case "$value" in RUNNING|EXITED) printf '%s\n' "$line" ;; esac ;;
          SCRIPTSBOX_CLIENT_ERROR)
            case "$value" in REALITY_AUTH_OR_HANDSHAKE|CONNECTION_FAILED|TIMEOUT) printf '%s\n' "$line" ;; esac ;;
          SCRIPTSBOX_PUBLIC_PROXY)
            case "$value" in PASS|UNEXPECTED_RESPONSE) printf '%s\n' "$line" ;; esac ;;
          SCRIPTSBOX_PRIVATE_PROXY)
            case "$value" in UNEXPECTED_SUCCESS|BLOCKED) printf '%s\n' "$line" ;; esac ;;
          SCRIPTSBOX_CURL_EXIT)
            if [[ "$value" =~ ^([0-9]|[1-9][0-9]|1[0-9][0-9]|2[0-4][0-9]|25[0-5])$ ]]; then printf '%s\n' "$line"; fi ;;
        esac ;;
    esac
  done < "$log"
  return 0
}

# Validate one QEMU result and print only fixed diagnostics.
# Returns the original nonzero QEMU status; returns 1 when QEMU succeeded but
# the guest result markers are missing, duplicated or indicate failure.
qemu_validate_result() {
  local log=$1 status=$2 expected_os=$3 expected_arch=$4
  local pass fail os arch stage failed=0
  pass=$(grep -Fxc 'SCRIPTSBOX_TEST_RESULT=PASS' "$log" || true)
  fail=$(grep -Fxc 'SCRIPTSBOX_TEST_RESULT=FAIL' "$log" || true)
  os=$(grep -Fxc "SCRIPTSBOX_OS=$expected_os" "$log" || true)
  arch=$(grep -Fxc "SCRIPTSBOX_ARCH=$expected_arch" "$log" || true)
  stage=$(grep -Fxc 'SCRIPTSBOX_STAGE=test' "$log" || true)
  pass=${pass:-0}; fail=${fail:-0}; os=${os:-0}; arch=${arch:-0}; stage=${stage:-0}
  if [ "$status" -ne 0 ] || [ "$pass" -ne 1 ] || [ "$fail" -ne 0 ] ||
     [ "$os" -ne 1 ] || [ "$arch" -ne 1 ] || [ "$stage" -ne 1 ]; then
    failed=1
    printf 'SCRIPTSBOX_DIAG=QEMU_EXIT=%s PASS_MARKERS=%s FAIL_MARKERS=%s\n' "$status" "$pass" "$fail"
  fi
  sanitize_diagnostics "$log"
  if [ "$status" -ne 0 ]; then
    return "$status"
  fi
  [ "$failed" -eq 0 ]
}
