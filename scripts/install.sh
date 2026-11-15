#!/usr/bin/env bash
# 把本技能装到目标 skills 目录。
# 用法：bash scripts/install.sh [--force] <skills-dir>
#   目标已存在且有差异时默认拒绝并列出差异项；--force 才覆盖。
#   目标下创建 <技能名>/，不复制 .git/ 与 tmp/；内容一致时重复执行无副作用。
set -uo pipefail

root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
name="$(sed -n 's/^name:[[:space:]]*//p' "$root/SKILL.md" | head -n 1)"
items="SKILL.md README.md .gitignore references assets scripts examples"
force=0

usage() {
  echo "用法：bash scripts/install.sh [--force] <skills-dir>" >&2
  echo "例：bash scripts/install.sh \"\$HOME/skills\"   -> \$HOME/skills/<技能名>/" >&2
}

if [ "${1:-}" = "--force" ]; then
  force=1
  shift
fi

if [ $# -lt 1 ] || [ -z "${1:-}" ]; then
  usage
  exit 2
fi

if [ -z "$name" ]; then
  echo "SKILL.md 里没有 name 字段，中止" >&2
  exit 1
fi

dest_root="$1"
dest="$dest_root/$name"

changed=""
if [ -d "$dest" ]; then
  for item in $items; do
    [ -e "$root/$item" ] || continue
    if [ ! -e "$dest/$item" ]; then
      changed="$changed$item（新增）
"
    elif ! diff -rq "$root/$item" "$dest/$item" >/dev/null 2>&1; then
      changed="$changed$item（有差异）
"
    fi
  done
fi

if [ -n "$changed" ] && [ "$force" -eq 0 ]; then
  echo "目标已存在且有差异，未写入：$dest" >&2
  printf '%s' "$changed" | sed 's/^/  - /' >&2
  echo "确认覆盖请加 --force：bash scripts/install.sh --force <skills-dir>" >&2
  exit 3
fi

mkdir -p "$dest" || { echo "无法创建：$dest" >&2; exit 1; }
for item in $items; do
  [ -e "$root/$item" ] || continue
  cp -R "$root/$item" "$dest/"
done

missing=0
for item in SKILL.md references/git-boundary.md assets/templates/report.md \
            scripts/check-structure.sh scripts/stage-report.sh scripts/selftest.sh; do
  if [ ! -e "$dest/$item" ]; then
    echo "安装后缺少：$item" >&2
    missing=1
  fi
done
if [ "$missing" -ne 0 ]; then
  exit 1
fi

echo "已安装：$dest"
echo "文件数：$(find "$dest" -type f | wc -l | tr -d ' ')"
if [ -n "$changed" ]; then
  echo "本次覆盖："
  printf '%s' "$changed" | sed 's/^/  - /'
fi

if bash "$dest/scripts/check-structure.sh" >/dev/null 2>&1; then
  echo "结构自检：通过"
else
  echo "WARN 结构自检未通过，运行 bash $dest/scripts/check-structure.sh 查看" >&2
fi
