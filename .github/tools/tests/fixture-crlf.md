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
  - {name: POSIX shell, version: "unverified", required_for: "shebang declaration only"}
privileges: "Normal user"
side_effects: ["None; the compatibility runner rejects the CRLF shebang before execution"]
validation:
  status: unverified
  tested_versions: []
  evidence: []
---

# CRLF entrypoint fixture

CI-only fixture used by `.github/tools/test_providers.sh` on the GitHub-hosted Ubuntu runner. The test invokes `.github/tools/run_compatibility.sh` with `TEST=.github/tools/tests/fixture-crlf.sh` and `PROVIDER=github-hosted`; no VM or container is started for this case.

The header ends in CRLF while the body uses LF. A correct runner rejects the header with exit 2 before executing the body; if the CR check regresses, the body runs and exits 0, so the `crlf-entrypoint` assertion fails. Expected CI evidence: `INFRA_CASE: crlf-entrypoint exit=2` and `INFRA_PASS: crlf-entrypoint exit 2`.
