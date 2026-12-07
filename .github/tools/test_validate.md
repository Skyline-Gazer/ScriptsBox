---
schema_version: 1
script: test_validate.py
summary: "Regression tests for script documentation validation"
language: python
platforms: ["Linux CI"]
entrypoint: "python3 -m unittest discover -s .github/tools -p 'test_*.py'"
arguments: []
interaction: none
non_interactive: true
silent: false
dependencies:
  - {name: Python, version: "3.10+ (target)", required_for: "unittest"}
  - {name: PyYAML, version: "6.0.2 (CI pin)", required_for: "validator import"}
  - {name: sh, version: "unverified", required_for: "syntax fixtures"}
  - {name: bash, version: "unverified", required_for: "syntax fixtures"}
privileges: "Normal user"
side_effects: ["Creates temporary test files and runs shell syntax checks; removes test directory on exit"]
validation:
  status: unverified
  tested_versions: []
  evidence: []
---

# Validator regression tests

Run the entrypoint with the listed dependencies. Tests reject invalid Python and shell syntax, recognize quoted and flow YAML script keys, and reject uncategorized scripts. No production script is executed. No silent mode. Results must be read from CI.
