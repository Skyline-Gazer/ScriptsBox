# Branch protection and merge policy

This file records the active GitHub settings and the merge policy. Readback: 2026-12-07. Rulesets are maintained by the Owner in GitHub; a pull request cannot change them.

## protect-main (ID 28760795)

- Enforcement: Active. Target: `refs/heads/main`. Bypass actors: empty.
- Rules: restrict deletions; block non-fast-forward updates.
- Pull request required before merging.
- Required approving reviews: **0**.
- Dismiss stale reviews on push: false.
- Code owner review: false.
- Require approval of the most recent reviewable push: false.
- Required review thread resolution: false.
- Require extra approval for unattributed changes: false.
- Allowed merge methods: merge, squash, rebase.
- Required status checks, strict (branch must be up to date):
  - `script-docs` — GitHub Actions, integration 15368
  - `release-source` — GitHub Actions, integration 15368
  - `compatibility-tests` — GitHub Actions, integration 15368

These three checks cover documentation and syntax validation, release-source validation, change-aware compatibility planning and execution, infrastructure tests when required, and fail-closed aggregation. No separate bot-approval check is required.

## protect-dev (ID 28760856)

- Enforcement: Active. Target: `refs/heads/dev`. Bypass actors: empty.
- Rules: restrict deletions; block non-fast-forward updates.
- No pull-request requirement and no required checks. Direct commits to `dev` are permitted.

## Review tools

CodeRabbit, Sourcery, and Devin are advisory. Evaluate and fix confirmed correctness, security, and compatibility defects; explain false positives; resolve completed threads when appropriate.

Authorized maintainers may dismiss an obsolete automated review after verifying that its substantive findings have been addressed. Record a concise dismissal reason and never dismiss a review to conceal unresolved material defects.

The following do not block merging: review-bot rate limits, service outages, `SKIPPED` status, lack of formal bot approval, historical resolved findings, and non-actionable nitpicks. Known material defects do not become acceptable because a bot is unavailable.

`allow_author_approval: false` remains while automatic approval configuration is present. Automatic approval is not a merge dependency.

## Merge criteria

A pull request may merge when:

1. Required GitHub Actions checks pass on the current candidate.
2. Script documentation and compatibility claims are accurate.
3. No known material correctness, security, or compatibility defects remain.
4. Changes remain within the intended scope.

No separate Owner approval, formal review-bot approval, Review Closure Gate, SPEC Freeze, or PLAN Freeze is required for routine script changes.

## Workflow trust boundary

`pull_request` workflows run the definition from the pull request, so required check success does not by itself prove that the intended matrix or tests ran. Workflow changes require normal code review. A `workflow_dispatch` run does not satisfy a pull-request required check.

`edited` runs the same planning and required checks as other release PR events; title/metadata changes cannot select a reduced scope. Concurrency keys include the event action and SHA.

The planner validates the entire declared matrix, verifies the tested merge SHA and its base/head parents, then compares the base and merge trees. Explicitly allowlisted repository-level prose changes need no product E2E; script-directory changes run every declared row in the affected directories. Shared/unknown paths (including CI/workflow changes), unmatched deletions, manual runs, and weekly scheduled runs require full compatibility and infrastructure tests. Invalid plans and any failure or unexpected skip in a required job fail the aggregate gate. Unselected rows are not new runtime evidence.

## Owner decisions

- **OD-04** — external HTTPS endpoint accepted with fail-closed behavior; controlled fixture remains tracked in issue #3.
- **OD-05** — targeted diagnostic sanitizer, exit-status propagation, and regression remediation retained.
- **OD-07** — thread #34 closed as a reviewer-confirmed false positive.
- **OD-08** — thread #35 closed as the accepted OD-04 limitation.
- **OD-10 (2026-12-07)** — replaces OD-09. Governance is simplified to the merge criteria above; formal CodeRabbit/Sourcery/Devin approval and separate Owner merge approval are not required. Required checks remain `script-docs`, `release-source`, and `compatibility-tests`.

Earlier OD-01–OD-03 and OD-06/OD-09 restrictions are superseded where they required bot approval or a separate Owner merge gate.
