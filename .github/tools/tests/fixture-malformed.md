---
schema_version: 1
script: fixture-malformed.sh
summary: "Shebang-less fixture used to verify entrypoint rejection in CI"
language: shell
platforms: ["GitHub Actions infrastructure tests"]
entrypoint: ".github/tools/test_providers.sh"
arguments: []
interaction: none
non_interactive: true
silent: false
dependencies:
  - {name: POSIX shell, version: "unverified", required_for: "declaration only"}
privileges: "Normal user"
side_effects: ["None; the compatibility runner rejects the missing shebang before execution"]
validation:
  status: unverified
  tested_versions: []
  evidence: []
---

# Malformed entrypoint fixture

CI-only fixture used by `.github/tools/test_providers.sh` on the GitHub-hosted Ubuntu runner. The test invokes `.github/tools/run_compatibility.sh` with `TEST=.github/tools/tests/fixture-malformed.sh` and `PROVIDER=github-hosted`. The file has no shebang, so a correct runner exits 2 before execution. Expected CI evidence: `INFRA_CASE: malformed-entrypoint exit=2` and `INFRA_PASS: malformed-entrypoint exit 2`.
