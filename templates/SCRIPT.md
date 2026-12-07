---
schema_version: 1
script: example.sh
summary: "Describe actual behavior"
language: shell
platforms: ["unverified"]
entrypoint: "sh example.sh"
arguments: []
interaction: none
non_interactive: true
silent: false
dependencies:
  - {name: "POSIX shell", version: "unverified", required_for: "execution"}
privileges: "Describe required permissions"
side_effects: []
testing:
  required: true
  type: e2e
  test_matrix:
    - os: alpine
      versions: ["3.22"]
      architectures: [amd64]
      environment: {type: container, provider: docker}
      entrypoint: tests/test_example.sh
      timeout_seconds: 120
validation:
  status: unverified
  tested_versions: []
  evidence: []
---

# Script name

## Purpose

## Usage and parameters

List all commands, flags, defaults, accepted values and examples.

## Interaction and silent mode

Explain terminal requirements, prompts, stdin and quiet mode (or lack thereof).

## Dependencies and supported environments

## Privileges and side effects

## Verification and tested versions

Record actual test commands, environment, versions, date, result and evidence; distinguish static and runtime tests.

## Limitations and recovery

## References
