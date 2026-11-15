#!/usr/bin/env bash
# 按 Git 边界 §0.2 输出暂存汇报。只用只读命令，不改暂存区。
# 用法：bash scripts/stage-report.sh [repo-path]
#   默认报告当前工作目录所在的仓库；装在 skills 目录下也能对目标项目使用。
set -uo pipefail

target="${1:-$PWD}"

if ! git -C "$target" rev-parse --git-dir >/dev/null 2>&1; then
  echo "不是 Git 仓库：$target" >&2
  echo "用法：bash $0 [repo-path]" >&2
  exit 1
fi

top="$(git -C "$target" rev-parse --show-toplevel 2>/dev/null || printf '%s' "$target")"

echo "== 仓库 =="
echo "$top"

echo
echo "== git status --short =="
git -C "$top" status --short

echo
echo "== git diff --cached --stat =="
git -C "$top" diff --cached --stat

staged="$(git -C "$top" diff --cached --name-only)"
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
