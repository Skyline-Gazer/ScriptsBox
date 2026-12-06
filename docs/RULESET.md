# Branch protection and review enforcement

本文件记录实际生效的 GitHub 设置、可自动执行的约束，以及无法由仓库内 workflow 独立保证的约束。读取日期：2026-12-05。设置由 Owner 在 GitHub 中维护；PR 不能修改仓库 ruleset。

## Default branch

Settings → General → Default branch: dev。GitHub 默认 PR base 因此可能是 dev；发布 PR 必须显式选择 base=main, compare=dev。main 规则匹配 main 字面名称，而非默认分支。

## Actual protect-main ruleset

- Name: protect-main；Enforcement: Active；Target: `refs/heads/main`；Bypass list: empty；`current_user_can_bypass: never`。
- Require a pull request before merging: 1 required approval; dismiss stale approvals on push; require approval of the most recent reviewable push; require conversation resolution; code owner review off; required reviewers empty; allowed merge methods: merge, squash, rebase.
- Require status checks to pass: strict (branch up to date); checks and expected apps:
  - `script-docs` (GitHub Actions, app 15368)
  - `release-source` (GitHub Actions, app 15368)
  - `compatibility-tests` (GitHub Actions, app 15368)
  - `CodeRabbit` (app 347564)
  - `Sourcery review` (app 48477)
  - `Devin Review` (app 811515)
- Restrict deletions; block force pushes. Restrict updates/creations off; require linear history off.

## Actual protect-dev ruleset

- Name: protect-dev；Active；Target: `refs/heads/dev`；Bypass list empty；rules: restrict deletions, block force pushes. No PR requirement and no required checks; direct pushes permitted.

## Repository settings

- Public repository, org plan: free.
- Collaborators: one admin (`markd3ng`), which is also the identity used by the coding agent.
- Merge commits allowed; squash and rebase disabled at repository level; auto-merge off; automatic head branch deletion off.
- Default workflow token permissions: read. A workflow can still request wider permissions in its own `permissions:` block when repository policy allows it.

## Workflow trust boundary

- `pull_request` workflows run the workflow definition from the pull request; a release PR can change `release-source`, `script-docs`, `compatibility-tests` or any other job while keeping the required check names. Required check success therefore does not prove that the branch, matrix or test requirements were enforced.
- `pull_request_target` runs the workflow from the repository default branch. The default branch is `dev`, which is the head of every release PR, so it is not an independent copy for this release model.
- GitHub Actions "Required workflows" and organization rulesets are not available on the current org plan. "Restrict file paths" is a push-ruleset rule for private or internal repositories and does not apply to this public repository.
- A skipped job reports `success`; `neutral` and `skipped` statuses also satisfy required checks. A successful CodeRabbit or Sourcery check can mean analysis completed with findings.
- Required checks are bound to the expected app, but any workflow job in this repository can report a check under the GitHub Actions app if it declares sufficient `permissions`. Required check names alone cannot distinguish the intended job from a replacement job.
- The release workflows subscribe to `edited`. For a release PR targeting `main`, every edit runs the full jobs; no required check is skipped. For a PR targeting `dev`, an edit runs `script-docs` only: `release-source` is skipped and the Compatibility workflow does not run. Concurrency groups include the event action, the base-change state and the SHA, so a metadata edit cannot cancel a source-validation run and cannot publish a skipped required check. Metadata edits therefore cost a full run for main-targeting release PRs; that is accepted to avoid false-success check suites.
- A workflow run triggered by `workflow_dispatch` does not satisfy a required check on a pull request.

## Owner authorization

- The Owner and the coding agent share one GitHub identity. GitHub cannot distinguish a human action from an agent action under that identity, and a PR author cannot approve their own PR.
- CodeRabbit automatic approval can satisfy the single required approval. That is a review-bot approval, not Owner authorization. Owner authorization is currently an operational control: the Owner decides when to merge. It is not enforceable by the current ruleset, identity model or workflow.
- Restricting merge permission to the Owner does not separate the agent, because the agent uses the Owner credential. Disabling CodeRabbit auto-approval would make the one-required-approval rule unsatisfiable under the current single-identity model.
- Thread resolution is required, but GitHub does not restrict who resolves a thread. Reviewer confirmation that a finding is fixed remains manual.

## What is automatically enforced

- Repo: PR before merge into main, one approval, no force push, no deletion, conversation resolution, strict required checks from the expected apps.
- PR workflows: documentation/syntax validation, the four Alpine QEMU E2E rows, provider infrastructure tests, matrix generation and fail-closed aggregation.
- Bot checks: CodeRabbit, Sourcery and Devin Review are required on the latest SHA. The ruleset accepts `success`, `neutral` and `skipped` conclusions, so a passing conclusion does not prove that every finding is resolved or approved.

## What is not independently enforced

- That the reviewed workflow definitions themselves are the ones that ran.
- That a bot approval represents Owner authorization.
- That every review finding is semantically correct or confirmed by the reviewer.
- That a successful bot status means no unresolved findings.
- That the deployed matrix was not weakened by editing the workflow in the same PR.
- That a retargeted PR was validated before the `edited` subscription runs. The workflows now run `release-source`, `script-docs`, the generator and the compatibility matrix for the new base; merge only after those checks pass on the retargeted head. Pending or stale checks are never accepted as approval.

## Release procedure

- Open the release PR directly from `dev` against `main`. Do not retarget a PR from `dev` to `main`.
- A retargeted PR runs the full validation again through `edited`. Verify the new run corresponds to the current base and SHA; do not rely on checks from before the retarget.
- `edited` runs all jobs rather than skipping jobs when the base did not change: a skipped required check reports success and can hide a real failure. The concurrency key separates metadata edits from source runs.

## Owner Decisions (authorized 2026-12-05)

The Owner authorized the following decisions for PR #2:

- **OD-01 — workflow integrity limitation accepted.** A PR-editable workflow cannot independently enforce its own integrity. Workflow and CI governance changes require explicit Owner review.
- **OD-02 — CodeRabbit approval retained; Owner merge authorization retained.** A bot approval is not human Owner authorization. No additional account, machine identity or paid service is introduced.
- **OD-03 — existing repository rulesets preserved.** No self-controlled workflow is introduced or represented as an independent review gate.
- **OD-04 — external HTTPS endpoint accepted with fail-closed behavior.** The `example.com` dependency remains; a controlled HTTPS fixture is tracked separately in [#3](https://github.com/Skyline-Gazer/ScriptsBox/issues/3).
- **OD-05 — targeted Thread #23 remediation authorized.** The diagnostic sanitizer, exit-status propagation and regression tests are in scope.
- **OD-06 — merge remains locked pending final Owner authorization.** Superseded by OD-09.
- **OD-07 — Thread #34 closed as a reviewer-confirmed false positive.**
- **OD-08 — Thread #35 closed as the accepted OD-04 external-HTTPS limitation.** Issue [#3](https://github.com/Skyline-Gazer/ScriptsBox/issues/3) remains the controlled-fixture follow-up.
- **OD-09 — merge authorized after final qualification.** PR #2 may merge to `main` once the current HEAD has all required CI success, a formal CodeRabbit approval, zero unresolved review threads and a satisfied ruleset. Merge remains blocked otherwise.

The original request record is retained below. These decisions disposition the earlier requests: S-01 is accepted under OD-01, S-02 under OD-02, S-03 under OD-03, and S-04 under OD-04. They do not turn an accepted limitation into a fix.

## Owner Decision requested

These items require repository settings, plan features, credentials, or an external service; the coding agent is not authorized to change them.

1. **Independent release-source and compatibility enforcement (S-01).** Options: (a) move the required checks to an organization-level required workflow or a ruleset feature available on a higher plan; (b) add a second GitHub identity or machine account for the agent, then require code-owner review of `.github/workflows/**` from the Owner account; (c) accept reviewed workflow changes as an operational control and require the Owner to inspect workflow diffs at merge. Recommendation: (b), because it also makes review approval meaningful; it changes the identity model, so it needs Owner approval.
2. **Owner approval (S-02).** Options: (a) add a second human or machine identity that is allowed to approve; (b) keep CodeRabbit auto-approval and document that the required approval is a bot review, with merge authorization provided by the Owner actually performing the merge; (c) remove the required approval count and rely entirely on bot checks. Recommendation: (a) if Owner authorization must be machine-enforced; otherwise (b) matches the current single-identity model but remains an operational control.
3. **Review closure gate (S-03).** No in-repository workflow can independently enforce review closure for a dev→main PR because the PR controls the workflow definition and the default branch is the release head. A gate would need an owner-controlled workflow outside the PR (plan feature) or a separate identity. Manual verification remains mandatory until then.
4. **Controlled HTTPS fixture (S-04).** A controlled endpoint inside CI is blocked by Xray's private-destination protection and by the absence of public ingress on GitHub-hosted runners. Options: approve a controlled external HTTPS endpoint (new external dependency and cost) or accept the documented `example.com` dependency with external-failure classification and fail-closed behavior. Recommendation: accept the documented dependency until an approved fixture exists.
5. **CI-only validation.** Documented in AGENTS.md, CONTRIBUTING.md and docs/CONVENTIONS.md. It is an operating rule; GitHub does not technically prevent local execution.

## Reviewer confirmation

Any finding classified as an accepted limitation must be confirmed by the original reviewer before its thread is resolved. A limitation is not a fix and must not be reported as passing.

References:
- https://docs.github.com/en/repositories/configuring-branches-and-merges-in-your-repository/managing-rulesets/available-rules-for-rulesets
- https://docs.github.com/en/actions/reference/workflows-and-actions/events-that-trigger-workflows
- https://docs.github.com/en/actions/reference/security/securely-using-pull_request_target
- https://docs.github.com/en/pull-requests/how-tos/merge-and-close-pull-requests/troubleshooting-required-status-checks
- https://docs.coderabbit.ai/pr-reviews/approval-policies
- https://docs.coderabbit.ai/pr-reviews/status-check