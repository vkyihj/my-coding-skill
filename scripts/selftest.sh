#!/usr/bin/env bash
# 回归自测：校验器的负例、暂存汇报场景、安装与覆盖保护。
# 夹具一律建在 ./tmp/selftest/<时间戳>-<pid>/ 下，不清理（去留由使用者定）。
# 用法：bash scripts/selftest.sh     全部通过 exit 0
set -uo pipefail

root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$root" || exit 1

if [ ! -f SKILL.md ] || [ ! -d references ]; then
  echo "请在技能仓库根目录运行（缺 SKILL.md 或 references/）" >&2
  exit 2
fi

run_dir="tmp/selftest/$(date +%Y%m%d-%H%M%S)-$$"
mkdir -p "$run_dir" || exit 1

pass_n=0
fail_n=0

assert() {
  aname="$1"; awant="$2"; apat="$3"; agot="$4"; aout="$5"
  if [ "$agot" -eq "$awant" ] && { [ -z "$apat" ] || grep -qF -- "$apat" "$aout"; }; then
    printf '  ok    %s\n' "$aname"
    pass_n=$((pass_n + 1))
  else
    printf '  FAIL  %s（exit=%s，期望 %s%s）\n' \
      "$aname" "$agot" "$awant" "${apat:+，输出应含：$apat}"
    fail_n=$((fail_n + 1))
  fi
}

newcase() {
  c="$run_dir/$1"
  mkdir -p "$c"
  cp -r SKILL.md references assets scripts examples "$c/" 2>/dev/null
  printf '%s' "$c"
}

echo "== 校验器：正例与负例 =="

c="$(newcase clean)"
bash "$c/scripts/check-structure.sh" > "$c/out.txt" 2>&1
assert "干净副本通过" 0 "结果：通过" "$?" "$c/out.txt"

c="$(newcase orphan)"
printf '# 孤儿\n\n无引用。\n' > "$c/references/zzz-orphan.md"
bash "$c/scripts/check-structure.sh" > "$c/out.txt" 2>&1
assert "孤儿文件被拦下" 1 "未被任何 Markdown 引用" "$?" "$c/out.txt"

c="$(newcase selfref)"
printf '\n本文件：references/zzz-self.md\n' > "$c/references/zzz-self.md"
bash "$c/scripts/check-structure.sh" > "$c/out.txt" 2>&1
assert "只提自己不算被引用" 1 "未被任何 Markdown 引用" "$?" "$c/out.txt"

c="$(newcase fence)"
sed -i '0,/^```$/!{0,/^```$/d}' "$c/references/behavior.md" 2>/dev/null
bash "$c/scripts/check-structure.sh" > "$c/out.txt" 2>&1
assert "围栏断裂被拦下" 1 "围栏数为奇数" "$?" "$c/out.txt"

c="$(newcase xref-dangling)"
printf '\n见 `references/style.md` §9.9。\n' >> "$c/references/terminology.md"
bash "$c/scripts/check-structure.sh" > "$c/out.txt" 2>&1
assert "悬空节号被拦下" 1 "不存在的节号" "$?" "$c/out.txt"

c="$(newcase xref-wrong)"
printf '\n见 `references/style.md` §5.1。\n' >> "$c/references/terminology.md"
bash "$c/scripts/check-structure.sh" > "$c/out.txt" 2>&1
assert "错位节号被拦下" 1 "找不到 §5.1" "$?" "$c/out.txt"

c="$(newcase badref)"
sed -i 's#`references/style.md`#`references/nope.md`#' "$c/SKILL.md" 2>/dev/null
bash "$c/scripts/check-structure.sh" > "$c/out.txt" 2>&1
assert "坏引用被拦下" 1 "引用的文件不存在" "$?" "$c/out.txt"

c="$(newcase frontmatter)"
sed -i '4s/^---$/===/' "$c/SKILL.md" 2>/dev/null
bash "$c/scripts/check-structure.sh" > "$c/out.txt" 2>&1
assert "frontmatter 未闭合被拦下" 1 "frontmatter 未闭合" "$?" "$c/out.txt"

echo "== 暂存汇报场景 =="

c="$run_dir/stage-staged"
mkdir -p "$c/bin"
( cd "$c" && git init -q . 2>/dev/null && printf 'echo ok\n' > bin/x.sh \
  && git add bin/x.sh && bash "$root/scripts/stage-report.sh" ) > "$c/out.txt" 2>&1
assert "报告目标仓库" 0 "bin/x.sh" "$?" "$c/out.txt"
grep -qF "== 仓库 ==" "$c/out.txt" \
  && { printf '  ok    %s\n' "输出含仓库路径"; pass_n=$((pass_n + 1)); } \
  || { printf '  FAIL  %s\n' "输出含仓库路径"; fail_n=$((fail_n + 1)); }

c="$run_dir/stage-empty"
mkdir -p "$c"
( cd "$c" && git init -q . 2>/dev/null && printf 'a\n' > a.txt \
  && bash "$root/scripts/stage-report.sh" ) > "$c/out.txt" 2>&1
assert "空暂存给出提示" 0 "暂存区为空" "$?" "$c/out.txt"

c="$run_dir/stage-sensitive"
mkdir -p "$c/tmp"
( cd "$c" && git init -q . 2>/dev/null && printf 'leak\n' > tmp/leak.txt \
  && printf 'ok\n' > a.txt && git add tmp/leak.txt a.txt \
  && bash "$root/scripts/stage-report.sh" ) > "$c/out.txt" 2>&1
assert "敏感文件给出提示" 0 "敏感文件" "$?" "$c/out.txt"

c="$run_dir/stage-norepo"
mkdir -p "$c"
( cd "$c" && GIT_DIR="$c/nonexistent" bash "$root/scripts/stage-report.sh" ) \
  > "$c/out.txt" 2>&1
assert "仓库不可用时退出 1" 1 "不是 Git 仓库" "$?" "$c/out.txt"

echo "== 安装与覆盖保护 =="

dest_root="$run_dir/skills"
bash "$root/scripts/install.sh" "$dest_root" > "$run_dir/install.txt" 2>&1
assert "首次安装" 0 "已安装" "$?" "$run_dir/install.txt"

installed="$dest_root/$(sed -n 's/^name:[[:space:]]*//p' "$root/SKILL.md" | head -n 1)"
want_files="$(find SKILL.md README.md .gitignore references assets scripts examples \
  -type f 2>/dev/null | wc -l | tr -d ' ')"
got_files="$(find "$installed" -type f | wc -l | tr -d ' ')"
if [ "$got_files" = "$want_files" ]; then
  printf '  ok    %s（%s 个文件）\n' "安装文件齐全" "$got_files"; pass_n=$((pass_n + 1))
else
  printf '  FAIL  %s（%s != %s）\n' "安装文件齐全" "$got_files" "$want_files"; fail_n=$((fail_n + 1))
fi

printf '\n<!-- 本地改动 -->\n' >> "$installed/README.md"
bash "$root/scripts/install.sh" "$dest_root" > "$run_dir/reinstall.txt" 2>&1
assert "有差异时拒绝覆盖" 3 "--force" "$?" "$run_dir/reinstall.txt"
if grep -qF "本地改动" "$installed/README.md"; then
  printf '  ok    %s\n' "拒绝时未改动目标文件"; pass_n=$((pass_n + 1))
else
  printf '  FAIL  %s\n' "拒绝时未改动目标文件"; fail_n=$((fail_n + 1))
fi

bash "$root/scripts/install.sh" --force "$dest_root" > "$run_dir/force.txt" 2>&1
assert "--force 可覆盖" 0 "本次覆盖" "$?" "$run_dir/force.txt"
if grep -qF "本地改动" "$installed/README.md"; then
  printf '  FAIL  %s\n' "--force 后内容已还原"; fail_n=$((fail_n + 1))
else
  printf '  ok    %s\n' "--force 后内容已还原"; pass_n=$((pass_n + 1))
fi

echo
echo "夹具目录：$run_dir"
echo "结果：通过 $pass_n，失败 $fail_n"
[ "$fail_n" -eq 0 ]
