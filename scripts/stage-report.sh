#!/usr/bin/env bash
# 按 Git 边界 §0.2 输出暂存汇报。只用只读命令，不改暂存区。
# 用法：bash scripts/stage-report.sh
set -uo pipefail

root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$root" || exit 1

if ! git rev-parse --git-dir >/dev/null 2>&1; then
  echo "不是 Git 仓库：$root" >&2
  exit 1
fi

echo "== git status --short =="
git status --short

echo
echo "== git diff --cached --stat =="
git diff --cached --stat

staged="$(git diff --cached --name-only)"
if [ -z "$staged" ]; then
  echo
  echo "WARN 暂存区为空：先 git add <本次改动文件>，不要用 -A / ." >&2
else
  if printf '%s\n' "$staged" | grep -Eq '(^|/)tmp/|(^|/)\.env$|\.pem$|(^|/)id_rsa$'; then
    echo
    echo "WARN 暂存区含临时或敏感文件，请用：git restore --staged -- <file>" >&2
  fi
fi

echo
echo "已暂存，未提交，等待你的提交指令。"
