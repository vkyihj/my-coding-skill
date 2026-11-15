# 完整一轮：从复现到暂存

> 示例项目为虚构，用于展示流程形状；命令与输出是示意，不作为实测证据。

## 用户请求

```text
bin/batch-rename.sh 在项目子目录里跑，文件全跑到上一级去了，修一下。
```

属于单点 bug 修复，跳过 §2.1，直接进入 §2.2。

---

## §2.2 定位与复现

在 `tmp/` 下建一个一次性沙箱，避免测试产物落进仓库：

```bash
$ mkdir -p tmp/before/bin tmp/before/in/a
$ cp bin/batch-rename.sh tmp/before/bin/
$ printf 'x\n' > tmp/before/in/a/1.txt
$ git -C tmp/before init -q
$ ( cd tmp/before && bash bin/batch-rename.sh in/a bak )
renamed 1 file -> /…/tmp/before/in/1.txt.bak
$ echo $?
0
```

文件落在 `tmp/before/in/`，预期是沙箱根 `tmp/before/`。复现成功。

根因（实测）：

```bash
$ grep -n 'src=\|dst=' bin/batch-rename.sh
14:  src="${1:-.}"
15:  dst="$(cd "$src" && pwd)/.."
16:  find "$src" -maxdepth 1 -type f -exec mv {} "$dst/" \;
```

- 第 15 行把目标目录固定成「源目录的上一级」，与调用时所在目录无关。
- 触发条件：`$src` 是子目录，且其父目录不是期望输出位置。
- 影响面：`rename` 子命令；`--dry-run` 复用同一段路径计算，同样受影响。
- 严重度：中——文件被移到父目录，未覆盖、未删除，可恢复。

多种可能成因（逐一验证）：

| 假设 | 验证方式 | 结果 |
|---|---|---|
| 目标目录按 cwd 解析 | 在不同 cwd 下跑同一命令，比较输出 | 目标始终是 `$src/..`，与 cwd 无关 → 否 |
| 目标目录固定为 `$src/..` | 读第 15 行 | 是 |
| 存在环境变量覆盖 | `grep -n 'OUT_DIR' bin/batch-rename.sh` | 无命中 → 否 |

完成标准四项齐全，进入 §2.3。

---

## §2.3 方案 + 待确认

| # | 方案 | 改动 | 代价 | 推荐 |
|---|---|---|---|---|
| A | 目标目录改为仓库根 | 第 15 行改为优先取 `git rev-parse --show-toplevel`，无 Git 时退回 `$src/..` | 2 行；需处理无 Git 场景 | ★ |
| B | 新增 `--dest` 参数 | 新增参数解析与校验 | 约 20 行；改变 CLI | |

行为变更点：

| 变更面 | 现在 | 改后 |
|---|---|---|
| 输出位置 | 固定 `$src/..` | 仓库根；无 Git 时仍为 `$src/..` |

待确认：

| # | 事项 | 推荐默认值 |
|---|---|---|
| 1 | 无 Git 时是否保持旧行为 | 是，保持 `$src/..` |
| 2 | `--dry-run` 是否一起改 | 是，复用同一段路径计算 |

> 以下为建议默认值，以你确认为准。

用户回复：「按默认」。

---

## §2.4 实施

```bash
$ mkdir -p tmp
$ cat > tmp/fix-path.sh <<'EOF'
#!/usr/bin/env bash
set -euo pipefail
cd "$(git rev-parse --show-toplevel)"
mkdir -p tmp

hits="$(grep -cF -- 'pwd)/..' bin/batch-rename.sh || true)"
[ "$hits" -eq 1 ] || { echo "命中 $hits 处，中止"; exit 1; }
grep -qF -- 'show-toplevel' bin/batch-rename.sh && { echo "已修复"; exit 0; }

git status --porcelain > tmp/baseline-status.txt
git diff --cached --stat > tmp/baseline-staged.txt

python3 - <<'PY'
from pathlib import Path
p = Path("bin/batch-rename.sh")
s = p.read_text()
old = 'dst="$(cd "$src" && pwd)/.."'
new = ('root="$(git rev-parse --show-toplevel 2>/dev/null || true)"\n'
       'dst="${root:-$(cd "$src" && pwd)/..}"')
assert s.count(old) == 1
p.write_text(s.replace(old, new))
PY

bash -n bin/batch-rename.sh
EOF
$ bash tmp/fix-path.sh
$ echo $?
0
```

校验：

```bash
$ bash -n bin/batch-rename.sh; echo $?
0
$ git diff -- bin/batch-rename.sh
-  dst="$(cd "$src" && pwd)/.."
+  root="$(git rev-parse --show-toplevel 2>/dev/null || true)"
+  dst="${root:-$(cd "$src" && pwd)/..}"
```

---

## §2.5 验证

在全新的沙箱里重跑原场景：

```bash
$ mkdir -p tmp/after/bin tmp/after/in/a
$ cp bin/batch-rename.sh tmp/after/bin/
$ printf 'x\n' > tmp/after/in/a/1.txt
$ git -C tmp/after init -q
$ ( cd tmp/after && bash bin/batch-rename.sh in/a bak )
renamed 1 file -> /…/tmp/after/1.txt.bak
$ echo $?
0
```

| # | 命令 | 预期退出码 | 预期输出 / 状态 | 实际 | 结论 |
|---|---|---|---|---|---|
| 1 | 上面的沙箱复跑 | 0 | 目标为 `tmp/after/1.txt.bak` | 0，路径正确 | 通过 |
| 2 | `test -f tmp/after/1.txt.bak && test ! -e tmp/after/in/1.txt.bak` | 0 | 新位置有文件，旧位置没有 | 0 | 通过 |
| 3 | `bash -n bin/batch-rename.sh` | 0 | 无输出 | 0 | 通过 |
| 4 | `git status --short` | — | 仅 `M bin/batch-rename.sh` 与 `?? tmp/` | 符合 | 通过 |

回归：在沙箱里对 `in/a` 再跑一次 `--dry-run`，输出目标为 `tmp/after/`，与真实执行
一致；未发现相邻功能受影响。

---

## 汇报

```bash
$ git add bin/batch-rename.sh
$ git status --short
 M bin/batch-rename.sh
?? tmp/
```

```text
 bin/batch-rename.sh | 2 +-
 1 file changed, 2 insertions(+), 1 deletion(-)
```

已暂存，未提交，等待你的提交指令。

---

## §8.2 自检

| # | 自检项 | 结果 |
|---|---|---|
| ① | 是否触碰 Git 边界 | 否，只 `git add` 了一个文件 |
| ② | 是否把【假设】写成【事实】 | 否，无 Git 场景标了待验证 |
| ③ | 是否省略更优方案 | 否，方案 B 已列出 |
| ④ | 是否停在正确门槛 | 是，验证完才汇报 |
| ⑤ | 是否含实际动作自陈 | 是 |

实际执行：读了脚本、在 `tmp/` 沙箱复现、跑了 `bash -n`、改了 1 个文件并暂存；
实际未执行：未 commit、未 push、未安装依赖、未删 `tmp/`。
