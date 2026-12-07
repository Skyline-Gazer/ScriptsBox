# Contributing

- `dev` is the development branch. Commit changes to `dev` or a short-lived branch created from `dev`; merge isolated work back into `dev`.
- `main` accepts same-repository `dev` → `main` pull requests only. Create the release PR directly from `dev`; do not retarget it. If a retarget occurs, verify fresh checks for the new base and current SHA. Never push directly to `main`, force-push, bypass checks, or auto-merge.
- Use merge commits to preserve shared history. Do not delete `dev`.
- Every script needs a matching `<stem>.md` in the same directory, an updated index entry, and actual evidence. Follow [documentation conventions](docs/CONVENTIONS.md) and [AGENTS.md](AGENTS.md).
- Local work is limited to reading, editing, diff/status/log, git/gh, and static reasoning. Do not install or run test dependencies, containers, VMs, or product scripts locally. All validation runs in GitHub Actions.

## CI-only validation

Tests, compatibility, regression, and functional validation run only on GitHub-hosted runners, containers, or QEMU VMs in GitHub Actions. Do not use `act`, a local virtual environment, local Docker/QEMU, a personal device, or production to replace them.

Valid evidence comes from GitHub Actions and records the run/job URL, workflow attempt, PR head SHA, base SHA, tested merge SHA, OS version, CPU architecture, provider, entrypoint, and result. Distinguish head, base, and synthetic merge commits.

Failed, cancelled, timed-out, skipped, or queued required jobs are not PASS. The compatibility planner validates the full inventory, runs all rows for affected script directories, and selects no runtime rows only for explicitly allowlisted repository prose. Shared CI/unknown changes and manual or weekly scheduled runs require the complete matrix and infrastructure tests. The always-running aggregate gate accepts a skipped runtime job only when the successful plan excludes that job; no new runtime evidence is claimed for unselected rows. Do not alter assertions, remove matrix entries, use `continue-on-error`, or hard-code exit status to manufacture success.

## Review and merge

CodeRabbit, Sourcery, and Devin are advisory. Evaluate findings, fix confirmed correctness, security, and compatibility defects, and explain false positives or rejected suggestions. Resolve completed threads when appropriate.

Review-bot rate limits, outages, `SKIPPED` status, missing formal approval, historical resolved findings, and non-actionable nitpicks do not block merging. Material defects do block merging.

A pull request may merge when the required GitHub Actions checks pass, documentation and compatibility claims are accurate, no known material defects remain, and the changes stay in scope. See [branch protection and merge policy](docs/RULESET.md).
