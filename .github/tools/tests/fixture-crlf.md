---
schema_version: 1
script: fixture-crlf.sh
summary: "CRLF fixture used to verify entrypoint rejection in CI"
language: shell
platforms: ["GitHub Actions infrastructure tests"]
entrypoint: ".github/tools/test_providers.sh"
arguments: []
interaction: none
non_interactive: true
silent: false
dependencies:
  - {name: Bash, version: "unverified", required_for: "suite execution"}
  - {name: Docker, version: "unverified", required_for: "container provider cases in the suite"}
  - {name: "QEMU, cloud-image-utils and curl", version: "unverified", required_for: "VM provider cases in the suite"}
  - {name: sudo, version: "unverified", required_for: "QEMU package installation in the suite"}
  - {name: Git, version: "unverified", required_for: "repository archive"}
privileges: "CI runner user with passwordless sudo; the suite runs Docker and QEMU"
side_effects: ["The suite installs QEMU packages on the disposable runner", "The suite runs and removes Docker containers", "The suite boots disposable QEMU VMs and downloads Alpine images", "This individual CRLF case is rejected before fixture execution"]
validation:
  status: unverified
  tested_versions: []
  evidence: []
---

# CRLF entrypoint fixture

Documented invocation: `.github/tools/test_providers.sh` runs the complete provider regression suite on the GitHub-hosted Ubuntu 24.04 runner. See [`test_providers.md`](../test_providers.md) for shared CI prerequisites, suite-level privileges and side effects. The suite as a whole installs QEMU packages with `sudo`, runs and removes Docker containers, boots disposable QEMU VMs, and downloads Alpine images; this CRLF case itself is a hosted-only check that is rejected before fixture execution.

The suite invokes `.github/tools/run_compatibility.sh` with `TEST=.github/tools/tests/fixture-crlf.sh` and `PROVIDER=github-hosted`. The fixture header ends in CRLF while its body uses LF. The case verifies rejection with exit 2 before the fixture body runs. It does not independently prove that the explicit CR check is present, because the exact-shebang check also rejects the CRLF header. Expected CI evidence: `INFRA_CASE: crlf-entrypoint exit=2` and `INFRA_PASS: crlf-entrypoint exit 2`.
