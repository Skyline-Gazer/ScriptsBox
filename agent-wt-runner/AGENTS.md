## 全局 worktree 与共享缓存约定（仅基础设施）
- 当需要隔离工作区跑并发任务、多文件修改或完整构建/测试时，不要自行调用 `git worktree add`，统一通过 shell 调用：
  __RUNNER_PATH__ run <repo_abs_path> <task_id> "<明确的任务说明和验收命令>"
  （默认 worker 为 `claude`；如需切换 worker 可传 `CC_CMD=omp` 或 `CC_CMD=codex`。）
- 不要使用 `wt-run` / `wt-close` 等 alias（非交互 shell 可能不展开），统一使用 `__RUNNER_PATH__` 绝对路径。
- 默认**不要自动 merge 到主分支**；任务完成后保留分支并汇报结果，由项目规则或用户指令决定是否合入。
- 所有仓库、worktree 与依赖缓存尽量保持在同一分区（如配置共享的 `pnpm store` 与 `BUN_INSTALL_CACHE_DIR`）。

## Close-out 收尾（仅在用户明确说 close out / 收尾时执行）
1. 执行 `__RUNNER_PATH__ list <repo_abs_path>` 盘点当前所有 `wt/*`。
2. 逐个检查：工作区干净且测试/构建通过的，合入目标分支；有未提交改动或测试失败的，跳过并说明原因。
3. 合入完成后执行 `__RUNNER_PATH__ close <repo_abs_path>` 清理已合入的 worktree 和临时分支。
4. 仅在用户明确要求丢弃某个任务时，才执行 `__RUNNER_PATH__ clean <repo_abs_path> <task_id> --force`。
