---
schema_version: 1
script: test_providers.sh
summary: "Regression tests for compatibility providers and timeouts"
language: shell
platforms: ["GitHub-hosted Ubuntu 24.04 amd64"]
entrypoint: "bash .github/tools/test_providers.sh"
arguments: []
interaction: none
non_interactive: true
silent: false
dependencies:
  - {name: Bash, version: "unverified", required_for: "execution"}
  - {name: Docker, version: "unverified", required_for: "container provider"}
  - {name: "QEMU, cloud-image-utils and curl", version: "unverified", required_for: "VM provider"}
  - {name: sudo, version: "unverified", required_for: "QEMU package installation"}
  - {name: Git, version: "unverified", required_for: "repository archive"}
privileges: "CI runner user with passwordless sudo"
side_effects: ["Installs QEMU packages on the disposable runner", "Runs and removes Docker containers", "Boots disposable QEMU VMs", "Downloads Alpine images"]
validation:
  status: unverified
  tested_versions: []
  evidence: []
---

# Compatibility provider regression tests

Runs only in GitHub Actions (`CI=true`) on the amd64 `ubuntu-24.04` runner. The workflow job `infrastructure-tests` invokes it; do not run it on a personal host. It exercises the real `run_compatibility.sh` with `.github/tools/tests/fixture.sh`.

## Cases

| Provider | Case | Expected result |
| --- | --- | --- |
| github-hosted | pass | Exit 0, `E2E PASS` |
| github-hosted | fail | Nonzero; `SCRIPTSBOX_DIAG=HOSTED_EXIT=3` |
| github-hosted | ignores SIGTERM | Exit 137, `FIXTURE=TERM_IGNORED`, within the 5-second deadline plus 5-second kill-after and allowance (15-second bound) |
| github-hosted | wrong OS version | Nonzero before the test |
| docker | pass | Exit 0 |
| docker | fail | Nonzero; `SCRIPTSBOX_DIAG=DOCKER_EXIT=3` |
| docker | ignores SIGTERM | Exit 137, `FIXTURE=TERM_IGNORED`, within the 15-second deadline plus 10-second kill-after and allowance (30-second bound); no container remains for `scriptsbox-run` |
| qemu | pass | Exit 0; one `SCRIPTSBOX_TEST_RESULT=PASS` marker |
| qemu | test failure | Nonzero; `FAIL_MARKERS=1` |
| qemu | missing marker (wrapper killed) | Nonzero; `PASS_MARKERS=0` and QEMU diagnostics |
| qemu | host watchdog timeout | Nonzero; `SCRIPTSBOX_STAGE=delay`, `QEMU_EXIT=124` or `137`, `SCRIPTSBOX_QEMU_BUDGET=OK` for the 250-second watchdog interval, with `SCRIPTSBOX_QEMU_ELAPSED` at most 295 seconds |
| qemu | guest test timeout | Nonzero; `SCRIPTSBOX_STAGE=test`, `QEMU_EXIT=0`, `FAIL_MARKERS=1` |
| any | unsupported provider, architecture, timeout, leading-zero input, oversized digit string, numeric boundary violation, non-POSIX `sh` entrypoint, CRLF shebang, or missing shebang | Exit 2 |

## Dependencies and CI setup

The job first runs `.github/tools/tests/test_qemu_diagnostics.sh`, which uses synthetic serial logs only. It covers exact marker allowlisting, unknown marker names, known names with invalid or sensitive-looking values, marker injection on both success and failure, original nonzero QEMU status propagation, and missing, duplicate and FAIL result markers. The real QEMU cases below cover boot, marker absence, host watchdog, guest timeout, provider SIGTERM handling, numeric boundaries and process cleanup. Timeout elapsed values use a monotonic clock.

The workflow uses `actions/checkout` with `persist-credentials: false`. `run_compatibility.sh` installs QEMU and `cloud-image-utils` with `sudo apt-get`; the runner image already provides Docker, Bash, Git and curl. No test dependency is installed locally or persisted outside the disposable runner.

## Timeouts and cleanup

`run_compatibility.sh` uses `timeout -k` for the hosted, Docker and guest test commands and for the host QEMU watchdog. Docker containers are tracked with `--cidfile`, a run label and an `EXIT` trap, so a container is removed even when the Docker client is killed after the kill-after interval. QEMU temporary disks, seeds and serial logs are removed by the `EXIT` trap after sanitized failure diagnostics are printed.

## Verification and limits

Results are read from the `infrastructure-tests` job log and the `infrastructure-attempt-<N>` artifact. A manual `workflow_dispatch` run of `Compatibility` with `force_failure=true` verifies that `compatibility-tests` rejects a failed plan while the infrastructure job still runs, isolating the plan assertion; it is not a release check. Passing these cases verifies failure propagation, timeout enforcement and cleanup for the listed providers on `ubuntu-24.04` amd64. It does not verify arm64 runners, other operating systems, host kernel virtualization, or the product installation itself; the Alpine matrix remains the product E2E test.