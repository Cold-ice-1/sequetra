# Codex 开发进度

更新时间：2026-10-18（跨页面结算续轮）。当前阶段：P0 专注会话可靠性；本轮仅修复页面重挂载时对同一会话重复结算。
本文件是断点记录，不代表批准合并或实际 Android 验收通过。等待用户下一次启动后继续。

## 分支与已完成工作

| 工作 | 已核对的提交 | 状态 |
| --- | --- | --- |
| main | `bac8a5883acac65852b35dc58c3c38f8890c842c` | 包含安全修复；本轮未修改 |
| PR #6 / `muse/r8-release-integrity` | `9fff4f9792cbb0bae3e66b27930cf20d6a6c7568` | 与上一轮相同；包含旧版本固定 commit、Release 示例更新，未修改该分支 |
| `muse/tag-dependency-cleanup` | `dc524ab405494a16edcb6ef1844ee53c1a13a641` | 与上一轮相同，仅 CI/.gitignore 差异，本轮未修改 |
| PR #10 / `codex/theme-store-persistence` | `ce5b0c04811a04136c4bd4a1c549a270f2835c78` | 已有主题加载竞态、写入队列及 dispose 保存修复，避免重复实现 |
| `codex/repo-persistence-safety` | `ebc0e3fdcf9c49a7cf0aec98c3cee8694ad00687` | 已有损坏 JSON 保护、初始化顺序、写入失败和并发保存修复；前轮已推送，PR 创建受阻 |
| `codex/dex-gate-failure-handling` | `a75b93d165a1fc4ac4c1a0ac7e5c5d118872cf95` | 已推送；含 DEX 修复 `9ae0bf78f6eac961e48f090897174e3f0a1df56a` 及进度文档，本轮未重复实现 |
| `codex/startup-release-prefs-check` | `3282ee274f04096f5981af5c879c6452abf8ac0a` | 已推送；含取证修复 `132af95c657774f0348669fb22da32798917d87d` 及进度文档，本轮未修改 |
| `codex/focus-completion-persistence` | `98d3ffe8af00fdf995018f11c5d2909c2f74052d` | 已推送；含正常完成清理及新会话归属修复 `c84917e500c8f3d3544521b61a610b49c89a98d2`，本轮保留 |
| `codex/focus-session-write-safety` | `7e2fa84b3747561ce74b3d4c03b946156d9d94e4` | 已推送；含写入失败反馈及队列修复 `d0a31a317f440ea97fdf659c8d6b4f2acaac0964`，本轮保留 |
| `codex/focus-session-load-safety` | `853a543e9b3486013904a63bc3ac0386ea7599e2` | 已推送；含损坏会话保护 `5ffc620e7e06487784ca9989511e147d8ceea330`，本轮保留 |
| 上一轮 `codex/focus-restore-ownership` | `17bdc388e176f2e85d71eecc9495036053c70505` | 已推送；含恢复归属修复 `ed0aa9ce3ec06c68a1df317d767e154477e8e669`，本轮保留 |
| 本轮 `codex/focus-settlement-sharing` | `3c32e270fdef04afee3229abdcc15b89e22bf952` | 基于上一轮恢复归属修复；代码提交，后续文档提交只保存进度 |

本轮修改：

- `lib/data/repos.dart`：新增 `settleSession`，按同一 session 对象共享进行中的历史记录和清除操作；拒绝清除替换会话，失败传递给全部等待者，不自动重试。
- `lib/pages/focus_page.dart`：正常完成和恢复结算均等待共享操作，保留各页面的归属检查；重新进入的页面可正常进入休息阶段，不停在 00:00。周期计数只在成功且仍属于当前页面操作时更新。
- `test/focus_settlement_test.dart`：新增 6 项回归测试，覆盖两个页面入口重挂载、两种错误的双等待者传播、新会话不受旧失败污染、替换保护及读取失败阻断；未添加依赖。
- `docs/CODEX_PROGRESS.md`：本记录。

本轮 PR 目标为 `codex/focus-restore-ownership`，只包含本轮增量。前序恢复归属修复以读取分支为目标，读取修复以写入分支为目标，写入修复以专注完成分支为目标，专注完成及 DEX 修复以 Muse 为目标，启动取证修复以 DEX 分支为目标；这些 PR 因 API 阻塞仍待创建。没有复制提交或修改原分支；不要将整条 Muse 分支作为本轮修复直接合入 main。当前分支未引入 Muse 新增的两项 CI 提交，后续集成应保留这些上游更新。未合并、未发布。

## 验证证据

- 本轮 `flutter test --no-pub test/focus_settlement_test.dart test/focus_restore_ownership_test.dart test/focus_completion_test.dart test/focus_recovery_test.dart test/focus_session_persistence_test.dart test/focus_session_load_test.dart --reporter expanded`：36 项通过（6 项新增、30 项既有）。原有读取、写入失败、归属保护、正常完成与恢复测试继续通过。
- 两项重挂载 Widget 用例在修复前均记录两次，修复后各一次记录和一次清除，当前页面显示休息时间且可继续开始。另 4 项单元测试验证新接口的错误传播和保护边界。
- 独立只读复查无阻塞问题；整次操作共享，避免仅共享历史 Future 后新页面因旧页面清除而停在 00:00。
- `flutter analyze --no-pub lib/data/repos.dart lib/pages/focus_page.dart test/focus_settlement_test.dart` 无问题；执行时使用 `ANALYZER_STATE_LOCATION_OVERRIDE=/workspace/toolchains/analyzer-state`。`git diff --check` 通过。
- 上一轮恢复归属保护：24 项测试及静态检查通过；本轮继续验证 null→null 的重置/阶段切换与离页保存行为。
- 上一轮读取保护：28 项测试及静态检查通过；损坏输入、跨实例失败门禁和排队请求失效均已有证据，本轮未重复实现。缺省/null/未知字段及整数 phase 的旧行为保留。
- 前两轮已记录：DEX 检测 4 项 Python 测试通过；启动取证脚本 4 项测试及语法检查通过。工具位于各自分支，本分支不包含这些工具变更，本轮未重跑。
- 本轮未运行 APK 构建、模拟器或真机测试；Widget 测试不能证明真实 APK 可启动或强杀恢复的原子性。
- 前轮已记录：主题分支 13 项测试通过；数据安全分支 21 项测试通过；对应 Dart 静态检查通过。本轮未重复运行，也未验证这些分支的组合结果。

## 访问限制与剩余 P0

- Git fetch 可读取 main、远程分支及 PR #6/#10 的 head。分支存在不代表 PR 仍开放或 CI 已通过。
- 本轮 `GET /repos/Cold-ice-1/sequetra/pulls?state=open&per_page=100` 在代理 CONNECT 阶段返回 403，未获得 GitHub API 响应；不重复请求，无法确认最新 PR/CI 状态或通过该路径创建 PR。不能据此断言 GitHub Token 缺少权限。
- R8/JNI：前轮已核对锁定插件源代码中的 JNI 描述符；现有保留规则范围较宽。取得实际 APK 及 DEX 证据前不要盲目缩小规则，也不要宣称黑屏已彻底修复。
- 候选产物参考：Actions run `39078985226`，Artifact `sequetra-release-diagnostics`。尚未核实其 APK 对应提交、签名、升级兼容性及 DEX 结果；代码有变化时优先复用最新成功 CI。
- Startup Check 的 Release `run-as` 权限缺陷已静态确认并修复，取证错误不再混入 XML 或被吞掉。缺少真实模拟器及最新 CI 日志，不能断言这就是最近失败运行的原因，也不能宣布应用启动通过。
- main 的 CI `contents: read` 和 Release 日志脱敏必须保留。PR #6 单独分支尚未包含全部 main 安全修改；前轮合并模拟可保留两者，实际集成时需重新核对。
- 数据安全分支与 PR #6 同时修改 `lib/data/repos.dart`，尤其 `FocusRepo.load()`；将来集成需同时保留读取失败保护和专注会话恢复，禁止强行覆盖。
- 前轮会话队列仅覆盖 `seq.focus.session`，已有数据安全分支的队列处理其他键，当前没有同键竞争；未复制该分支整体修复。集成时仍须解决既有 `FocusRepo.load()` 重叠，并同时保留两组保护。
- `session` 保留最新操作意图，不能视为磁盘已保存；确认结果必须等待返回的 Future。失败后不回滚旧快照覆盖新操作，也不把 SharedPreferences 的缓存当成磁盘。队列覆盖同一 prefs 实例内的请求，不承诺跨 isolate/多进程顺序。
- 损坏会话读取保护已完成；未新增自动修复、清除或迁移。启动读取失败会沿用既有启动错误页，损坏数据的用户恢复流程仍待设计。已进入底层存储的写入无法撤回，前轮仅阻止尚未执行的排队请求。
- 本轮只共享同一 `FocusRepo`、同一 session 对象的进行中结算；独立仓库实例、显式重载产生的新对象或进程重启不共享该状态。已开始清除时重挂载会看到内存 session=null，休息阶段/周期的持久恢复仍不在本轮范围。
- `recordSession` 与 `saveSession(null)` 仍非原子操作：历史写入后、会话清除前进程被终止或清除失败，仍可能重复结算；未自动重跑整个结算，也未解决旧会话部分成功后的安全重试。
- 当前分支的 `recordSession` 仍提前修改内存并忽略 SharedPreferences 返回 false；修复已存在于独立数据安全分支，本轮未复制。新增错误传播测试使用注入异常，只验证共享操作不会吞错；不能证明底层历史写入已可靠。实际 `saveSession` 清除失败可能已经将内存 session 置 null，不能据此认定磁盘已清除。
- 本轮不与主题或 CI 工具代码重叠；Muse 后续修改页面时需保留会话归属和错误处理。多分支进度文件集成时需合并记录，不能覆盖其他分支的完成状态。
- 主题、数据和 Muse 分支尚未完成组合验收。异步 dispose 保存不能保证系统强杀时完成；Focus 多键设置也不是原子事务。
- 全新安装、覆盖升级、重启数据恢复、模拟器启动及真机启动均仍需实际验证。

## 下一轮直接继续

1. 先 fetch 最新 main、上述分支和 PR refs，读取本文件及最新 CI；API 若仍被同一代理拒绝则停止重试。核对远程 `codex/focus-settlement-sharing`，本轮最终推送结果见任务报告。
2. 访问恢复后补齐小修复的 Draft PR（目标分支见上文），取得最新 Startup Check 日志及匹配提交的 Release Artifact；在临时模拟器验证取证脚本，先复用产物，不为测试脚本重编译 APK。
3. 若远程验收仍阻塞，下一项本地 P0 优先是在新的独立集成分支整合已有 `codex/repo-persistence-safety`，明确解决 `FocusRepo.load()` 重叠并测试真实写入 false/异常，保留本轮会话保护，不改原分支、不直接合入 main。先完成已有安全修复的组合验证，再设计历史成功/会话清除失败后的安全恢复；不要重新实现既有队列或声称跨键原子性。跨实例/进程重复结算及损坏数据恢复流程仍待方案。保留存储键及格式，每轮只处理一个相关模块。
4. P0 稳定后才推进四大业务功能、Liquid Glass/主题与图标，再考虑通知、备份和性能。视觉与性能必须在支持的 Android 环境实测，不能以编译成功代替验收。

既有环境可使用 `/workspace/setup-sequetra/activate.sh`（仅在该文件仍存在时）；本轮复用现有 Flutter 和依赖，未修改依赖锁文件。旧失败 Release 清理已完成，不重复删除或发布。

额度：当前没有可读取的 Codex 实时额度接口，无法报告剩余百分比；本轮以一个最小修复为界安全收尾，不自动唤醒或启动下一模块。
