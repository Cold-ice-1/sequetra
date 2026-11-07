# Actions 存储维护说明

## 背景

本仓库为私有仓库，GitHub Actions 免费额度为每月 0.5 GB 存储（Artifacts + 缓存）。
2026-11-06 收到存储 90%（约 0.45 / 0.5 GB）提醒后进行本次维护。

存储堆积的主要来源（2026-11-06 核实，`main` 分支）：

- `ci.yml` 每次构建都上传 `sequetra-debug-apk`（约 100 MB），且未设置保留期，
  默认保留 90 天；
- `startup-check.yml` 每次运行都上传 `startup-check` 诊断附件（logcat、
  截图、UI 层级），同样未设置保留期，默认保留 90 天。

## 本次修改（维护分支 `maintenance/actions-storage-cleanup`）

只改保留期，不改任何构建、测试、发布逻辑：

| 工作流 | 附件 | 保留期 |
| --- | --- | --- |
| `ci.yml` | `sequetra-debug-apk`（Debug APK） | 3 天 |
| `ci.yml` | `sequetra-tour`（巡演截图与日志） | 3 天 |
| `startup-check.yml` | `startup-check`（启动诊断证据） | 7 天 |

`release.yml` 未改动：正式发布走 GitHub Release 资产，不属于 Actions
Artifacts 存储，不计入上述 0.5 GB 额度。

以下内容本次一律未动：

- 任何业务代码（`lib/`、`shaders/`、`test/`、`integration_test/`、
  `pubspec.yaml`、`pubspec.lock`）；
- Codex 的全部分支、提交与 PR（含 `codex/visual-stage*` 与
  `codex/visual-glass*` 共 37 个视觉重构分支）；
- `docs/CODEX_PROGRESS.md`（该文件在 Codex 分支上，不在 `main`）；
- 任何 GitHub Release、Workflow Run、历史 Artifact（删除需另行人工确认）。

## 保留下来的检查

本次修改保留了全部 CI 门禁，不破坏后续测试与发布：

- Flutter analyze、Flutter test、Android 构建、隐私/密钥扫描；
- Startup Check 的模拟器启动、升级回归与证据上传；
- DEX/JNI 验证与版本门禁（位于 PR #6 分支的 CI 版本中，`main` 的
  `ci.yml` 本身不包含该步骤，本次未引入也不删除）。

## 为什么本 PR 不会触发完整 Android 构建

- `ci.yml` 的 `push` 触发器只监听 `main` 分支；本分支的推送不触发。
- `ci.yml` 的 `pull_request` 触发器只监听 `lib/**`、`shaders/**`、
  `pubspec.yaml`、`pubspec.lock`、`test/**`；本 PR 只改
  `.github/workflows/*` 与本文档，不在触发路径内。
- `startup-check.yml` 与 `release.yml` 均为 `workflow_dispatch` 手动触发。

## 手动清理历史 Artifact 的方法

连接器的 GitHub 工具目前无法列出或删除 Artifacts，需人工在网页上操作：

1. 打开某次 Workflow Run 页面（如 CI 的某次运行），页面下方列出该次运行
   的 Artifacts，逐个删除；或在仓库 Settings → Actions → Caches 管理缓存。
2. 删除前先核对三类：
   - **必须保留**：Codex 尚未验收的构建证据、最新有效 Beta APK、唯一的
     失败日志、尚需排查的构建产物；
   - **可以删除**：已确认完全重复、无独立诊断价值、且保留了等效测试证据
     的历史附件；
   - **不确定**：无法判断是否仍有用途的文件，删除前必须先确认，不能擅自删。
3. 不得通过删除整个 Workflow Run 来间接清理附件。
4. 注意：删除附件减少的是未来占用，GitHub 已经累计的本周期计费用量不会
   因此立即清零。

## 视觉开发分支的后续集成

视觉开发分支还包含 Release 构建与 DEX/JNI 检查。整合本维护更新后：

- 普通 push 和 PR 仍执行已有构建与 DEX/JNI 检查，但不上传 Debug 或 Release APK；
- 手动运行 `ci.yml` 时可上传独立的 Debug APK 与 Release 诊断附件，两者保留 3 天；
- Debug 附件只包含 `app-debug.apk`，Release 诊断附件包含 Release APK 与 R8 配置；
- 手动 Startup Check 证据保留 7 天；巡演附件保留 3 天。

这些短期附件不是长期 Beta 交付渠道。`release.yml` 未因本次集成改变，也没有创建 Release。
