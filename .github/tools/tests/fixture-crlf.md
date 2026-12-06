---
schema_version: 1
script: fixture-crlf.sh
summary: "CRLF fixture used to verify entrypoint rejection"
language: shell
platforms: ["GitHub Actions infrastructure tests"]
entrypoint: "sh fixture-crlf.sh"
arguments: []
interaction: none
non_interactive: true
silent: false
dependencies:
  - {name: POSIX shell, version: "unverified", required_for: "shebang declaration only"}
privileges: "Normal user"
side_effects: ["None; the runner rejects the CRLF shebang before execution"]
validation:
  status: unverified
  tested_versions: []
  evidence: []
---

# CRLF entrypoint fixture

Infrastructure-only fixture. The compatibility runner must reject it with exit 2 because its first line ends in CRLF, while the contract requires a POSIX `sh` shebang terminated by LF. The body is never executed.
