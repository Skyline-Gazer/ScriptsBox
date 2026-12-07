# Agent instructions

ScriptsBox is a personal collection of independent scripts and their documentation. Do not introduce a shared runtime framework, MCP service, or orchestration layer.

## Development

Routine delivery workflow: implement scripts and their companion documentation on `dev` (or a short-lived branch based on `dev`), integrate changes into `dev`, open a pull request to `main`, run the required GitHub Actions checks and advisory automated reviews, address material findings, and merge when the criteria below are met. Advisory review availability or formal bot approval is not a merge prerequisite.

- Develop on `dev` or short-lived branches created from `dev`.
- All changes to `main` go through a pull request. Never push directly to `main`.
- Prefer simple, maintainable implementations and standard terminology. Avoid unnecessary abstractions, frameworks, and dependencies.
- Keep scripts independently usable where practical.

## Script documentation

Each script must have a matching Markdown document in the same directory covering:

- Purpose.
- Supported environments.
- Dependencies.
- Parameters.
- Interactive and non-interactive usage where applicable.
- Expected effects and safety considerations.
- Verified operating system versions and architectures.
- Actual test evidence and known limitations.

Keep the existing YAML front matter and machine-readable compatibility metadata contract. Do not claim compatibility without evidence; mark unknowns as `unverified`.

## Testing

- Use TDD where appropriate for new functionality and regression fixes.
- GitHub Actions is the authoritative environment for compatibility acceptance.
- Every declared environment compatibility claim must have applicable cloud CI evidence.
- Distinguish container, VM, and bare-metal claims. Container testing is not proof of VM or bare-metal compatibility.
- Preserve the Docker, QEMU, and hosted-runner testing capabilities.
- Never substitute a locally configured environment for required cloud E2E acceptance.
- Required compatibility CI selects all declared rows for affected independent script directories; allowlisted repository prose needs no runtime E2E. CI/shared/unknown changes, manual and scheduled runs require full compatibility and infrastructure tests. Never treat unselected rows as newly verified or suppress a required failing row.

## Automated code review

CodeRabbit, Sourcery, and Devin are advisory review tools. For every actionable finding:

- Evaluate whether the finding is technically valid.
- Fix confirmed correctness, security, and compatibility defects.
- Adopt maintainability suggestions when their benefits justify the change.
- Explain false positives or intentionally rejected suggestions concisely.
- Resolve completed review threads when appropriate.
- Authorized maintainers may dismiss an obsolete automated review after verifying that its substantive findings have been addressed. Include a concise dismissal reason; never dismiss a review to conceal unresolved material defects.

Formal approval from every review bot is not required. Review-bot rate limits, service outages, `SKIPPED` status, lack of formal bot approval, historical resolved findings, and non-actionable nitpicks must not block merging. Known material correctness, security, or compatibility defects must not be ignored.

`allow_author_approval: false` remains if automatic approval configuration remains present, but automatic approval is not a merge dependency.

## Merge criteria

A pull request may merge when:

1. Required GitHub Actions checks pass on the current candidate.
2. Script documentation and compatibility claims are accurate.
3. No known material correctness, security, or compatibility defects remain.
4. Changes remain within the intended scope.

No separate Owner approval, independent agent QA, formal review-bot approval, Review Closure Gate, SPEC Freeze, or PLAN Freeze is required for routine script changes.
