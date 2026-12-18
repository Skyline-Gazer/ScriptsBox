#!/usr/bin/env bash
set -euo pipefail

action="${1:-}"
repo_path="${2:-}"

die() { echo "[wt-runner] ERROR: $*" >&2; exit 1; }
log() { echo "[wt-runner] $*" >&2; }

check_same_fs() {
  local src="$1" dst="$2" label="$3"
  [[ -e "$dst" ]] || return 0
  local t_src t_dst
  t_src="$(findmnt -no TARGET -T "$src" 2>/dev/null || true)"
  t_dst="$(findmnt -no TARGET -T "$dst" 2>/dev/null || true)"
  if [[ -n "$t_src" && -n "$t_dst" && "$t_src" != "$t_dst" ]]; then
    log "WARN: $label 跨分区 ($t_src != $t_dst)，hardlink 可能退化为全量拷贝"
  fi
}

cleanup_wt_if_safe() {
  local repo="$1" wt_dir="$2" branch="$3" base="$4" force="${5:-0}"
  [[ -d "$wt_dir" ]] || { git -C "$repo" worktree prune; return 0; }
  if [[ "$force" != "1" ]]; then
    if [[ -n "$(git -C "$wt_dir" status --porcelain)" ]]; then
      log "保留 wt（有未提交改动）: $wt_dir"
      return 0
    fi
    if ! git -C "$repo" merge-base --is-ancestor "$branch" "$base" 2>/dev/null; then
      log "保留 wt（分支 $branch 有未合入 $base 的提交）: $wt_dir"
      return 0
    fi
  fi
  local rm_args=()
  [[ "$force" == "1" ]] && rm_args=(--force)
  git -C "$repo" worktree remove "${rm_args[@]}" "$wt_dir"
  git -C "$repo" worktree prune
  if git -C "$repo" show-ref --verify --quiet "refs/heads/$branch"; then
    if [[ "$force" == "1" ]]; then git -C "$repo" branch -D "$branch" >/dev/null
    else git -C "$repo" branch -d "$branch" >/dev/null; fi
  fi
  log "已清理 wt 与分支: $wt_dir ($branch)"
}

case "$action" in
  run)
    task_id="${3:-}"; prompt="${4:-}"; base_branch="${5:-HEAD}"
    [[ -n "$repo_path" && -n "$task_id" && -n "$prompt" ]] || die "用法: $0 run <repo_path> <task_id> <prompt> [base_branch]"
    repo_abs="$(realpath "$repo_path")"; repo_name="$(basename "$repo_abs")"
    wt_root="${WT_ROOT:-$(dirname "$repo_abs")/.wt/$repo_name}"
    wt_dir="$wt_root/$task_id"; branch="wt/$task_id"; cc_cmd="${CC_CMD:-claude}"
    mkdir -p "$wt_root"
    [[ ! -e "$wt_dir" ]] || die "wt 目录已存在: $wt_dir"
    check_same_fs "$repo_abs" "$wt_root" "WT_ROOT"
    if command -v pnpm >/dev/null 2>&1; then
      pnpm_store="$(pnpm store path 2>/dev/null || true)"
      [[ -n "$pnpm_store" ]] && check_same_fs "$wt_root" "$pnpm_store" "pnpm store"
    fi
    [[ -n "${BUN_INSTALL_CACHE_DIR:-}" ]] && check_same_fs "$wt_root" "$BUN_INSTALL_CACHE_DIR" "BUN_INSTALL_CACHE_DIR"
    git -C "$repo_abs" worktree add -b "$branch" "$wt_dir" "$base_branch"
    on_exit() {
      local rc=$?
      if [[ "${KEEP_WT:-0}" != "1" ]]; then cleanup_wt_if_safe "$repo_abs" "$wt_dir" "$branch" "$base_branch" 0
      else log "KEEP_WT=1，保留 wt: $wt_dir"; fi
      exit "$rc"
    }
    trap on_exit EXIT INT TERM
    export PNPM_CONFIG_ENABLE_GLOBAL_VIRTUAL_STORE=true
    log "启动 worker: $cc_cmd -> $wt_dir ($branch)"
    case "$cc_cmd" in
      codex) (cd "$wt_dir" && codex exec --sandbox workspace-write --ask-for-approval never "$prompt") ;;
      omp)   (cd "$wt_dir" && omp -p --max-time "${OMP_MAX_TIME:-15m}" "$prompt") ;;
      *)     (cd "$wt_dir" && "$cc_cmd" -p "$prompt") ;;
    esac
    ;;
  clean)
    task_id="${3:-}"; force_flag=0; [[ "${4:-}" == "--force" ]] && force_flag=1
    [[ -n "$repo_path" && -n "$task_id" ]] || die "用法: $0 clean <repo_path> <task_id> [--force]"
    repo_abs="$(realpath "$repo_path")"; repo_name="$(basename "$repo_abs")"
    wt_root="${WT_ROOT:-$(dirname "$repo_abs")/.wt/$repo_name}"
    base_branch="$(git -C "$repo_abs" rev-parse --abbrev-ref HEAD)"
    cleanup_wt_if_safe "$repo_abs" "$wt_root/$task_id" "wt/$task_id" "$base_branch" "$force_flag"
    ;;
  close)
    repo_abs="$(realpath "${repo_path:-.}")"
    base_branch="${3:-$(git -C "$repo_abs" rev-parse --abbrev-ref HEAD)}"
    git -C "$repo_abs" worktree list --porcelain | awk '
      /^worktree /{wt=$2} /^branch /{sub("refs/heads/","",$2); br=$2}
      /^$/{if (wt && br ~ /^wt\//) print wt "\t" br; wt=""; br=""}
      END{if (wt && br ~ /^wt\//) print wt "\t" br}
    ' | while IFS=$'\t' read -r wt_dir br; do
      cleanup_wt_if_safe "$repo_abs" "$wt_dir" "$br" "$base_branch" 0
    done
    git -C "$repo_abs" worktree prune
    log "close-out 扫描完成 ($repo_abs -> $base_branch)"
    ;;
  list) git -C "$(realpath "${repo_path:-.}")" worktree list --porcelain ;;
  *) die "未知子命令。可用: run | clean | close | list" ;;
esac
