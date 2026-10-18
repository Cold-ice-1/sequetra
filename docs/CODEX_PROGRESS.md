# Codex 开发进度

更新时间：2026-10-18。当前阶段：P0 Release 验证可靠性；本轮仅修复 DEX 检测误报。
本文件是断点记录，不代表批准合并或实际 Android 验收通过。等待用户下一次启动后继续。

## 分支与已完成工作

| 工作 | 已核对的提交 | 状态 |
| --- | --- | --- |
| main | `bac8a5883acac65852b35dc58c3c38f8890c842c` | 包含安全修复；本轮未修改 |
| PR #6 / `muse/r8-release-integrity` | `5418404216ea61c9cc849c01928a8afc8dd70a6c` | 包含 JNI/R8、专注恢复和启动检查修改；本轮未修改该分支 |
| PR #10 / `codex/theme-store-persistence` | `ce5b0c04811a04136c4bd4a1c549a270f2835c78` | 已有主题加载竞态、写入队列及 dispose 保存修复，避免重复实现 |
| `codex/repo-persistence-safety` | `ebc0e3fdcf9c49a7cf0aec98c3cee8694ad00687` | 已有损坏 JSON 保护、初始化顺序、写入失败和并发保存修复；前轮已推送，PR 创建受阻 |
| 本轮 `codex/dex-gate-failure-handling` | `9ae0bf78f6eac961e48f090897174e3f0a1df56a` | 基于上述 PR #6 提交；修复代码提交，后续文档提交只保存进度 |

本轮修改：

- `tool/verify_dex.py`：任何 DEX 的 dexdump 非零退出都导致检测失败；不再解析失败调用的部分 stdout。诊断只包含 DEX 名和退出码，不直接回显 stderr。
- `tool/test_verify_dex.py`：标准库回归测试，无新依赖。
- `docs/CODEX_PROGRESS.md`：本记录。

本轮 PR 应以 `muse/r8-release-integrity` 为目标分支，只包含本轮增量；不要将整条 Muse 分支作为本轮修复直接合入 main。未创建 PR、未合并、未发布。

## 验证证据

- `python3 -B -m unittest tool.test_verify_dex -v`：4 项通过。覆盖正常输出、失败调用仍有正确签名、多 DEX 中另一份解析失败、缺失或错误 JNI 证据。
- 同一组测试在修复前有 2 项失败，均为原代码错误返回成功；修复后全部通过。
- 两个 Python 文件语法检查及 `git diff --check` 通过；独立只读复查无阻塞问题。
- 本轮未运行 Flutter 测试、APK 构建、模拟器或真机测试：应用代码未改动，测试夹具不能证明真实 APK 可启动。
- 前轮已记录：主题分支 13 项测试通过；数据安全分支 21 项测试通过；对应 Dart 静态检查通过。本轮未重复运行，也未验证这些分支的组合结果。

## 访问限制与剩余 P0

- Git fetch 可读取 main、远程分支及 PR #6/#10 的 head。分支存在不代表 PR 仍开放或 CI 已通过。
- 本轮 `GET /repos/Cold-ice-1/sequetra/pulls?state=open&per_page=100` 在代理 CONNECT 阶段返回 403，未获得 GitHub API 响应；不重复请求，无法确认最新 PR/CI 状态或通过该路径创建 PR。不能据此断言 GitHub Token 缺少权限。
- R8/JNI：前轮已核对锁定插件源代码中的 JNI 描述符；现有保留规则范围较宽。取得实际 APK 及 DEX 证据前不要盲目缩小规则，也不要宣称黑屏已彻底修复。
- 候选产物参考：Actions run `39078985226`，Artifact `sequetra-release-diagnostics`。尚未核实其 APK 对应提交、签名、升级兼容性及 DEX 结果；代码有变化时优先复用最新成功 CI。
- Startup Check 仍需核查 Release APK 是否支持 `run-as`；使用 debug 签名不代表 APK 可调试。尚无最新日志，不能将失败归因于模拟器或应用。
- main 的 CI `contents: read` 和 Release 日志脱敏必须保留。PR #6 单独分支尚未包含全部 main 安全修改；前轮合并模拟可保留两者，实际集成时需重新核对。
- 数据安全分支与 PR #6 同时修改 `lib/data/repos.dart`，尤其 `FocusRepo.load()`；将来集成需同时保留读取失败保护和专注会话恢复，禁止强行覆盖。
- 主题分支与本轮工具补丁不重叠；主题、数据和 Muse 分支尚未完成组合验收。异步 dispose 保存不能保证系统强杀时完成；Focus 多键设置也不是原子事务。
- 全新安装、覆盖升级、重启数据恢复、模拟器启动及真机启动均仍需实际验证。

## 下一轮直接继续

1. 先 fetch 最新 main、上述分支和 PR refs，读取本文件及最新 CI；API 若仍被同一代理拒绝则停止重试。核对远程 `codex/dex-gate-failure-handling`，本轮最终推送结果见任务报告。
2. 优先补齐本轮小修复的 Draft PR（目标 Muse 分支），再取得最新 Startup Check 日志及匹配提交的 Release Artifact；先诊断现有证据，不重复编译。
3. 完成真实 DEX/启动验收后，再单独集成审查数据安全分支与 Muse 的重叠代码；保留存储键及数据格式。每轮只推进一个相关模块，独立测试、提交和 PR，未经审核不合并。
4. P0 稳定后才推进四大业务功能、Liquid Glass/主题与图标，再考虑通知、备份和性能。视觉与性能必须在支持的 Android 环境实测，不能以编译成功代替验收。

既有环境可使用 `/workspace/setup-sequetra/activate.sh`（仅在该文件仍存在时）；无需为本轮 Python 测试重新安装 Flutter。旧失败 Release 清理已完成，不重复删除或发布。

额度：当前没有可读取的 Codex 实时额度接口，无法报告剩余百分比；本轮以一个最小修复为界安全收尾，不自动唤醒或启动下一模块。
