---
schema_version: 1
script: generate_matrix.py
summary: "Generate compatibility test matrix"
language: python
platforms: ["GitHub-hosted Linux"]
entrypoint: "python3 .github/tools/generate_matrix.py"
arguments:
  - {name: "--plan", description: "Select impact scope and write GitHub Actions outputs (CI only)", interactive: false}
interaction: none
non_interactive: true
silent: false
dependencies:
  - {name: "Python", version: "3.10+ target", required_for: "execution"}
  - {name: "PyYAML", version: "6.0.2 CI pin", required_for: "metadata"}
  - {name: "Git", version: "unverified", required_for: "tracked paths"}
privileges: "CI runner user (read-only repository access)"
side_effects: []
validation:
  status: unverified
  tested_versions: []
  evidence: []
---

# Generate compatibility test matrix

Reads Git-tracked scripts under `scripts/` and their Markdown documents, validates the `testing` metadata, and prints one GitHub Actions matrix object to stdout. It never executes a script or a test.

## Inputs and outputs

- Input: tracked files, each production script's YAML front matter, and the checked-in allowlist in `generate_matrix.py`.
- Output: a single JSON object `{"include": [...]}`; each row contains `script`, `os`, `version`, `arch`, `environment`, `provider`, `runner`, `image`, `test`, `timeout` and `id`.
- Exit 0 with JSON on success; exit nonzero with a message on stderr for any invalid input.

Expected shape for a QEMU row:

```json
{"include":[{"script":"scripts/networking/natvps-init/init.sh","os":"alpine","version":"3.22.6","arch":"amd64","environment":"vm","provider":"qemu","runner":"ubuntu-24.04","image":"","test":"scripts/networking/natvps-init/tests/test_init.sh","timeout":900,"id":1}]}
```

## CI setup

The plan job in `.github/workflows/compatibility.yml` runs on `ubuntu-24.04`:

```sh
python3 -m venv .venv
.venv/bin/pip install PyYAML==6.0.2
matrix=$(.venv/bin/python .github/tools/generate_matrix.py)
```

The same dependency installation is used by the `script-docs` job for the validator tests. Do not install or run this locally; results must come from GitHub Actions.

## Change-aware planning

The default invocation still generates and validates the complete matrix. With `--plan`, the full inventory is validated first, then the PR merge commit is checked against the exact event base and head parents and diffed against the base using NUL-delimited paths with rename detection disabled (both paths are considered). Checkout must have full Git history. No PR titles, labels or user-supplied path filters determine scope.

- `docs`: only the explicit repository-prose allowlist; zero runtime rows, no new compatibility evidence.
- `scoped`: changes entirely within current script directories (including companion docs/tests); all rows in affected directories, including nested scripts.
- `full`: shared/unknown paths, CI and workflow changes, unmatched deletions/renames, empty changes, manual and scheduled runs. Invalid history or metadata fails the plan instead of skipping tests.

The gate runs in every PR and accepts skipped runtime jobs only when the successful plan explicitly excludes them. The infrastructure job runs for full scope. Weekly schedule runs full CI on the default branch; manual runs also use full scope.

## Validation rules

- `testing` must be exactly `{required, type, test_matrix}`; `required` must be `true`, `type` must be `e2e`, and the matrix must be nonempty.
- Each group must contain exactly `os`, `versions`, `architectures`, `environment`, `entrypoint` and `timeout_seconds`.
- Versions and architectures must be nonempty string lists; their Cartesian product is expanded.
- `entrypoint` must match `tests/*.sh` relative to the script, must be a tracked, non-symlinked regular file, and its first line must be exactly `#!/bin/sh` or `#!/usr/bin/env sh`, terminated by LF. CRLF or a missing final newline is rejected.
- `timeout_seconds` must be an integer from 10 to 1200.
- Supported environments: Docker (`alpine`, `ubuntu`, `debian` allowlisted versions), GitHub-hosted Ubuntu VM, and QEMU Alpine (`3.22.6`, `3.23.6`). Bare-metal and unknown providers fail.
- Duplicate `(os, version, arch, environment, provider)` rows fail.
- Test helpers under a `tests/` directory are skipped; they are not production scripts.
- Each group is rejected before expansion when its version × architecture product would exceed 256 rows; YAML duplicate keys, missing front matter and a cumulative matrix over 256 rows also fail.

## Verification

- Unit tests: `.github/tools/test_generate_matrix.py`, run by `script-docs` with `python3 -m unittest discover -s .github/tools -p 'test_*.py'`.
- The plan job itself proves that the checked-in matrix generates successfully on the current commit.
- A successful generation does not prove that any provider runs; `infrastructure-tests` and the four Alpine QEMU rows provide runtime evidence.

## Limits and errors

The generator validates shape and the allowlist only. It cannot detect a weakened test assertion, an unsupported guest behavior, or an external endpoint outage. It does not inspect workflow files, so a PR can still modify the jobs that consume the matrix; see `docs/RULESET.md`.

Errors are reported as `ValueError` messages naming the script and reason, and the job fails. There is no silent skip or fallback to a successful result. Planned selection never removes rows from an affected script's declared matrix. If a script's metadata is invalid, the plan job fails and `compatibility-tests` fails closed.
