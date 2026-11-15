#!/usr/bin/env bash
# 校验本 skill 项目结构：frontmatter、命名、引用文件、占位符、编码。
# 只读，不修改任何文件。用法：bash scripts/check-structure.sh
set -uo pipefail

root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$root"

fail=0
pass() { printf '  ok    %s\n' "$*"; }
warn() { printf '  warn  %s\n' "$*"; }
bad()  { printf '  FAIL  %s\n' "$*"; fail=1; }

echo "== 文件 =="
if [ -f SKILL.md ]; then
  pass "SKILL.md 存在"
else
  bad "缺少 SKILL.md"
  exit 1
fi

echo "== frontmatter =="
if [ "$(head -n 1 SKILL.md)" != "---" ]; then
  bad "SKILL.md 第 1 行必须是 ---"
else
  pass "起始分隔符"
  close="$(awk 'NR > 1 && $0 == "---" { print NR; exit }' SKILL.md)"
  if [ -z "$close" ]; then
    bad "frontmatter 未闭合"
  else
    pass "闭合于第 $close 行"
    fm="$(sed -n "2,$((close - 1))p" SKILL.md)"
    name="$(printf '%s\n' "$fm" | sed -n 's/^name:[[:space:]]*//p' | head -n 1)"
    desc="$(printf '%s\n' "$fm" | sed -n 's/^description:[[:space:]]*//p' | head -n 1)"

    if [ -z "$name" ]; then
      bad "缺少 name"
    elif printf '%s' "$name" | grep -Eq '^[a-z0-9-]{1,64}$'; then
      pass "name: $name"
    else
      bad "name 只允许小写字母、数字、连字符，且 ≤64 字符：$name"
    fi

    if [ -z "$desc" ]; then
      bad "缺少 description"
    else
      pass "description 长度：${#desc} 字符"
      if [ "${#desc}" -gt 200 ]; then
        warn "description 超过 200 字符，技能列表只显示前 200"
      fi
    fi

    dir="$(basename "$root")"
    if [ -n "$name" ] && [ "$dir" != "$name" ]; then
      warn "目录名 $dir 与技能名 $name 不同；安装时请复制为 /skills/$name/"
    fi
  fi
fi

echo "== 引用文件 =="
refs="$(grep -rhoE '`(references|assets|scripts|examples)/[A-Za-z0-9._/-]+`' \
  --include='*.md' . 2>/dev/null | tr -d '`' | sort -u)"
if [ -z "$refs" ]; then
  warn "未发现 references/ assets/ scripts/ examples/ 引用"
else
  while IFS= read -r ref; do
    if [ -e "$ref" ]; then
      pass "$ref"
    else
      bad "引用的文件不存在：$ref"
    fi
  done <<EOF
$refs
EOF
fi

echo "== 占位符 =="
if grep -RInE 'TODO|TBD|FIXME|XXX|<待填>|lorem ipsum' \
  SKILL.md references assets 2>/dev/null | grep -q .; then
  grep -RInE 'TODO|TBD|FIXME|XXX|<待填>|lorem ipsum' \
    SKILL.md references assets 2>/dev/null | while IFS= read -r line; do
      bad "残留占位符：$line"
    done
  fail=1
else
  pass "无残留占位符"
fi

echo "== 编码与标题 =="
utf8_ok() {
  if command -v iconv >/dev/null 2>&1; then
    iconv -f UTF-8 -t UTF-8 "$1" >/dev/null 2>&1
  elif command -v python3 >/dev/null 2>&1; then
    python3 -c 'import sys; open(sys.argv[1], encoding="utf-8").read()' "$1" >/dev/null 2>&1
  else
    return 0
  fi
}

if ! command -v iconv >/dev/null 2>&1 && ! command -v python3 >/dev/null 2>&1; then
  warn "iconv 与 python3 均不可用，跳过编码检查"
fi

while IFS= read -r f; do
  if utf8_ok "$f"; then
    pass "$f UTF-8"
  else
    bad "$f 不是合法 UTF-8"
  fi
done <<EOF
$(find . -path ./.git -prune -o -path ./tmp -prune -o -name '*.md' -print | sort)
EOF

while IFS= read -r f; do
  if head -n 1 "$f" | grep -q '^# '; then
    pass "$f 有 H1"
  else
    warn "$f 第 1 行不是 H1（模板文件可忽略）"
  fi
done <<EOF
$(find references -name '*.md' -print | sort)
EOF

echo
if [ "$fail" -eq 0 ]; then
  echo "结果：通过"
else
  echo "结果：失败"
fi
exit "$fail"
