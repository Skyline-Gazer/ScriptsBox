# Contributing

- dev 是开发分支。所有改动先提交到 dev；隔离工作可从 dev 创建短期分支，再合入 dev。
- main 仅接受同仓库 dev → main PR。发布 PR 直接从 dev 向 main 创建，不要 retarget。若发生 retarget，工作流会因 `edited` 重新运行完整验证；必须确认必需检查对应新的 base 和当前 SHA，不能沿用 retarget 前的检查结果。禁止直接推送 main、绕过审核、自动合并或强推。使用 merge commit 保留长期分支的共同历史，不删除 dev。
- 每个脚本需配套同目录的 `<stem>.md`；更新索引和实际验证证据。遵循 [文档规范](docs/CONVENTIONS.md) 和 [AGENTS.md](AGENTS.md) 的术语、写作约束。
- 本地只允许阅读、编辑、diff、git/gh 和静态推理。不得在本机安装、配置或运行测试依赖、Container、VM 或产品脚本。所有验证在 GitHub Actions 中执行，见下方 CI-only 规则。
- Owner Decisions OD-01–OD-06 记录在 `docs/RULESET.md`；合并保持锁定，等待最终 Owner 授权。发布 PR 必须通过 script-docs、release-source、compatibility-tests 和所有已启用的 review bot 检查（至少 CodeRabbit、Sourcery；已启用 Devin Review 时也包括它）。逐条修复 PR 评论并提交回归证据，原 reviewer 复审最新提交并确认解决，误报须有证据和 reviewer 确认。CodeRabbit 必须实际批准；其他 bot 不要求其不支持的 GitHub Approval，但必须完成审核并确认其问题已解决。所有 threads 必须解决；跳过、限流、未运行或未确认均阻塞合并。
- Owner 明确授权后才能合并。工作流由 PR 自身定义、可被 PR 修改，required check 成功不能独立证明要求未被绕过；当前可自动执行与只能依赖操作纪律的约束见 [Ruleset 配置](docs/RULESET.md)。

## CI-only validation

测试、兼容性、回归和功能验证只在 GitHub Actions 的 GitHub-hosted runner、Container 或 QEMU VM 中运行。不得使用 `act`、本地 venv、本地 Docker/QEMU、个人设备或生产环境代替。允许的本地操作仅限读取、编辑、git/gh 和静态推理。

有效的验证证据必须来自 GitHub Actions，并包含 run/job URL、workflow run attempt、PR head SHA、base SHA、实际 checkout SHA、OS 实际版本、CPU 架构、provider、entrypoint 和结果。Pull request workflow 可能测试 synthetic merge commit；必须区分 head、base 与 tested merge SHA。

失败、取消、超时、跳过或排队中的 Job 不得视为 PASS；不得通过修改断言、删除 matrix 项、`continue-on-error` 或固定退出码制造通过。