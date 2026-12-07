## Changes

## Script documentation

- [ ] Each script has a matching Markdown document with complete YAML front matter.
- [ ] Parameters, interaction, terminal requirements, silent mode, dependencies, privileges and effects match the source.
- [ ] Index and test evidence updated where needed.
- [ ] Terminology is standard and wording is precise, clear and concise.

## Tests

Release PRs (base `main`):

- [ ] Declared compatibility matrix jobs and `infrastructure-tests` actually executed and passed in GitHub Actions.
- Record tested versions, architectures, commit SHAs, CI run URLs, scope and limitations. Do not claim unperformed tests.

Development PRs (base `dev`): record any static or CI evidence actually produced.

All test execution is CI-only; do not provision local environments.

## Review

CodeRabbit, Sourcery and Devin are advisory. Fix confirmed correctness, security and compatibility defects; explain false positives or intentionally rejected suggestions. Formal bot approval, rate-limited reviews and `SKIPPED` status are not merge requirements. See `docs/RULESET.md`.
