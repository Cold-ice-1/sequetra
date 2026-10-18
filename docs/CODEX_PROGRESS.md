# Codex 开发进度

更新时间：2026-10-18（续轮）。当前阶段：P0 Release 启动取证可靠性；本轮仅修复偏好文件读取权限及失败传播。
本文件是断点记录，不代表批准合并或实际 Android 验收通过。等待用户下一次启动后继续。

## 分支与已完成工作

| 工作 | 已核对的提交 | 状态 |
| --- | --- | --- |
| main | `bac8a5883acac65852b35dc58c3c38f8890c842c` | 包含安全修复；本轮未修改 |
| PR #6 / `muse/r8-release-integrity` | `5418404216ea61c9cc849c01928a8afc8dd70a6c` | 包含 JNI/R8、专注恢复和启动检查修改；本轮未修改该分支 |
| PR #10 / `codex/theme-store-persistence` | `ce5b0c04811a04136c4bd4a1c549a270f2835c78` | 已有主题加载竞态、写入队列及 dispose 保存修复，避免重复实现 |
| `codex/repo-persistence-safety` | `ebc0e3fdcf9c49a7cf0aec98c3cee8694ad00687` | 已有损坏 JSON 保护、初始化顺序、写入失败和并发保存修复；前轮已推送，PR 创建受阻 |
| 上一轮 `codex/dex-gate-failure-handling` | `a75b93d165a1fc4ac4c1a0ac7e5c5d118872cf95` | 已推送；含 DEX 修复 `9ae0bf78f6eac961e48f090897174e3f0a1df56a` 及进度文档，本轮未重复实现 |
| 本轮 `codex/startup-release-prefs-check` | `132af95c657774f0348669fb22da32798917d87d` | 基于上一轮分支；代码修复提交，后续文档提交只保存进度 |

本轮修改：

- `.github/workflows/startup-check.yml`：以取证脚本替换两处 Release `run-as`；stderr 独立留档，启用 `set -ex`，取证失败立即终止；保留 `contents: read`。
- `tool/capture_startup_prefs.sh`：仅允许模拟器，验证 adbd root 权限后用 `adb shell -T cat` 读取固定应用偏好路径；保留远端退出码及独立 stderr，成功后才发布 XML，失败清理临时输出。未改变 APK 的 debuggable 或签名配置。
- `tool/test_capture_startup_prefs.py`：执行真实脚本、替换 adb 的标准库测试，无新依赖。
- `docs/CODEX_PROGRESS.md`：本记录。

本轮 PR 应以 `codex/dex-gate-failure-handling` 为目标分支，只包含本轮增量；前序 DEX 修复 PR 的目标仍为 `muse/r8-release-integrity`。这是依赖前序修复的独立分支，没有复制提交或修改 Muse。不要将整条分支链直接合入 main。因 API 访问阻塞，两个 PR 均待创建；未合并、未发布。

## 验证证据

- 本轮 `python3 -B -m unittest tool.test_capture_startup_prefs -v`：4 项通过。覆盖正常读取、root 请求返回成功但仍无权限、读取中途失败（保留原快照且清理临时文件）、拒绝非模拟器。
- `bash -n tool/capture_startup_prefs.sh`、工作流内模拟器脚本语法、Python 语法及 `git diff --check` 通过；核对两处调用不吞错误且保留 `contents: read`。
- 独立复查发现 `adb exec-out` 不可靠传递远端退出状态，已改为 `adb shell -T` 后重跑测试通过；本机 adb help 确认其退出码及 stderr 语义。实际 API 35 模拟器上的 root 和取证仍未执行。
- 上轮 `python3 -B -m unittest tool.test_verify_dex -v`：4 项通过；修复前其中 2 项复现假通过。DEX 文件本轮未改，未重复运行。
- 本轮未运行 Flutter 测试、APK 构建、模拟器或真机测试：应用代码未改动，测试夹具不能证明真实 APK 可启动。
- 前轮已记录：主题分支 13 项测试通过；数据安全分支 21 项测试通过；对应 Dart 静态检查通过。本轮未重复运行，也未验证这些分支的组合结果。

## 访问限制与剩余 P0

- Git fetch 可读取 main、远程分支及 PR #6/#10 的 head。分支存在不代表 PR 仍开放或 CI 已通过。
- 本轮 `GET /repos/Cold-ice-1/sequetra/pulls?state=open&per_page=100` 在代理 CONNECT 阶段返回 403，未获得 GitHub API 响应；不重复请求，无法确认最新 PR/CI 状态或通过该路径创建 PR。不能据此断言 GitHub Token 缺少权限。
- R8/JNI：前轮已核对锁定插件源代码中的 JNI 描述符；现有保留规则范围较宽。取得实际 APK 及 DEX 证据前不要盲目缩小规则，也不要宣称黑屏已彻底修复。
- 候选产物参考：Actions run `39078985226`，Artifact `sequetra-release-diagnostics`。尚未核实其 APK 对应提交、签名、升级兼容性及 DEX 结果；代码有变化时优先复用最新成功 CI。
- Startup Check 的 Release `run-as` 权限缺陷已静态确认并修复，取证错误不再混入 XML 或被吞掉。缺少真实模拟器及最新 CI 日志，不能断言这就是最近失败运行的原因，也不能宣布应用启动通过。
- main 的 CI `contents: read` 和 Release 日志脱敏必须保留。PR #6 单独分支尚未包含全部 main 安全修改；前轮合并模拟可保留两者，实际集成时需重新核对。
- 数据安全分支与 PR #6 同时修改 `lib/data/repos.dart`，尤其 `FocusRepo.load()`；将来集成需同时保留读取失败保护和专注会话恢复，禁止强行覆盖。
- 主题分支与本轮工具补丁不重叠；主题、数据和 Muse 分支尚未完成组合验收。异步 dispose 保存不能保证系统强杀时完成；Focus 多键设置也不是原子事务。
- 全新安装、覆盖升级、重启数据恢复、模拟器启动及真机启动均仍需实际验证。

## 下一轮直接继续

1. 先 fetch 最新 main、上述分支和 PR refs，读取本文件及最新 CI；API 若仍被同一代理拒绝则停止重试。核对远程 `codex/startup-release-prefs-check`，本轮最终推送结果见任务报告。
2. 优先补齐两轮小修复的 Draft PR（目标分支见上文），再取得最新 Startup Check 日志及匹配提交的 Release Artifact；在临时模拟器验证本轮取证脚本，先复用产物，不为测试脚本重编译 APK。
3. 完成真实 DEX/启动验收后，再单独集成审查数据安全分支与 Muse 的重叠代码；保留存储键及数据格式。每轮只推进一个相关模块，独立测试、提交和 PR，未经审核不合并。
4. P0 稳定后才推进四大业务功能、Liquid Glass/主题与图标，再考虑通知、备份和性能。视觉与性能必须在支持的 Android 环境实测，不能以编译成功代替验收。

既有环境可使用 `/workspace/setup-sequetra/activate.sh`（仅在该文件仍存在时）；无需为本轮 Python 测试重新安装 Flutter。旧失败 Release 清理已完成，不重复删除或发布。

额度：当前没有可读取的 Codex 实时额度接口，无法报告剩余百分比；本轮以一个最小修复为界安全收尾，不自动唤醒或启动下一模块。
