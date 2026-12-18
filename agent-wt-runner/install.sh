#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
BIN_DIR="$HOME/bin"
RUNNER_DST="$BIN_DIR/run-wt-task.sh"
GLOBAL_AGENTS="$HOME/.gemini/AGENTS.md"

mkdir -p "$BIN_DIR" "$HOME/.gemini" "$HOME/.codex" "$HOME/.claude" "$HOME/.config/opencode" "$HOME/.omp/agent"
cp "$SCRIPT_DIR/run-wt-task.sh" "$RUNNER_DST"
chmod +x "$RUNNER_DST"

if [[ -f "$GLOBAL_AGENTS" && ! -L "$GLOBAL_AGENTS" ]]; then
  cp -a "$GLOBAL_AGENTS" "${GLOBAL_AGENTS}.bak"
fi
sed "s|__RUNNER_PATH__|$RUNNER_DST|g" "$SCRIPT_DIR/AGENTS.md" > "$GLOBAL_AGENTS"

for target in "$HOME/.codex/AGENTS.md" "$HOME/.config/opencode/AGENTS.md" "$HOME/.omp/agent/AGENTS.md"; do
  [[ -e "$target" && ! -L "$target" ]] && cp -a "$target" "${target}.bak"
  ln -sf "$GLOBAL_AGENTS" "$target"
done

IMPORT_LINE="@$GLOBAL_AGENTS"
touch "$HOME/.claude/CLAUDE.md"
grep -qF "$IMPORT_LINE" "$HOME/.claude/CLAUDE.md" || echo "$IMPORT_LINE" >> "$HOME/.claude/CLAUDE.md"

echo "安装完成: $RUNNER_DST | $GLOBAL_AGENTS"
