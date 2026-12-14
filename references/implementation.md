# 实施（§5）

> 何时读：真正动手改文件、写可重复执行的修复脚本、需要基线或回退时。

对应原文 §5。进入条件：用户已确认方案（「没问题 / 按默认 / 继续」）。

## 5.1 能执行就真执行

不停在方案。写一个可重复运行的修复脚本，脚本本身放 `./tmp/`。

### 脚本要素

1. **确定性定位**：精确匹配 / 结构化定位；命中数异常则整体中止、不落盘。
2. **改动前基线**：`git status --porcelain` 与 `git diff --cached --stat` 各存一份到
   `./tmp/`。回退时只还原本次涉及的文件，不动基线中已有的改动。
3. **改动**：最小侵入，只碰必要文件与行数。
4. **改完校验**：按任务类型选语法 / 编译 / 构建 / 单测 / 退出码 / `git diff` 回读比对。
5. **失败即回滚**：按 `git-boundary.md` 的回退命令对照执行，并报告用了哪一种。
   目标文件在基线中已有未提交改动时不回滚，按该文件「基线脏时」一节处理。
6. **自检摘要**：改了哪些关键符号、出现次数、版本号变化、退出码。
7. **幂等**：检测到已修复则中止，不重复改。

### 脚本骨架

```bash
#!/usr/bin/env bash
set -euo pipefail

root="$(git rev-parse --show-toplevel 2>/dev/null || pwd)"
cd "$root"
mkdir -p tmp

# 1) 确定性定位：命中数必须精确匹配预期
hits="$(grep -cF -- 'old_symbol' path/to/file || true)"
if [ "$hits" -ne 1 ]; then
  echo "定位命中 $hits 处，预期 1 处，中止" >&2
  exit 1
fi

# 2) 幂等：已修复则退出
if grep -qF -- 'new_symbol' path/to/file; then
  echo "已修复，跳过"
  exit 0
fi

# 3) 基线
git status --porcelain > tmp/baseline-status.txt
git diff --cached --stat > tmp/baseline-staged.txt

# 4) 改动（精确替换；不做额外备份，回退靠 git，见 git-boundary §0.5）
sed -i 's/old_symbol/new_symbol/' path/to/file

# 5) 校验
bash -n path/to/file
git diff -- path/to/file
```

### 回退

按意图选命令，并在报告里写明用的哪种（详见 `git-boundary.md`）：

- 只撤销暂存、保留工作区 → `git restore --staged -- <file>`
- 已暂存，连同工作区一并丢弃 → `git restore --source=HEAD --staged --worktree -- <file>`

判定顺序：先查该文件是否已出现在改动前基线快照中。若已有未提交改动，本次改动不具备
自动回滚能力：动手前告知风险并取得确认，失败时只报告、不执行 restore（见
`git-boundary.md`「基线脏时」）。

### `./tmp/` 与 Git

- `./tmp/` 天然不会被 add。
- 若尚未被 Git 忽略，向用户提出（`.gitignore` 或 `.git/info/exclude`），经确认后再改。

## 5.2 收尾

- 只 `git add <本次改动文件>`，不 commit。
- 已放行提交时按 `git-boundary.md` §0.3 准备完整命令，贴稿一次；用户点头后直接执行，不再要指纹或二次确认。
- 不新建提交信息文件。

## 5.3 文档与版本号

仅当任务要求或项目既有惯例要求时，才同步更新：

- 版本号
- 变更记录
- 文档注释

不做「顺手」的文档改写。

## 5.4 防复发

同一错误再次出现时，优先把它变成会失败的自动检查，而不是再写一句提醒。投入顺序：

| 顺序 | 手段 | 例 |
|---|---|---|
| 1 | 改 API / 结构，让正确用法成为唯一用法 | 去掉容易传错的开关参数 |
| 2 | 测试、lint、类型约束 | 加一条会失败的检查或回归用例 |
| 3 | 自然语言规则（本技能各条款） | 前两层放不下时才写 |

- 第一次犯错当场修；第二次判断是否结构性易错；第三次必须变成自动检查，否则不算修完。
- 能写成检查的不写叮嘱；检查要故意犯一次同样的错，确认它真的会失败。
- 不用解释性注释合法化妥协；一段代码需要大段注释才讲得清时，先考虑重构。
- 规则文件只收放不进自动检查的约束，不越写越长。
