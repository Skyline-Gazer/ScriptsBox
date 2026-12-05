# Agent instructions

本仓库存放独立脚本及其使用文档。不引入统一运行框架、MCP 或服务。

## Documentation

- 从 [docs/INDEX.md](docs/INDEX.md) 查找脚本，读取同目录的 `<stem>.md` 和源码。
- 新增、修改脚本时，按 [docs/CONVENTIONS.md](docs/CONVENTIONS.md) 和 [templates/SCRIPT.md](templates/SCRIPT.md) 更新配套文档及索引。每个脚本必须有独立文档，含 YAML front matter。
- 参数、终端要求、交互、静默模式、依赖及版本、权限、副作用、测试记录必须与源码和证据一致。未知值标记为 unverified，不得虚构结果。
- 使用隔离环境测试；未经授权，不得在真实环境安装、更新、删除、重启服务或访问凭据。

## Validation environment (CI-only)

- 所有测试、兼容性验证、功能验证和回归测试只能在 GitHub Actions 的 GitHub-hosted runner、其 Container 或 QEMU VM 中执行。不得在本机、开发服务器、远程开发环境或个人设备上安装测试依赖、配置 Container/VM、执行产品脚本或运行测试。
- 本地只允许阅读源码和文档、编辑文件、查看 diff/status/log、使用 git 与 `gh`、阅读 CI 日志和 artifact，以及不执行代码的静态推理。
- 静态推理不能替代测试证据。所有结果必须来自 GitHub Actions 的 run/job log 和 artifact，并记录 run URL、job URL、PR head SHA、实际 checkout SHA 和 base SHA。
- 跳过、取消、超时、未运行或排队中的测试不得标记为 PASS。不得用本地成功结果覆盖 CI 失败。
- 详细限制见 [CONTRIBUTING.md](CONTRIBUTING.md) 和 [docs/CONVENTIONS.md](docs/CONVENTIONS.md)。

## Terminology and writing

以下要求适用于代码注释、文档、文件名、Issue、PR、commit message、review 回复和 Agent 报告：
- 使用软件开发行业通用术语及官方产品名称，如 script documentation、YAML front matter、CLI arguments、dependencies、non-interactive mode、code review、CI、pull request。
- 禁止自造术语、非行业通用黑话、未经定义的缩写、营销措辞和无实际含义的修饰语。不得为常规概念另造名称或品牌。
- 表达准确、清晰、简洁（precise, clear, concise）。直接说明对象、行为、条件、结果与限制；避免堆叠形容词、重复结论及空泛总结。
- 专有术语必须必要、准确并与官方文档或代码一致；确需引入项目特有概念时，先定义含义并说明必要性。不要将本仓库约定称为行业标准。
- 区分事实、推断、计划和已验证结果。提供可复现的命令、路径、版本或证据；无证据不得声称通过或完成验证。

## Git and review

- dev 是默认开发分支。所有变更先提交到 dev；需要隔离时从 dev 创建短期分支并先合入 dev。
- main 只接受同仓库 dev → main 的 PR；禁止直接 push main、强推、绕过检查或自动合并。不要从 main 创建开发分支。
- 发布 PR 必须通过 CI 及所有已启用的 code review bot（至少 CodeRabbit、Sourcery；已启用 Devin Review 时也包括它）审核。逐条读取所有 PR review comments（含行内评论和总结），确认问题、修复有效问题、添加适用的回归测试，在 dev 提交修复并回复对应证据，再请求原 reviewer 复审最新提交。不得仅凭 status success 推断问题已解决。
- 所有有效问题必须修复并经原 reviewer 复审确认；误报必须提供可复现证据并经 reviewer 确认。不能自行标记未经确认的问题为已解决、关闭评论、降低门槛或要求 bot 无条件批准。所有 reviewer 完成最新提交审核，必要检查成功、实际要求的 approval 已取得、无未解决 review thread，且 Owner 明确授权后才可合并。限流、跳过、未运行或未确认均阻塞合并。
- 合并 dev → main 使用 merge commit，保留分支历史；不删除 dev。
- 工作流和必需检查由 PR 自身的提交定义，PR 可以修改它们；required check 成功不等于要求不可绕过。不要声称由 PR 控制的 workflow 能独立证明发布来源或测试要求。具体信任边界、无法自动强制执行的约束及当前 Owner Decision 见 [docs/RULESET.md](docs/RULESET.md)。

## Compatibility testing

- Every production script declares required E2E environments in its Markdown YAML front matter and supplies a real test. CI runs every matrix combination on disposable GitHub-hosted runners, containers or VMs; unsupported/bare-metal targets fail until an approved safe backend exists.
- A syntax check, mock, or --help is not E2E. Test actual behavior, verify outputs and system state, test failure/recovery when applicable, and state exclusions precisely. Never claim support until the exact commit and environment pass.
- Never bypass failures, skip required tests, shrink the matrix to hide a failure, fabricate results or use secrets/personal infrastructure. Test code and metadata changes require review. For release PRs into `main`, all matrix jobs and `infrastructure-tests` must pass `compatibility-tests` before merge. Short-lived PRs targeting `dev` do not run the compatibility matrix and are not release gates.
- Test evidence must distinguish PR head SHA, base SHA and the tested merge commit. Record the actual OS version, architecture, provider, entrypoint and dependency versions.