---
schema_version: 1
script: qemu_diagnostics.sh
summary: "Fixed-marker QEMU log sanitizer and result validator"
language: shell
platforms: ["GitHub-hosted Linux"]
entrypoint: "source qemu_diagnostics.sh"
arguments: []
interaction: none
non_interactive: true
silent: false
dependencies:
  - {name: Bash, version: "unverified", required_for: "execution"}
  - {name: grep, version: "unverified", required_for: "marker counts"}
privileges: "None; reads a log file and writes to stdout"
side_effects: ["Reads the supplied QEMU log", "Writes allowed marker lines or a fixed diagnostic summary"]
validation:
  status: unverified
  tested_versions: []
  evidence: []
---

# QEMU diagnostics library

Internal library sourced by `.github/tools/run_compatibility.sh` and exercised by `.github/tools/tests/test_qemu_diagnostics.sh`.

`sanitize_diagnostics <log>` forwards only exact marker names with constrained values emitted by the guest wrapper or the product entrypoint. Unknown names, invalid values and all other serial-console content are dropped.

`qemu_validate_result <log> <qemu_status> <expected_os> <expected_arch>` prints the sanitized diagnostics and returns the original nonzero QEMU status. When QEMU succeeds, it returns 1 if the log has anything other than exactly one `SCRIPTSBOX_TEST_RESULT=PASS`, zero `FAIL` markers, exactly one expected `SCRIPTSBOX_OS`, exactly one expected `SCRIPTSBOX_ARCH`, and exactly one `SCRIPTSBOX_STAGE=test`; otherwise it returns 0.

The allowed marker names and values are documented in `.github/tools/run_compatibility.md`. No raw serial output, configuration, credentials or UUIDs are printed.
