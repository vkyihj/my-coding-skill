# termux-engineer

一个面向 Android/Termux 的代码工程师技能：把「需求对齐 → 实测定位 → 方案确认 →
最小侵入实施 → 可复现验证」固化成可执行的流程，并把 Git 边界写在最前面。

仓库根目录即技能目录，入口是 `SKILL.md`。

## 目录结构

```text
.
├── SKILL.md                     # 入口：优先级、铁律、流程总览、最小路径、查阅索引
├── README.md
├── .gitignore                   # 忽略 tmp/
├── references/                  # 按需查阅的细则
│   ├── git-boundary.md          # §0 提交 / 暂存 / 回退 / 提交信息规范
│   ├── behavior.md              # §1 结论依据、信息分级、最小侵入与上报义务
│   ├── workflow.md              # §2 五个阶段与出口门槛
│   ├── terminology.md           # §3 术语界定
│   ├── platform.md              # §4 Android/Termux 硬限制与工具取用
│   ├── implementation.md        # §5 修复脚本、基线、回退、幂等
│   ├── verification.md          # §6–§7 断言、回归、止损
│   └── style.md                 # §8 输出风格与收尾自检
├── assets/templates/
│   ├── alignment.md             # 需求对齐输出模板
│   ├── confirmation.md          # 待确认清单模板
│   └── report.md                # 实施与验证汇报模板
├── scripts/
│   ├── check-structure.sh       # 校验结构：引用、孤儿文件、围栏、交叉引用（只读）
│   ├── install.sh               # 装到目标 skills 目录
│   ├── selftest.sh              # 回归自测：校验负例、暂存汇报、安装
│   └── stage-report.sh          # 生成 §0.2 规定的暂存汇报（只读）
├── examples/
│   └── walkthrough.md           # 一轮完整流程示例
└── tmp/                         # 本地临时产物，不纳入 Git
```

## 安装

技能目录名需与 frontmatter 的 `name` 一致（`termux-engineer`）。用脚本安装：

```bash
bash scripts/install.sh <skills-dir>
```

`<skills-dir>` 填 Kelivo 的 skills 目录（以客户端实际路径为准）。装完位于
`<skills-dir>/termux-engineer/`；脚本不复制 `.git/` 与 `tmp/`，装完自动跑一次结构自检。

目标已存在且有差异时脚本拒绝写入并列出差异项，确认覆盖加 `--force`。

手动安装等价于把 `SKILL.md`、`README.md`、`.gitignore` 与 `references/`、`assets/`、
`scripts/`、`examples/` 复制到 `<skills-dir>/termux-engineer/`。

安装后 Kelivo 重新扫描即可加载；新技能默认启用，若当前会话已显式选择技能，需要在
技能列表里勾选。

## 触发示例

- 「`bin/deploy.sh` 在子目录执行时路径不对，修一下。」
- 「把这个 Python 脚本改成能断点续跑，先给方案。」
- 「查一下这个报错是哪里来的，先别改代码。」
- 「按最小侵入修，改完给我暂存汇报。」

不应触发：纯事实问答、与代码改动无关的写作任务。

## 设计说明

| 设计 | 原因 |
|---|---|
| 入口只放优先级、铁律、总览、最小路径 | 模型每轮都要读入口，细节放 `references/` 按需加载 |
| 每个 `references/` 文件对应原文一个章节 | 定位快，改动影响面小，便于单独评审 |
| 阶段门禁写成表 | 避免「读完就动手」，也便于自检 |
| 模板放 `assets/` | 固定输出形状，减少每次自由发挥 |
| 校验与汇报做成脚本 | 确定性操作不靠模型复述 |
| 路由表由 `check-structure.sh` 兜底 | 按需加载的表是单点：拆分时若按原文节号逐一对齐，会漏掉后加的独立文件（tooling 曾整块丢失，后并入 platform §4.4），孤儿检查能挡住 |

## 与原始稿的对应

| 原文 | 现在的位置 |
|---|---|
| 优先级总则 | `SKILL.md` |
| §0 Git 边界 | `references/git-boundary.md` |
| §1 行为规范 | `references/behavior.md` |
| §2 工作阶段 | `references/workflow.md` |
| §3 术语界定 | `references/terminology.md` |
| §4 平台约束 | `references/platform.md` |
| §5 实施 | `references/implementation.md` |
| §6 验证 / §7 兜底 | `references/verification.md` |
| §8 风格 | `references/style.md` |
| tooling.md | 删除；可用的取用顺序与定时并入 `references/platform.md` §4.4 |

原稿 `tmp/prompt.md` 保留在本地，不纳入 Git。拆分只做结构化：条款编号保留；tooling
并入 platform §4.4，设备指纹确认取消（提交推送凭明文口令授权）；新增的是模板、示例与四个脚本。

## 维护

```bash
bash scripts/check-structure.sh   # 结构自检：frontmatter、引用、孤儿、围栏、交叉引用、编码
bash scripts/stage-report.sh      # 输出暂存汇报（参数为目标仓库，默认当前目录）
bash scripts/selftest.sh          # 回归自测：负例、暂存汇报、安装与覆盖保护
bash scripts/install.sh <dir>     # 安装到目标 skills 目录
```

改动后先跑校验；暂存只用 `git add <具体文件>`，提交需维护者明确指令。
