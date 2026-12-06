---
schema_version: 1
script: fixture-bash.sh
summary: "Non-POSIX fixture used to verify entrypoint rejection"
language: shell
platforms: ["GitHub Actions infrastructure tests"]
entrypoint: "bash fixture-bash.sh"
arguments: []
interaction: none
non_interactive: true
silent: false
dependencies:
  - {name: Bash, version: "unverified", required_for: "shebang declaration only"}
privileges: "Normal user"
side_effects: ["None; the runner rejects the shebang before execution"]
validation:
  status: unverified
  tested_versions: []
  evidence: []
---

# Non-POSIX entrypoint fixture

Infrastructure-only fixture. `run_compatibility.sh` must reject this file with exit 2 because its first line is `#!/bin/bash`, while compatibility test entrypoints are executed with POSIX `sh`. The body is never executed.
