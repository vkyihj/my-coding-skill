#!/usr/bin/env bash
# 校验本 skill 项目结构：frontmatter、命名、引用文件、孤儿文件、围栏、交叉引用、编码。
# 只读，不修改任何文件。用法：bash scripts/check-structure.sh
# 注：扇区文件系统上进程启动较慢，各项检查尽量批处理（每项 1–2 个进程）。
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

# 所有 Markdown（排除 .git 与 tmp），保留 ./ 前缀以便输出与旧版一致
md_list="$(find . -path ./.git -prune -o -path ./tmp -prune -o -name '*.md' -print | sort)"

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
res_files="$(find references assets scripts examples -type f ! -name '.*' -print 2>/dev/null | sort)"
if [ -z "$res_files" ]; then
  pass "无资源文件"
else
  # 一次 awk 扫描全部 Markdown，记录每个资源文件被哪些文件引用
  hits="$(printf '%s\n' "$md_list" | awk -v files="$res_files" '
    BEGIN { n = split(files, a, "\n"); for (i = 1; i <= n; i++) pat[a[i]] = 1 }
    NF {
      src = $0
      while ((getline line < src) > 0) {
        for (p in pat) {
          if (index(line, p) > 0 && index(" " seen[p] " ", " " src " ") == 0) {
            seen[p] = seen[p] " " src
          }
        }
      }
      close(src)
    }
    END { for (p in seen) print p "|" seen[p] }
  ')"
  declare -A refby
  while IFS='|' read -r p fl; do
    [ -n "${p:-}" ] && refby["$p"]="$fl"
  done <<EOF
$hits
EOF
  orphan=0
  for dir in references assets scripts examples; do
    [ -d "$dir" ] || continue
    while IFS= read -r f; do
      [ -n "$f" ] || continue
      rest=" ${refby[$f]:-} "
      rest="${rest//.\//}"
      rest="${rest// $f / }"
      if [ -n "${rest// /}" ]; then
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
fi

echo "== 代码围栏 =="
fence_bad=0
while IFS=$'\t' read -r ff nn; do
  [ -n "$ff" ] || continue
  if [ "${nn:-0}" -gt 0 ] && [ $((nn % 2)) -ne 0 ]; then
    bad "$ff 围栏数为奇数（$nn），可能有未闭合代码块"
    fence_bad=1
  fi
done <<EOF
$(printf '%s\n' "$md_list" | awk '
  NF {
    f = $0
    c = 0
    while ((getline line < f) > 0) if (line ~ /^[[:space:]]*```/) c++
    close(f)
    print f "\t" c
  }
')
EOF
[ "$fence_bad" -eq 0 ] && pass "全部 Markdown 围栏配对"

echo "== 交叉引用 =="
missing=0
# 标题里出现的节号：file|num
idx="$(awk '
  FNR == 1 { f = FILENAME }
  /^#{1,4}[[:space:]]+[0-9]+(\.[0-9]+)?/ {
    s = $0
    sub(/^#{1,4}[[:space:]]+/, "", s)
    sub(/[^0-9.].*$/, "", s)
    print f "|" s
  }
  /^#{1,4} .*§[0-9]/ {
    rest = $0
    while (match(rest, /§[0-9]+(\.[0-9]+)?/)) {
      print f "|" substr(rest, RSTART + 1, RLENGTH - 1)
      rest = substr(rest, RSTART + RLENGTH)
    }
  }
' references/*.md 2>/dev/null)"

declare -A has
known_sp=" "
while IFS='|' read -r f n; do
  [ -n "${f:-}" ] || continue
  has["$f|$n"]=1
  known_sp="$known_sp$n "
done <<EOF
$idx
EOF

if [ -z "$idx" ]; then
  warn "未从 references/ 提取到节号，跳过交叉引用检查"
else
  nums="$(grep -rhoE '§[0-9]+(\.[0-9]+)?' --include='*.md' \
    --exclude-dir=.git --exclude-dir=tmp . 2>/dev/null | sed 's/§//' | sort -u)"
  for num in $nums; do
    case "$known_sp" in
      *" $num "*) ;;
      *) bad "引用了不存在的节号：§$num"; missing=1 ;;
    esac
  done
  [ "$missing" -eq 0 ] && pass "全部 §N 节号在 references/ 中存在"

  pairs="$(grep -rhoE '(references/)?[a-z-]+\.md[^A-Za-z]{0,8}§[0-9]+(\.[0-9]+)?' \
    --include='*.md' --exclude-dir=.git --exclude-dir=tmp . 2>/dev/null \
    | sed -E 's#^.*/([A-Za-z0-9._-]+\.md)[^A-Za-z]{0,8}§([0-9]+(\.[0-9]+)?)$#\1|\2#; s#^([A-Za-z0-9._-]+\.md)[^A-Za-z]{0,8}§([0-9]+(\.[0-9]+)?)$#\1|\2#' \
    | sort -u)"
  while IFS='|' read -r xfile xnum; do
    [ -n "${xfile:-}" ] && [ -n "${xnum:-}" ] || continue
    xtarget="references/$xfile"
    [ -f "$xtarget" ] || xtarget="$xfile"
    [ -f "$xtarget" ] || continue
    [ -n "${has["$xtarget|$xnum"]:-}" ] && continue
    bad "$xfile 中找不到 §$xnum"
    missing=1
  done <<EOF
$pairs
EOF
  [ "$missing" -eq 0 ] && pass "指向具体文件的节号引用均可解析"
fi

echo "== 占位符 =="
todo_hits="$(grep -RInE 'TODO|TBD|FIXME|XXX|<待填>|lorem ipsum' \
  SKILL.md references assets 2>/dev/null)"
if [ -n "$todo_hits" ]; then
  while IFS= read -r line; do
    bad "残留占位符：$line"
  done <<EOF
$todo_hits
EOF
  fail=1
else
  pass "无残留占位符"
fi

echo "== 编码与标题 =="
bad_utf8=""
if command -v iconv >/dev/null 2>&1; then
  while IFS= read -r f; do
    [ -n "$f" ] || continue
    iconv -f UTF-8 -t UTF-8 "$f" >/dev/null 2>&1 || bad_utf8="$bad_utf8$f
"
  done <<EOF
$md_list
EOF
elif command -v python3 >/dev/null 2>&1; then
  # 单次调用批处理；stdin 走 heredoc，不会因等待终端输入而挂住
  bad_utf8="$(python3 - $md_list 2>/dev/null <<'PY'
import sys
for p in sys.argv[1:]:
    try:
        open(p, encoding="utf-8").read()
    except Exception:
        print(p)
PY
)"
else
  warn "iconv 与 python3 均不可用，跳过编码检查"
fi

while IFS= read -r f; do
  [ -n "$f" ] || continue
  case "
$bad_utf8" in
    *"
$f"*) bad "$f 不是合法 UTF-8" ;;
    *) pass "$f UTF-8" ;;
  esac
done <<EOF
$md_list
EOF

ref_md="$(find references -name '*.md' -print | sort)"
no_h1="$(printf '%s\n' "$ref_md" | awk '
  NF {
    f = $0
    ok = 0
    if ((getline line < f) > 0 && line ~ /^# /) ok = 1
    close(f)
    if (!ok) print f
  }')"
while IFS= read -r f; do
  [ -n "$f" ] || continue
  case "
$no_h1" in
    *"
$f"*) warn "$f 第 1 行不是 H1（模板文件可忽略）" ;;
    *) pass "$f 有 H1" ;;
  esac
done <<EOF
$ref_md
EOF

echo
if [ "$fail" -eq 0 ]; then
  echo "结果：通过"
else
  echo "结果：失败"
fi
exit "$fail"
