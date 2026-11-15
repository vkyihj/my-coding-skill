#!/usr/bin/env bash
# 把本技能装到目标 skills 目录。用法：bash scripts/install.sh <skills-dir>
# 目标目录下创建 <技能名>/，不复制 .git/ 与 tmp/；重复执行会覆盖同名文件。
set -euo pipefail

root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
name="$(sed -n 's/^name:[[:space:]]*//p' "$root/SKILL.md" | head -n 1)"

if [ -z "${1:-}" ]; then
  echo "用法：bash scripts/install.sh <skills-dir>" >&2
  echo "例：bash scripts/install.sh \"\$HOME/skills\"   -> \$HOME/skills/<技能名>/" >&2
  exit 2
fi

if [ -z "$name" ]; then
  echo "SKILL.md 里没有 name 字段，中止" >&2
  exit 1
fi

dest_root="$1"
dest="$dest_root/$name"

mkdir -p "$dest"
for item in SKILL.md README.md .gitignore references assets scripts examples; do
  [ -e "$root/$item" ] || continue
  cp -R "$root/$item" "$dest/"
done

missing=0
for item in SKILL.md references/git-boundary.md assets/templates/report.md \
            scripts/check-structure.sh scripts/stage-report.sh; do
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

if bash "$dest/scripts/check-structure.sh" >/dev/null 2>&1; then
  echo "结构自检：通过"
else
  echo "WARN 结构自检未通过，运行 bash $dest/scripts/check-structure.sh 查看" >&2
fi
