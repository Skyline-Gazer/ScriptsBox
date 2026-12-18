# ScriptsBox

个人常用脚本仓库。每个脚本独立运行，并附同目录的 Markdown 使用文档（YAML front matter + 正文），如 `a.sh` 对应 `a.md`。

- [脚本索引](docs/INDEX.md)
- [Agent instructions](AGENTS.md)
- [脚本文档规范](docs/CONVENTIONS.md)
- [贡献和审核流程](CONTRIBUTING.md)

所有变更先集成到 `dev`，仅通过 `dev` → `main` PR 发布。合并须满足必需的 GitHub Actions 检查通过、文档与兼容性声明准确、无已知实质性缺陷且变更不超出预期范围。CodeRabbit、Sourcery 和 Devin 等自动化评审仅供参考；评审机器人是否可用、是否提供评审或正式批准均不是合并的前提条件，但已确认的实质性正确性、安全性及兼容性缺陷必须修复。具体规则见 [贡献和审核流程](CONTRIBUTING.md)。不引入统一运行框架。
