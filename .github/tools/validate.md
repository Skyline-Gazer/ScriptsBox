---
schema_version: 1
script: validate.py
summary: "Validate script documentation contracts and syntax"
language: python
platforms: ["Linux CI; other environments unverified"]
entrypoint: "python3 .github/tools/validate.py"
arguments: []
interaction: none
non_interactive: true
silent: false
dependencies:
  - {name: Python, version: "3.10+ (target; not runtime verified)", required_for: "execution"}
  - {name: PyYAML, version: "6.0.2 (CI pin)", required_for: "parse YAML"}
  - {name: Git, version: "unverified", required_for: "enumerate tracked files"}
  - {name: sh, version: "unverified", required_for: "POSIX shell syntax"}
  - {name: BusyBox, version: "unverified", required_for: "ash syntax"}
  - {name: dash, version: "unverified", required_for: "dash syntax"}
  - {name: bash, version: "unverified", required_for: "Bash syntax"}
privileges: "Read-only repository access; no root"
side_effects: []
validation:
  status: unverified
  tested_versions: []
  evidence: []
---

# Validator

Run from any directory with Python and PyYAML available. Requires a Git checkout and tracks only Git-indexed files. Takes no arguments; prints errors or a success summary. Does not execute user scripts, install dependencies or perform runtime tests. It validates metadata shape and recognized POSIX/Bash/Python syntax (including case-insensitive suffixes and supported shebangs) only; semantic review remains mandatory.
