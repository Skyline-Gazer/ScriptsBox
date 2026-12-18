# agent-wt-runner

统一的 AI Coding Agent `git worktree` 生命周期管理 + 共享缓存注入脚本，搭配单份全局 `AGENTS.md` 软链给 `agy` / `codex` / `claude` / `opencode` / `omp` 共用。

## 解决的问题

1. **避免目录污染**：强制将 worktree 收口到 `<repo_parent>/.wt/<repo_name>/<task_id>`，分支统一命名为 `wt/<task_id>`。
2. **共享依赖缓存**：自动注入 `PNPM_CONFIG_ENABLE_GLOBAL_VIRTUAL_STORE=true`，并在创建 worktree 前检测 `WT_ROOT`、`pnpm store`、`BUN_INSTALL_CACHE_DIR` 是否同分区，防止 hardlink 退化为全量拷贝。
3. **安全防呆清理**：退出时仅清理工作区干净且已合入目标分支的 worktree；未提交或未合入的任务会保留现场。
4. **多 Agent 统一规则**：仅维护 `~/.gemini/AGENTS.md` 一份基础设施约定，项目根目录的 `AGENTS.md` 照常叠加生效。

## 安装

```bash
chmod +x install.sh run-wt-task.sh
./install.sh
```

## 用法

```bash
~/bin/run-wt-task.sh run /path/to/repo task-01 "修复 xxx 并跑测试"
CC_CMD=omp ~/bin/run-wt-task.sh run /path/to/repo task-02 "重构 xxx"
CC_CMD=codex ~/bin/run-wt-task.sh run /path/to/repo task-03 "定位并修复 xxx"
~/bin/run-wt-task.sh list /path/to/repo
~/bin/run-wt-task.sh close /path/to/repo
~/bin/run-wt-task.sh clean /path/to/repo task-01 --force
```

## 收尾（Close-out）

默认不自动 merge 到主分支。一轮任务完成后在任意 Agent 会话里说 `close out`，Agent 会按规则盘点 `wt/*`、检查测试与工作区状态、合入通过的任务并执行 `close` 清理。
