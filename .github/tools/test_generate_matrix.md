---
schema_version: 1
script: test_generate_matrix.py
summary: "Regression tests for the compatibility matrix generator"
language: python
platforms: ["Linux CI"]
entrypoint: "python3 -m unittest discover -s .github/tools -p 'test_*.py'"
arguments: []
interaction: none
non_interactive: true
silent: false
dependencies:
  - {name: Python, version: "3.10+ (target)", required_for: "unittest"}
  - {name: PyYAML, version: "6.0.2 (CI pin)", required_for: "metadata parsing"}
privileges: "Normal user"
side_effects: ["Creates temporary directories for fixtures; removes them on exit"]
validation:
  status: unverified
  tested_versions: []
  evidence: []
---

# Matrix generator regression tests

Run with the `script-docs` CI job: `python3 -m unittest discover -s .github/tools -p 'test_*.py'`. Tests mock Git calls and do not invoke Docker; they patch `generate_matrix.ROOT` and the tracked-file list and use temporary files.

Covered cases: legal Cartesian expansion; unknown OS version; unknown architecture; unsupported provider including bare-metal; empty or invalid version/architecture lists; duplicate environments; missing and untracked entrypoints; illegal entrypoint paths; invalid timeouts (out of range, boolean, string); missing or invalid `testing` metadata; duplicate YAML keys; absent front matter; empty matrix; matrix over 256 jobs; and exclusion of test helpers under `tests/` from production matrices.

Scope tests also cover allowlisted prose, affected and unrelated script directories, multi-script and nested scopes, additions, rename sides, unknown paths, shared tools, empty inventory, and exact merge-parent validation. Gate tests also execute the actual aggregate shell step in GitHub Actions against positive and negative result combinations, including failed/cancelled plans, unexpected skips, invalid counts and failed selected rows. Passing tests establish generator input, scope and aggregation logic only. They do not execute a matrix row or prove that a provider runs; `.github/tools/test_providers.sh` covers provider execution in CI.
