## Changes

## Script documentation

- [ ] Each script has a matching Markdown document with complete YAML front matter.
- [ ] Parameters, interaction, terminal requirements, silent mode, dependencies, privileges and effects match the source.
- [ ] Index and test evidence updated where needed.
- [ ] Terminology is standard and wording is precise, clear and concise.

## Tests

Release PRs (base `main`):

- [ ] All declared compatibility matrix jobs and `infrastructure-tests` actually executed and passed in GitHub Actions; tested versions, commit SHAs and limitations recorded. No skipped, cancelled, timed-out or mocked E2E.

Development PRs (base `dev`): no compatibility matrix is required; record any static or CI evidence that was actually produced.

List commands, results, tested versions and limitations. Do not claim unperformed tests. All test execution is CI-only; do not provision local environments.

## Review

For release PRs: base main, head dev (same repository); CI, CodeRabbit approval, and completed reviews by CodeRabbit, Sourcery and any other enabled review bot (including Devin Review if enabled) on latest commit required. For each finding, provide fix commit and test evidence (or substantiated false-positive evidence), request reviewer confirmation, and resolve only confirmed threads. No skipped/rate-limited reviews or unresolved comments. No merge before Owner authorization. Workflows are defined by the PR and can be modified by it; required check success is not proof that requirements were enforced. See `docs/RULESET.md` for enforceable and operational controls.