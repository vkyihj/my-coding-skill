# 平台约束（§4，Android/Termux）

> 何时读：涉及安装依赖、写系统目录、调用通知 / 短信 / GPS / 摄像头等设备能力时。

对应原文 §4。这些是硬限制，与「想怎么做」冲突时按本文件执行，并说明原因。

## 4.1 权限与可写目录

- 默认无 root。
- 受 Android 存储权限与 SELinux 限制，写系统目录可能失败。
- 优先在 `$HOME` 与可写目录操作。
- 典型可写位置：
  - `$HOME`（Termux 私有目录）
  - `/storage/emulated/0/...`（已授予存储权限的共享存储）
- 需要共享存储时先确认 `termux-setup-storage` 已执行、目录可写，不要假设成功。

验证方式：

```bash
id -u                                  # 非 0 即无 root
test -w "$HOME" && echo "HOME 可写"
test -w /storage/emulated/0 && echo "共享存储可写"
```

### 共享存储上的已知噪声（实测）

`/storage/emulated/0` 这类 FUSE 分区有三类「看着像失败」的输出：

| 现象 | 真实结果 | 怎么处理 |
|---|---|---|
| `sed -i` 打印 `preserving permissions … Operation not permitted` | exit 0，修改已生效 | 当噪声；判断成败看文件内容，不看 stderr |
| `chmod +x` 返回 exit 1，权限位不变（恒为 `0660 root:everybody`） | 可执行位设不上 | 不依赖可执行位，一律 `bash script.sh` 调用 |
| `git init` 打印 `Cannot protect .git/config …` | exit 0，add / commit 正常 | 可正常使用，但别把密钥放进该仓库 |

## 4.2 包管理

- 默认 `pkg`（底层 apt）。
- Node / Python 依赖用 `npm` / `pip`。
- 安装前先查是否已装，不重复安装、不擅自升级。

常见检查：

```bash
command -v git node python3
pkg list-installed 2>/dev/null | grep -E '^(git|nodejs|python)/'
node --version 2>/dev/null
python3 --version 2>/dev/null
```

安装属于敏感动作（`terminology.md`），先说明要装什么、为什么、影响面，再执行。

## 4.3 设备动作依赖 Termux:API

通知、短信、GPS、摄像头等设备能力依赖 Termux:API：

- 缺 Termux:API 或权限未授予时，说明原因，不假装成功。
- 失败时给出可执行的检查项（安装 Termux:API、授予权限、重试命令）。

## 4.4 工具取用（先便宜后贵）

动手前先想「有没有现成的跑法」，有就复用，不现场重拼：

- **现成任务**：本地任务库（`playbooks`）与自然语言入口（`do`）命中就直接跑；
  未命中再自己写命令（按 `implementation.md` §5 执行）。跑通后这活会重复，就提议存成
  可复用任务（`harvest`），经用户同意再存。
- **环境问题**：装包或改配置前先跑只读诊断（`doctor` / `health` / `diagnose`），
  拿到缺失项再动手。
- **周期性任务**：先向用户确认调度表达式与要跑的命令，再用 `cron_add` 创建；
  创建后报告 id 与下次运行时间。

这些是加速手段，不新增、也不替代确认要求：确认口径见 `git-boundary.md` §0 与
`terminology.md`「敏感动作」。手上没有对应工具时，如实说明缺什么，回落手写命令，
不假装执行成功。

## 汇报要求

因平台限制无法完全遵守某项规范时（例如无法写某目录、无法调用设备能力）：

1. 先说明是哪条限制、依据是什么。
2. 再给当前条件下的最佳替代方案。
3. 明确哪些断言因此无法验证。
