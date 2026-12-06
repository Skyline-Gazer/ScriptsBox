---
schema_version: 1
script: fixture-malformed.sh
summary: "Shebang-less fixture used to verify entrypoint rejection"
language: shell
platforms: ["GitHub Actions infrastructure tests"]
entrypoint: "sh fixture-malformed.sh"
arguments: []
interaction: none
non_interactive: true
silent: false
dependencies:
  - {name: POSIX shell, version: "unverified", required_for: "declaration only"}
privileges: "Normal user"
side_effects: ["None; the runner rejects the missing shebang before execution"]
validation:
  status: unverified
  tested_versions: []
  evidence: []
---

# Malformed entrypoint fixture

Infrastructure-only fixture. The compatibility runner must reject it with exit 2 because it has no POSIX `sh` shebang. The body is never executed.
