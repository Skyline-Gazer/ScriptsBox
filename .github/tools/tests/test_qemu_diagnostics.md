---
schema_version: 1
script: test_qemu_diagnostics.sh
summary: "Synthetic regression tests for QEMU fixed-marker diagnostics"
language: shell
platforms: ["GitHub-hosted Linux"]
entrypoint: "bash test_qemu_diagnostics.sh"
arguments: []
interaction: none
non_interactive: true
silent: false
dependencies:
  - {name: Bash, version: "unverified", required_for: "execution"}
  - {name: sed, version: "unverified", required_for: "synthetic log variants"}
privileges: "None; synthetic logs only"
side_effects: ["Writes temporary synthetic logs under the runner temp directory"]
validation:
  status: unverified
  tested_versions: []
  evidence: []
---

# QEMU diagnostics regression tests

Runs only in GitHub Actions as the first step of `.github/tools/test_providers.sh` in the `infrastructure-tests` job.

Uses synthetic serial logs only. Covers valid markers, unknown marker names, known marker names with invalid or sensitive-looking values, marker injection on success and failure, original nonzero QEMU status propagation, missing/duplicate/FAIL result markers, and the exact success validation path. It does not boot QEMU.
