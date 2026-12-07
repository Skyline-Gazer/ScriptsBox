---
schema_version: 1
script: fixture.sh
summary: "Minimal fixture for compatibility provider tests"
language: shell
platforms: ["GitHub-hosted Linux", "Alpine container", "Alpine QEMU guest"]
entrypoint: "sh fixture.sh"
arguments: []
interaction: none
non_interactive: true
silent: false
dependencies:
  - {name: POSIX shell, version: "unverified", required_for: "execution"}
privileges: "Normal user; kill-parent mode signals its parent, the guest test wrapper"
side_effects: ["In term and hang modes sleeps until the caller's timeout or kill; kill-parent terminates the guest test wrapper"]
validation:
  status: unverified
  tested_versions: []
  evidence: []
---

# Provider fixture

Infrastructure regression fixture, not a production script. `SCRIPTSBOX_FIXTURE_MODE` selects a behavior:

| Mode | Behavior |
| --- | --- |
| pass (default) | Prints `FIXTURE=PASS` and exits 0 |
| fail | Prints `FIXTURE=FAIL` and exits 3 |
| term | Ignores SIGTERM and sleeps up to 600 seconds |
| hang | Sleeps up to 600 seconds |
| kill-parent | Terminates its parent, the guest test wrapper, so no result marker is written, exercising missing-marker diagnostics |

The fixture is invoked only by `.github/tools/test_providers.sh` on GitHub Actions. It must not be added to a production script's test matrix. `run_compatibility.sh` rejects any mode outside this list. No credentials, files or network access are used.