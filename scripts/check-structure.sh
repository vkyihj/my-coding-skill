#!/usr/bin/env bash
# 校验本 skill 项目结构：frontmatter、命名、引用文件、孤儿文件、围栏、交叉引用、编码。
# 只读，不修改任何文件。用法：bash scripts/check-structure.sh
set -uo pipefail

root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$root"

fail=0
pass() { printf '  ok    %s\n' "$*"; }
warn() { printf '  warn  %s\n' "$*"; }
info() { printf '  info  %s\n' "$*"; }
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
      info "目录名 $dir 与技能名 $name 不同（源仓库正常）；安装时落到 <skills-dir>/$name/"
    fi
  fi
fi

echo "== 引用文件 =="
refs="$(grep -rhoE '`(references|assets|scripts|examples)/[A-Za-z0-9._/-]+`' \
  --include='*.md' --exclude-dir=.git --exclude-dir=tmp . 2>/dev/null | tr -d '`' | sort -u)"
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

echo "== 孤儿文件 =="
orphan=0
for dir in references assets scripts examples; do
  [ -d "$dir" ] || continue
  while IFS= read -r f; do
    [ -n "$f" ] || continue
    if grep -rqF --exclude-dir=.git --exclude-dir=tmp --include='*.md' -- "$f" .; then
      pass "$f 已被引用"
    else
      bad "未被任何 Markdown 引用：$f"
      orphan=1
    fi
  done <<EOF
$(find "$dir" -type f ! -name '.*' -print | sort)
EOF
done
[ "$orphan" -eq 0 ] && pass "无孤儿文件"

echo "== 代码围栏 =="
fence_bad=0
while IFS= read -r f; do
  n="$(grep -c '^[[:space:]]*```' "$f" 2>/dev/null || true)"
  if [ "${n:-0}" -gt 0 ] && [ $((n % 2)) -ne 0 ]; then
    bad "$f 围栏数为奇数（$n），可能有未闭合代码块"
    fence_bad=1
  fi
done <<EOF
$(find . -path ./.git -prune -o -path ./tmp -prune -o -name '*.md' -print | sort)
EOF
[ "$fence_bad" -eq 0 ] && pass "全部 Markdown 围栏配对"

echo "== 交叉引用 =="
missing=0
known="$( {
  grep -hoE '^#{1,4}[[:space:]]+[0-9]+(\.[0-9]+)?' references/*.md 2>/dev/null \
    | grep -oE '[0-9]+(\.[0-9]+)?'
  grep -hoE '^#{1,4} .*§[0-9]+(\.[0-9]+)?' references/*.md 2>/dev/null \
    | grep -oE '§[0-9]+(\.[0-9]+)?' | sed 's/§//'
} | sort -u )"
if [ -z "$known" ]; then
  warn "未从 references/ 提取到节号，跳过交叉引用检查"
else
  for num in $(grep -rhoE '§[0-9]+(\.[0-9]+)?' --include='*.md' \
      --exclude-dir=.git --exclude-dir=tmp . 2>/dev/null | sed 's/§//' | sort -u); do
    if ! printf '%s\n' "$known" | grep -qxF -- "$num"; then
      bad "引用了不存在的节号：§$num"
      missing=1
    fi
  done
  [ "$missing" -eq 0 ] && pass "全部 §N 节号在 references/ 中存在"
fi

pairs="$(grep -rhoE '(references/)?[a-z-]+\.md[^A-Za-z]{0,8}§[0-9]+(\.[0-9]+)?' \
  --include='*.md' --exclude-dir=.git --exclude-dir=tmp . 2>/dev/null \
  | sed -E 's#^.*/([A-Za-z0-9._-]+\.md)[^A-Za-z]{0,8}§([0-9]+(\.[0-9]+)?)$#\1 \2#; s#^([A-Za-z0-9._-]+\.md)[^A-Za-z]{0,8}§([0-9]+(\.[0-9]+)?)$#\1 \2#' \
  | sort -u)"
while IFS=' ' read -r xfile xnum; do
  [ -n "${xfile:-}" ] && [ -n "${xnum:-}" ] || continue
  xtarget="references/$xfile"
  [ -f "$xtarget" ] || xtarget="$xfile"
  [ -f "$xtarget" ] || continue
  if grep -qE "^#{1,4}[[:space:]]+$xnum([^0-9.]|$)" "$xtarget" \
     || grep -qE "^#{1,4} .*§$xnum([^0-9.]|$)" "$xtarget"; then
    :
  else
    bad "$xfile 中找不到 §$xnum"
    missing=1
  fi
done <<EOF
$pairs
EOF
[ "$missing" -eq 0 ] && pass "指向具体文件的节号引用均可解析"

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
