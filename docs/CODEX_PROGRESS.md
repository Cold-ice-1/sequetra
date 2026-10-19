# Codex 开发进度

更新时间：2026-10-19（启动 CI 集成续轮）。当前阶段：P0 启动验证工具集成；本轮整合已有 DEX/Startup Check 修复及 Muse 最新两项 CI 更新，保留 main 的安全配置。
本文件是断点记录，不代表批准合并或实际 Android 验收通过。等待用户下一次启动后继续。

## 分支与已完成工作

| 工作 | 已核对的提交 | 状态 |
| --- | --- | --- |
| main | `bac8a5883acac65852b35dc58c3c38f8890c842c` | 包含安全修复；本轮未修改 |
| PR #6 / `muse/r8-release-integrity` | `9fff4f9792cbb0bae3e66b27930cf20d6a6c7568` | 与上一轮相同；包含旧版本固定 commit、Release 示例更新，未修改该分支 |
| `muse/tag-dependency-cleanup` | `dc524ab405494a16edcb6ef1844ee53c1a13a641` | 与上一轮相同，仅 CI/.gitignore 差异，本轮未修改 |
| PR #10 / `codex/theme-store-persistence` | `ce5b0c04811a04136c4bd4a1c549a270f2835c78` | 前轮原样纳入主题集成分支；本轮保留，原 PR/分支未改、未合并到 main |
| `codex/repo-persistence-safety` | `ebc0e3fdcf9c49a7cf0aec98c3cee8694ad00687` | 原分支未改；前轮已在独立集成分支保留原提交历史，纳入已有修复，PR 创建仍受阻 |
| `codex/dex-gate-failure-handling` | `a75b93d165a1fc4ac4c1a0ac7e5c5d118872cf95` | 已推送；含 DEX 修复 `9ae0bf78f6eac961e48f090897174e3f0a1df56a`，本轮保留原提交整合，原分支未改 |
| `codex/startup-release-prefs-check` | `3282ee274f04096f5981af5c879c6452abf8ac0a` | 已推送；含取证修复 `132af95c657774f0348669fb22da32798917d87d`，本轮保留原提交整合，原分支未改 |
| `codex/focus-completion-persistence` | `98d3ffe8af00fdf995018f11c5d2909c2f74052d` | 已推送；含正常完成清理及新会话归属修复 `c84917e500c8f3d3544521b61a610b49c89a98d2`，本轮保留 |
| `codex/focus-session-write-safety` | `7e2fa84b3747561ce74b3d4c03b946156d9d94e4` | 已推送；含写入失败反馈及队列修复 `d0a31a317f440ea97fdf659c8d6b4f2acaac0964`，本轮保留 |
| `codex/focus-session-load-safety` | `853a543e9b3486013904a63bc3ac0386ea7599e2` | 已推送；含损坏会话保护 `5ffc620e7e06487784ca9989511e147d8ceea330`，本轮保留 |
| `codex/focus-restore-ownership` | `17bdc388e176f2e85d71eecc9495036053c70505` | 已推送；含恢复归属修复 `ed0aa9ce3ec06c68a1df317d767e154477e8e669`，本轮保留 |
| `codex/focus-settlement-sharing` | `13752d7f81c816dde2f465740fbb7ceab3d843bf` | 已推送；含共享结算修复 `3c32e270fdef04afee3229abdcc15b89e22bf952`，本轮保留 |
| `codex/persistence-integration` | `04510a84ca9f65ea50b6a046034aeec3d1b0b313` | 已推送；含集成提交 `6394fa508bf046a9e1c5a97e9f0a0201da39b1ed`，保留原提交关系 |
| `codex/focus-clear-retry` | `3dc494a154988a261e2960f5c7da8460c3fe0895` | 已推送；含清除重试修复 `cf2dc44a6c3942beb94eaebda6bb64b29160afc4`，本轮保留 |
| 上一轮 `codex/theme-persistence-integration` | `777905a8a20594103d2d2b84bc584284a68a417f` | 已推送；含集成提交 `4eadea93388697abfe891701409cfcdc31169fd2`，本轮保留 |
| 本轮 `codex/startup-ci-integration` | `841ee9a932c43a73d553add220d563cc90a62ad8` | 已整合工具提交 `aeb39b0b623ba0e296ad620bfdb3b827954a897b` 及 Muse 最新 CI；后续文档提交只保存进度 |

本轮修改：

- `tool/verify_dex.py`、`tool/test_verify_dex.py`：原样引入已完成的 dexdump 失败门禁及 4 项测试。
- `tool/capture_startup_prefs.sh`、`tool/test_capture_startup_prefs.py`：原样引入模拟器身份/root 检查、原子输出和错误传播及 4 项测试。
- `.github/workflows/startup-check.yml`：组合上述取证脚本与 Muse 的 OLD 固定提交 `0123eff77eb8c98aee2839a355060c29a3124795`，该提交已核对存在。
- `.github/workflows/release.yml`：仅更新版本输入示例为 `v0.3.2-beta.1`；保留原 `github.token` 引用及 main 日志脱敏。
- `docs/CODEX_PROGRESS.md`：本记录。没有修改应用、主题、依赖、Android、资源或版本号。

本轮 PR 目标为 `codex/theme-persistence-integration`。通过两个本地 merge 保留 Startup/DEX 与 Muse 的原提交关系，不复制已有修复提交，不改源分支。唯一冲突为旧进度文档，保留最新记录并补充本轮结果；源码无冲突。Muse 的版本示例提交还改动了 Token 引用，整合时保留现有安全配置。
前序主题以清除重试为目标，清除重试以数据集成为目标，数据集成以共享结算为目标，共享结算以恢复归属为目标，恢复归属以读取为目标，读取以写入为目标，写入以专注完成为目标，专注完成及 DEX 以 Muse 为目标，启动取证以 DEX 为目标；这些 PR 交由外部 GitHub 连接创建。未合并任何 GitHub PR、未向 main 推送、未发布；不要将整条 Muse 分支直接合入 main。

## 验证证据

- 本轮 `python3 -m unittest -v tool.test_verify_dex tool.test_capture_startup_prefs`：8 项通过。覆盖 dexdump 非零退出/部分有效输出、多 DEX 失败、JNI 证据缺失，以及模拟器 root 验证、物理设备拒绝、读取失败保持旧快照。
- `bash -n tool/capture_startup_prefs.sh` 通过；使用现有 PyYAML 解析 3 份工作流，并对其中 33 段 run/script 执行 `bash -n`，均通过。没有新增依赖。
- 组合核对通过：CI 与 Startup `contents: read` 保留，Release 扫描和 Token 引用与 main 相同；Startup 取证调用与原修复一致，OLD 固定提交保留；Release/Startup 仍仅手动触发。本轮未触发工作流或构建。
- 对实际 Release 扫描脚本执行临时合成夹具：空数据通过，模拟敏感值被拒绝，输出不含值或路径。首次夹具缺少扫描路径导致 grep 返回 2，补齐与仓库一致的路径后验证通过，未改扫描实现。
- 四个工具源码/测试文件与已有 Startup 分支逐字相同；应用、Flutter 测试、依赖、资源及 Android 路径与前轮完全相同。独立只读复查无新增阻塞；`git diff --check` 通过。
- 前轮证据保留：主题组合 44 项、清除重试 50 项、数据集成 62 项、共享结算 36 项、恢复归属 24 项、会话读取保护 28 项测试及相应静态检查通过。本轮未改 Dart，未重复运行 Flutter 套件。
- 本轮未运行 APK 构建、模拟器或真机测试；Python 夹具与语法验证不能证明实际 Release DEX、模拟器 root 或应用启动通过。actionlint/shellcheck 未安装，未安装或运行。

## 访问限制与剩余 P0

- Git fetch 可读取 main、远程分支及 PR #6/#10 的 head。分支存在不代表 PR 仍开放或 CI 已通过。
- 前轮 `GET /repos/Cold-ice-1/sequetra/pulls?state=open&per_page=100` 在代理 CONNECT 阶段返回 403；本轮仅用 Git 核对远程，main、PR #6/#10 及原开发分支提交未变化，未再次请求 API。无法确认最新 PR/CI 状态，不能据此断言 GitHub Token 缺少权限。
- 2026-10-19 按用户要求完成一次无 Authorization 的最小诊断：`HEAD https://api.github.com/`，沿用现有 HTTPS 代理，结果为 TLS 建立前 CONNECT 403，GitHub HTTP 状态为空。确认此请求被运行环境代理拒绝，未测试 GitHub API 身份验证或权限；未输出代理地址、凭证或响应头，未修改代理、未绕过、未重试，诊断结束。
- 后续优先使用正常工作的 Git fetch/push。相同代理限制不再重复排查；只有环境发生实质变化或用户明确要求时才重新验证。API 无法创建 PR 时提供源分支、目标分支和最终 SHA，交由外部 GitHub 连接处理，不以 API 阻塞为由停止可完成的开发和测试。
- R8/JNI：前轮已核对锁定插件源代码中的 JNI 描述符；现有保留规则范围较宽。取得实际 APK 及 DEX 证据前不要盲目缩小规则，也不要宣称黑屏已彻底修复。
- 候选产物参考：Actions run `39078985226`，Artifact `sequetra-release-diagnostics`。尚未核实其 APK 对应提交、签名、升级兼容性及 DEX 结果；代码有变化时优先复用最新成功 CI。
- Startup Check 的 Release `run-as` 权限缺陷已静态确认并修复，取证错误不再混入 XML 或被吞掉。缺少真实模拟器及最新 CI 日志，不能断言这就是最近失败运行的原因，也不能宣布应用启动通过。
- main 的 CI `contents: read` 和 Release 日志脱敏已随原提交带入本集成分支，并核对与 main 安全补丁一致。PR #6 原分支仍未包含全部 main 安全修改；后续提交整合时必须保留两者。
- 前轮已解决数据安全分支与当前会话修复链的 `FocusRepo.load()` 重叠并通过组合测试；原分支不变。未来 Muse 修改同一区域仍须保留两组保护，禁止强行覆盖。
- 会话队列仅覆盖 `seq.focus.session`，已整合的数据安全队列处理其他键，没有同键队列竞争；共享结算按历史写入→会话清除顺序等待，不构成跨键事务。
- `session` 保留最新操作意图，不能视为磁盘已保存；确认结果必须等待返回的 Future。失败后不回滚旧快照覆盖新操作，也不把 SharedPreferences 的缓存当成磁盘。队列覆盖同一 prefs 实例内的请求，不承诺跨 isolate/多进程顺序。
- 损坏会话读取保护已完成；未新增自动修复、清除或迁移。启动读取失败会沿用既有启动错误页，损坏数据的用户恢复流程仍待设计。已进入底层存储的写入无法撤回，前轮仅阻止尚未执行的排队请求。
- 共享结算和历史成功检查点仅属于同一 `FocusRepo`、同一 session 对象；重新创建仓库实例、显式加载或进程重启不能恢复该检查点。已有恢复入口仅在清除意图仍有效时返回待结算快照，当前 session 继续保持 null，不作为磁盘确认。
- `recordSession` 与 `saveSession(null)` 仍非原子操作：进程在两键写入之间退出仍可能重复结算。历史成功后的清除失败已支持原实例内仅重试清除，页面重新进入也可触发；不承诺跨进程恰好一次。清除完成后休息阶段/周期的持久恢复仍需单独方案。
- 当前 `recordSession` 使用既有临时副本和写入结果检查；前轮已验证历史写入失败重试及真实清除 false/异常后的恢复，本轮未改相关代码。真实设备和存储行为仍未验收；尚未设计持久化事务或崩溃恢复日志。
- 本轮只整合启动验证工具和 CI；主题、业务模块和 UI 实现未修改。Muse 后续修改相同代码时须保留持久化保护；多分支进度文件集成时需合并记录，不能覆盖其他分支的完成状态。
- 主题持久化、数据安全与会话修复已有本地组合证据；最新 Muse CI 及 DEX/取证分支现已整合并通过本地工具测试，远程执行证据仍缺失。异步 dispose 保存不能保证系统强杀时完成；Focus 多键设置也不是原子事务。
- 全新安装、覆盖升级、重启数据恢复、模拟器启动及真机启动均仍需实际验证。

## 下一轮直接继续

1. 先用 Git fetch 核对最新 main、上述分支和 PR refs，读取本文件。相同 CONNECT 403 不再重复探测；CI 状态和日志优先由外部 GitHub 连接提供，不把 Git refs 当成 CI 通过证据。核对远程 `codex/startup-ci-integration`，本轮最终推送结果见任务报告。
2. 优先由外部 GitHub 连接按上述源/目标分支补齐 Draft PR，取得集成提交对应的最新 CI/Startup Check 日志及 Release Artifact，核对 SHA 后复用产物。当前工具增量不匹配现有 CI 的 pull_request 路径过滤，不能假定创建 PR 会自动运行构建；需要外部连接确认或手动运行 CI/Startup Check，禁止触发发布工作流。真实模拟器验证前不宣称启动已通过。
3. DEX/取证与主题集成已完成，不重复开发。若仍无法取得远程证据，下一项可独立检查 Startup Check 断言在缺失/损坏取证时是否可靠失败；先用合成夹具证明问题，再决定最小修复，本轮未展开。跨实例/进程重复结算及损坏数据恢复仍需独立方案，不能以本地单元测试宣称真实 APK 启动或崩溃恢复通过；每轮只处理一个相关模块，不改原分支、不直接合入 main。
4. P0 稳定后才推进四大业务功能、Liquid Glass/主题与图标，再考虑通知、备份和性能。视觉与性能必须在支持的 Android 环境实测，不能以编译成功代替验收。

既有环境可使用 `/workspace/setup-sequetra/activate.sh`（仅在该文件仍存在时）；本轮复用现有 Python/PyYAML/Bash，未修改环境配置或依赖锁文件。旧失败 Release 清理已完成，不重复删除或发布。

额度：当前没有可读取的 Codex 实时额度接口，无法报告剩余百分比；本轮以一个最小修复为界安全收尾，不自动唤醒或启动下一模块。
