---
schema_version: 1
script: run_compatibility.sh
summary: "Execute one compatibility test"
language: shell
platforms: ["GitHub-hosted Ubuntu amd64/arm64"]
entrypoint: "bash .github/tools/run_compatibility.sh"
arguments: []
interaction: none
non_interactive: true
silent: false
dependencies:
  - {name: "Bash", version: "unverified", required_for: "execution"}
  - {name: "Docker", version: "unverified", required_for: "container provider"}
  - {name: "QEMU and cloud-image-utils", version: "unverified", required_for: "VM provider"}
  - {name: "curl and Python", version: "unverified", required_for: "VM image and seed"}
  - {name: "Git", version: "unverified", required_for: "archive"}
privileges: "CI runner user; passwordless sudo for QEMU package installation"
side_effects: ["Installs QEMU packages on the disposable runner", "Downloads Alpine images", "Runs and removes a Docker container", "Boots and removes a QEMU VM"]
validation:
  status: unverified
  tested_versions: []
  evidence: []
---

# Execute one compatibility test

Runs one validated matrix row in a disposable environment. It is invoked by the `execute` job in `.github/workflows/compatibility.yml` and by `.github/tools/test_providers.sh` in the `infrastructure-tests` job, on GitHub Actions. It is not intended for personal hosts.

## Inputs

All variables are required unless a default is stated. `IMAGE` is required for Docker and ignored otherwise.

| Variable | Meaning | Default |
| --- | --- | --- |
| `SCRIPT` | Production script path, used for the log header | none |
| `TEST` | Tracked test path (`scripts/*/tests/*.sh` or `.github/tools/tests/*.sh`) | none |
| `OS` | Expected OS identifier (`alpine`, `ubuntu`, `debian`) | none |
| `VERSION` | Expected version from the matrix | none |
| `ARCH` | `amd64` or `arm64`; checked against `uname -m` | none |
| `PROVIDER` | `docker`, `github-hosted` or `qemu` | none |
| `IMAGE` | Container image for Docker | none |
| `SECONDS_LIMIT` | Test timeout in seconds, 1–1200 | none |
| `SCRIPTSBOX_RUN_ID` | Docker name/label suffix | process ID |
| `QEMU_OVERHEAD` | Host watchdog allowance added to `SECONDS_LIMIT`, 30–900 | `420` |
| `SCRIPTSBOX_FIXTURE_MODE` | `pass`, `fail`, `term`, `hang` or `kill-parent`; infrastructure tests only | `pass` |
| `SCRIPTSBOX_GUEST_DELAY` | Seconds to delay the guest test start, 0–300; infrastructure tests only | `0` |

Example (placeholders, CI only):

```sh
SCRIPT=scripts/<category>/<script>.sh \
TEST=scripts/<category>/tests/<test>.sh \
OS=alpine VERSION=3.22.6 ARCH=amd64 PROVIDER=qemu SECONDS_LIMIT=900 \
  bash .github/tools/run_compatibility.sh
```

## Dependencies and setup

- Hosted runner: Docker, Bash, Git, curl and Python are preinstalled on `ubuntu-24.04`.
- QEMU provider on amd64: `sudo apt-get install -y qemu-system-x86 cloud-image-utils`; on arm64: `sudo apt-get install -y qemu-system-arm qemu-efi-aarch64 cloud-image-utils`. The script runs `apt-get update` and the matching install on the disposable runner.
- Alpine image: downloaded from `dl-cdn.alpinelinux.org` and checked against the published SHA512. This detects archive corruption or mismatch; it is not independent signature verification.
- Container provider: `docker run --pull always` pulls the allowlisted image.
- No dependency is installed on a developer machine.

## Privileges and side effects

The CI user needs passwordless `sudo` for QEMU packages. Docker requires the runner user's Docker access. The script downloads images, boots a disposable VM or container, and removes them. It does not modify the repository. The VM executes the tracked test as root inside the guest; the container test runs under the image's default user. Test entrypoints are executed with `sh` on every provider; they must be POSIX `sh` scripts whose first line is exactly `#!/bin/sh` or `#!/usr/bin/env sh`, terminated by LF; other shebangs, CRLF, and a missing final newline are rejected with exit 2.

## Timeouts and cleanup

- Every hosted, Docker and guest test command uses `timeout -k`: `SECONDS_LIMIT` is the SIGTERM deadline, and the hard bound is `SECONDS_LIMIT` plus the kill-after interval (5 s hosted, 10 s Docker/guest, 30 s QEMU host watchdog). The QEMU watchdog budget is `SECONDS_LIMIT + QEMU_OVERHEAD`; its hard bound adds the 30-second kill-after. Numeric inputs with leading zeros are rejected; values outside the documented ranges exit 2. The QEMU interval is measured with a monotonic clock. Infrastructure tests assert the guest stage, the watchdog budget and an upper bound separately from setup time.
- Docker containers are named, tracked with `--cidfile` and labeled; an `EXIT` trap runs `docker rm -f`. Killing the Docker client after the kill-after interval does not stop the container, so the trap is required.
- QEMU temporary disks, seed and serial logs are removed by the `EXIT` trap after diagnostics.
- A missing `SCRIPTSBOX_TEST_RESULT=PASS`, a `FAIL` marker, a nonzero QEMU exit or a watchdog timeout fails the job.

## Failure diagnostics

On QEMU failure, the script prints `SCRIPTSBOX_DIAG=QEMU_EXIT=... PASS_MARKERS=... FAIL_MARKERS=...` and forwards only exact marker names with constrained values emitted by the guest wrapper or product test: `SCRIPTSBOX_GUEST_STARTED`; `SCRIPTSBOX_STAGE` (`delay`, `extract`, `verify`, `test`, `install`, `verify-install`, `verify-http-fixture`, `verify-public-fixture`, `validate-client`, `proxy-before-update`, `update`, `proxy-after-update`, `reject-reinstall`, `passed`); `SCRIPTSBOX_OS` (`3.22.6`, `3.23.6`); `SCRIPTSBOX_ARCH` (`x86_64`, `aarch64`); `SCRIPTSBOX_TEST_RESULT` (`PASS`, `FAIL`); `SCRIPTSBOX_XRAY_BEFORE`/`AFTER` (`26.x.y`); `SCRIPTSBOX_EXTERNAL_DEPENDENCY` (`DIRECT_HTTPS_UNREACHABLE`, `UNEXPECTED_RESPONSE`); `SCRIPTSBOX_HTTP_FIXTURE=FAIL`; `SCRIPTSBOX_CLIENT_CONFIG=INVALID`; `SCRIPTSBOX_CLIENT_PROCESS` (`RUNNING`, `EXITED`); `SCRIPTSBOX_CLIENT_ERROR` (`REALITY_AUTH_OR_HANDSHAKE`, `CONNECTION_FAILED`, `TIMEOUT`); `SCRIPTSBOX_PUBLIC_PROXY` (`PASS`, `UNEXPECTED_RESPONSE`); `SCRIPTSBOX_PRIVATE_PROXY` (`UNEXPECTED_SUCCESS`, `BLOCKED`); `SCRIPTSBOX_CURL_EXIT` (0–255); and the fixture's `FIXTURE` values. Unknown names, invalid values and all other serial content are dropped. The same sanitizer runs on success and failure. A nonzero QEMU exit status is propagated unchanged; a zero QEMU exit with missing, duplicated or FAIL result markers exits 1. Docker and hosted failures print a fixed exit category. `compatibility.log` is uploaded as an artifact for 30 days.

## Supported and unverified environments

Verified by CI only after the exact matrix row passes: Docker Alpine/Ubuntu/Debian, GitHub-hosted Ubuntu VM, and QEMU Alpine 3.22.6/3.23.6 on amd64 and arm64. The product matrix currently contains only the four Alpine QEMU rows. Docker and hosted providers are exercised by `.github/tools/test_providers.sh`, not by the product matrix. arm64 QEMU uses TCG, not KVM. Bare-metal is rejected. Provider NAT, public IPv6 ingress and real VPS behavior are outside this script.

The positive proxy test depends on a public HTTPS endpoint (`example.com`); an endpoint outage is classified separately but still fails the test. See `docs/CONVENTIONS.md` for why a controlled endpoint inside CI is not currently reachable through the installed outbound.