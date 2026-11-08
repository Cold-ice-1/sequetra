# Codex 开发进度

更新时间：2026-11-08。当前任务：**五阶段视觉重构；本轮实现番茄钟未确认写入保护与持久化结算检查点，Android 验收仍受阻。** 用户允许设备/KVM/网络受限时推进独立任务，最终设备与视觉验收不可豁免。每轮完成有限模块、测试提交推送、记录后主动停止，不读取或猜测额度。

用户最新交付顺序：Liquid Glass → 性能优化 → 全量自动化 → 独立内部 Beta → 用户 Android 实机验收。既有图标与四模块真机验收继续保留，不能以本地测试代替；用户验收前不得宣布最终完成。每轮仍只完成有限模块、验证、提交推送并停止。

## 本轮：番茄钟两项 P0 数据安全修复

- 基于 `codex/focus-session-external-guard` 的 `d545177091d189c7948a235d88737b992695b9b5` 创建 `codex/focus-session-durable-settlement`；fetch 后 main `4b390ac4c00345172d210e24415215da4f710e48` 是本分支祖先。未重复请求受限 GitHub API；Git refs 不证明 PR 或 CI 状态。
- 未确认会话写入：`lib/data/repos.dart` 追踪同一 preferences 实例内的写入确认状态；写入返回失败或抛错后，首次结算报告错误、保留历史和持久化会话，显式重试先重新确认同一会话再结算。共享缓存的其他仓库也不能把未确认值视为已确认；替换会话及重复失败不会被旧结算覆盖。代码提交 `2245d158ee2f0f71df84051b00fc00ab468b21fd`。
- 持久化检查点：新增私有键 `seq.focus.settlement.v1`，在历史写入前保存经过校验的前后快照与会话归属；成功清除会话且确认历史后才清理检查点。启动时恢复已中断的历史写入，原会话仍存在时由番茄钟页面完成结算；替换意图和确认分开记录。缓存先更新但检查点写入失败时，后续写入先确认原操作；历史发生冲突或新旧会话无法区分时保留数据，其他模块仍可打开，番茄钟提示待恢复。原有会话/历史键和 JSON 结构兼容旧数据，并保留历史中未知字段。代码提交 `78dfa0b522704965419c1b2d2c71f09f1370d7a0`。
- 回归：针对性 Flutter 测试 **169 PASS**；最终全量 Flutter 测试 **551 PASS / 34 SKIP**（默认测试后端不支持相关 Shader）；`flutter analyze --no-pub` **No issues found**。两项原失败探针在最终代码上均通过。覆盖模拟的检查点、历史、会话及清理四阶段中断，每阶段返回失败/抛异常、实际落盘/未落盘；另覆盖重复恢复、恢复期间再中断、同内容替换、替换写入失败、旧历史、损坏/冲突、缓存不确定、双仓库和页面重试。日志在忽略目录 `check_out/focus-durable-settlement/`。
- 限制：以上是模拟持久存储及 Flutter 测试，**不是 Android 设备真实杀进程、重启、覆盖升级或多进程并发验证**。实现依赖单一活动写入者及平台确认的单键写入；不能声称多个进程并发时具有事务锁。少数相同内容替换且写入结果无法确认的情况会安全停在待恢复状态，当前尚无完整的用户恢复入口；不能重置或清除数据绕过。旧版本不理解新检查点，存在中断未恢复时降级的风险；检查点存储与启动开销尚待设备测量。
- 下一轮从本分支优先在可用 Android 环境验证检查点杀进程/重启/升级与歧义恢复；设备仍受阻时按既定顺序推进可独立验证的 Liquid Glass 工作，不跳过最终设备验收。没有构建或交付本轮 APK，S23 Ultra 真机验收仍 **UNVERIFIED**。拟议 PR 源 `codex/focus-session-durable-settlement`，目标 `codex/focus-session-external-guard`。

## 本轮唯一模块：结算期间的外部会话变更保护

- 从 `codex/focus-live-settlement-retry` 的 `517b55bf364a67308c7c4f9c27a95ef352da5756` 创建 `codex/focus-session-external-guard`；fetch 后 main `4b390ac4c00345172d210e24415215da4f710e48` 为本分支祖先。没有重复请求受限 GitHub API，Git refs 不证明 PR/CI 状态。
- 在共用一个 preferences 实例的模拟存储中复现：代码直接替换缓存中的会话，发生在旧结算开始前、历史保存期间或清除排队前的最后时刻时，旧结算可能清除新会话。`lib/data/repos.dart` 等待本仓库排队写入结束，并在记录前、记录后及排队清除实际执行前验证缓存；发现意外变更或无法读取时停止写入，保留原始值和脱敏错误，需显式重新加载。此保护不改变存储键或 JSON 格式。
- 相关 Flutter 回归 **93 PASS**，覆盖直接替换、最后时刻替换、错误脱敏、显式重载、正常排队写入与已有结算重试；`flutter analyze --no-pub` **No issues found**。本轮未重复全量测试。日志位于忽略目录 `check_out/focus-session-external-guard/`；代码提交 `d0d6ca1f498ad345558f086b1e77eaa4dd30b221`。
- 新的模拟缓存优先失败探针确认另一项 **P0 未修复**：会话写入返回失败后缓存已变化，随后结算错误地返回成功并清除原持久化会话（探针预期保留，实际为 null）。该失败探针及日志位于 `check_out/focus-session-external-guard/`，不能当作通过。还需要可靠追踪未确认写入并提供可用的明确重试；仅等待现有写入队列不保证平台写入成功。
- 跨进程中断后重复结算也仍**未修复**。本轮缓存保护只适用于当前 isolate、同一 preferences 实例，不保证其他进程的缓存同步或原子事务。下一轮优先解决未确认会话写入被结算，并继续设计可中断恢复的持久化检查点。Android 设备及 KVM 不可用，真实设备验收 **UNVERIFIED**；本轮未构建或交付 APK。拟议 PR 源 `codex/focus-session-external-guard`，目标 `codex/focus-live-settlement-retry`。

## 本轮唯一模块：运行中结算失败的重试

- 从 `codex/focus-session-observation` 的 `375ca58ee83de6fb3b9c631899cb5a131d35e5bf` 创建 `codex/focus-live-settlement-retry`；fetch 后 main `4b390ac4c00345172d210e24415215da4f710e48` 为本分支祖先。未重复请求受限 GitHub API，Git refs 不证明 PR/CI 状态。
- 真实 Widget 回归复现：正在运行的计时结束后，历史写入或会话清除失败，原页面只报告保存错误，没有可用的原会话重试入口。`lib/pages/focus_page.dart` 在会话仍属当前计时且结算失败时显示已有的重试反馈，复用同一会话及仓库结算状态；重置、其他实例替换会话或延迟失败不会恢复过期重试。重复点击只执行一次有效重试，不更改存储键或 JSON。
- `test/focus_restore_retry_feedback_test.dart` 新增 8 项运行中失败回归，覆盖历史/清除失败、双击、连续失败、替换会话和延迟失败后的重置；修复前两个基础案例失败。相关 Flutter 回归 **88 PASS**，更名后相关页面回归 **28 PASS**，最终 `flutter analyze --no-pub` **No issues found**；本轮未重复全量测试。日志位于忽略目录 `check_out/focus-live-settlement-retry/`，代码提交 `86e2cf6394351758c6939e899f5667560fb0fbaa`。
- 此重试只适用于同一进程中仍然持有的结算状态。跨进程中断后重复结算仍**未修复**；上轮模拟重启的安全探针预期 1 次实际 2 次。现有历史与会话分属两个键，持久化检查点需处理不可区分的相同内容新会话、异常但可能已成功的写入，以及替换/中断时的原子性，不应在未经验证前声称解决。
- 下一轮从本分支继续解决跨进程结算；Android 设备及 KVM 不可用，真实玻璃、性能、启动、重启与升级均 **UNVERIFIED**。本轮未构建或交付 APK。拟议 PR 源 `codex/focus-live-settlement-retry`，目标 `codex/focus-session-observation`。

## 本轮唯一模块：区分会话只读观察与替换

- 从 `codex/focus-settlement-ownership` 的 `c94df30091c8f57eb8e2f8e60d806f5e30c67c7d` 创建 `codex/focus-session-observation`；fetch 后 main `4b390ac4c00345172d210e24415215da4f710e48` 为本分支祖先。Git refs 不证明 PR/CI 状态，未重复请求受限的 GitHub API。
- 复现上轮引入的边界：共享 preferences 的另一仓库只读取同一会话，旧结算也被取消，读取发生于结算前或历史写入期间均可复现。`lib/data/repos.dart` 分别追踪清除重试所需的意图版本和会话内容变更版本；读取相同快照不撤销有效结算，明确保存新会话（即使内容相同）或观察到外部数据变化仍阻止旧结算清除。原存储键和 JSON 格式不变。
- `test/focus_settlement_test.dart` 新增读取时序、外部替换和相同内容显式保存回归；修复前两个只读用例失败。相关 Flutter 回归 **80 PASS**，`flutter analyze --no-pub` **No issues found**；未重复全量测试。日志位于忽略目录 `check_out/focus-session-observation/`，代码提交 `9e2733cfc171c66d54155e1df0e93f24e8a19976`。
- 此修复只覆盖同一 isolate 和同一 preferences 实例；跨进程中断重复结算依然**未修复**，上轮模拟存储重启探针依旧是安全期望 FAIL（1 次变 2 次），不得将本轮结果视为恢复方案。下一轮从本分支继续处理兼容旧数据的持久化检查点，明确处理相同会话内容、部分写入和写入结果不确定，避免覆盖新会话或用户数据。
- 无 Android 设备及 KVM；真实玻璃、性能、启动、重启与升级均 **UNVERIFIED**。本轮未构建或交付 APK。拟议 PR 源 `codex/focus-session-observation`，目标 `codex/focus-settlement-ownership`。

## 本轮唯一模块：旧结算不能清除替换会话

- 从 `codex/focus-restore-retry-feedback` 的 `e2034c26a65c809adde4c7228a75fce3637500f3` 创建 `codex/focus-settlement-ownership`；fetch 后 main `4b390ac4c00345172d210e24415215da4f710e48` 为本分支祖先。没有重复访问受限的 GitHub API，Git refs 不证明 PR/CI 状态。
- 使用共用同一个 preferences 实例的两个仓库复现：结算前或历史写入等待期间，另一个仓库替换会话；修复前旧结算仍返回成功并清除替换后的会话。`lib/data/repos.dart` 在正常结算的历史写入前及清除前使用已有共享版本归属检查；只对当前会话进行结算或清除，不更改存储键、JSON 格式或迁移用户数据。历史写入已经开始时，原会话的已完成记录仍会保留。
- `test/focus_settlement_test.dart` 新增结算前替换、结算期间替换和休息阶段替换的回归；修复前两个专注案例均失败。相关 Flutter 回归 **76 PASS**，`flutter analyze --no-pub` **No issues found**；本轮未重复全量测试。代码提交 `df3881d67c889cc0db50ebbb6e3ccaf1fb8ae57b`。
- 使用独立的缓存/模拟持久存储实例验证重启情景：历史成功写入、会话清除失败后，重新创建仓库并结算，原本 1 条被计为 2 条；安全期望的探针 **FAIL（预期 1，实际 2）**。探针和日志位于忽略目录 `check_out/focus-settlement-ownership/`，不是实际 OS 进程或 Android 设备测试。跨进程持久化检查点、并行多进程与平台写入结果不确定时的安全处理仍**未修复**。
- 下一轮继续基于本分支设计可中断恢复方案，保持旧数据兼容，并覆盖每个写入中断点、替换会话和失败但可能已持久化等情况；不可依赖现有内存锁证明跨进程安全。Android 设备及 KVM 不可用，真实玻璃、性能、启动、重启和升级验收均 **UNVERIFIED**；本轮没有构建或交付 APK。拟议 PR 源 `codex/focus-settlement-ownership`，目标 `codex/focus-restore-retry-feedback`。

## 本轮唯一模块：番茄钟恢复失败的重试反馈

- 基于 `codex/focus-history-shared-state` 的 `b99ea5b7b15744733858e63a39656c4a1b3eb41f` 创建 `codex/focus-restore-retry-feedback`；最新已获取 main `4b390ac4c00345172d210e24415215da4f710e48` 为当前分支祖先。Git refs 不证明 PR/CI 状态，未重复访问已受限的 GitHub API。
- 恢复过期计时的历史写入或会话清除失败后，页面现在显示失败提示和重试按钮；重复点击不会启动重复重试。重置或切换会话会撤销旧重试，同一 preferences 实例的另一个仓库替换会话后，旧页面会提示重新打开，避免旧重试清除新会话。保留原存储键和 JSON 格式。
- `test/focus_restore_retry_feedback_test.dart` **8 PASS**，覆盖历史/清除写失败、重复失败、双击、重置及另一仓库替换会话；相关回归 **69 PASS**，`flutter analyze --no-pub` **No issues found**；最终代码全量 Flutter 测试 **458 PASS / 34 SKIP**，跳过项为默认测试后端不支持 Shader ImageFilter。日志在忽略目录 `check_out/focus-restore-retry/`；代码提交 `6d5f66bf456d9bfb0e02ca9d706d83f9c6ad5c8b`。
- 保护和测试仅限当前进程内；历史与会话仍分属两个存储键，进程在历史写入和清除之间终止时可能重复结算，**未修复**。运行环境没有 Android 设备或 KVM；真实 Android 视觉、启动、性能、数据重启及升级均 **UNVERIFIED**。没有构建或交付本轮 APK。
- 下一轮从本分支继续，优先设计和验证兼容旧数据、可中断恢复的持久化结算方案，明确处理写入结果不确定与其他实例替换会话；不能清空数据或将同进程测试当成跨进程证明。设备可用时继续真实 Liquid Glass/性能验收。拟议 PR 源 `codex/focus-restore-retry-feedback`，目标 `codex/focus-history-shared-state`。

## 五阶段状态与本轮起点

| 阶段 | 状态 | 下一项验收 |
| --- | --- | --- |
| 1 启动图标 | 代码、Release 构建、DEX/JNI 和 APK 图标资源 PASS；整体未完成 | Android 启动器普通/主题图标与系统遮罩真实截图 |
| 2 四模块与主题中心 UI | IN_PROGRESS：已有布局、表单/详情、编辑/删除及主题保存反馈回归；视觉待验收 | Android 实际视觉验收（阻断保留，不能用 Widget 测试替代） |
| 3 Dock、手势与动画 | IN_PROGRESS：松手命中、滚动归属、回弹中断、快速切页、模式切换同步、局部状态、父级确认衔接和快速滑动回弹中心边界 Widget 回归完成 | 端点缩放/回弹边缘、折射背景覆盖、导航语义及底部系统安全区域已做 Widget 回归；其他页面初始化影响及真实触摸与交互录屏 |
| 4 Liquid Glass | IN_PROGRESS：边缘折射/高光、镜片等级及实时更新回归通过；实际镜片和表面接入窗口/离屏输入坐标；Ultra Dock 背景细节、移动及圆角归一化回归通过；对照卡拖动边界及背景纹理已完成无头回归 | Android Impeller 背景采样、纹理折射截图/位置变化录屏、降级与性能验证 |
| 5 性能、全局回归与 Beta | IN_PROGRESS：帧统计与 main Actions 维护更新已整合；番茄钟两项 P0 已有模拟故障回归，真实设备数据验证未开始 | 实测性能、Release/JNI、数据与真机体验；用户反馈前不得宣布正式完成 |

## 本轮唯一模块：同一存储实例的专注历史并发保护

- 从 `codex/visual-main-maintenance-sync` 的 `f82cdfd15f302f74b108d53d0c769ef4611e05f7` 创建 `codex/focus-history-shared-state`。Fetch 后 main 为 `4b390ac4c00345172d210e24415215da4f710e48`，当前分支继承 PR #21/#22 的 Actions 维护更新。Git refs 不证明 PR/CI 状态，未重复受限 GitHub API 请求。
- 复现 `FocusRepo` 共用同一 `SharedPreferences` 时各自持有旧历史快照：两次并发记录原本应为 2 次、40 分钟，修复前落盘只有 1 次。缓存先更新而平台尚未确认或写入失败时，新仓库原来也可能把未确认值当作有效历史。
- `lib/data/repos.dart` 为同一 preferences 实例共享最近确认的历史快照及可见状态，记录在既有队列中以确认快照为基准；写入进行中或失败后的不确定缓存不能被当作已确认数据。检测到外部变化或损坏时阻止覆盖，并使此前排队请求失效；明确恢复后可重新加载。共享通知只在有监听者时订阅，处理监听者移除及仓库销毁；平台错误只暴露类型和存储键。没有更改存储键、历史 JSON 结构或现有用户数据。
- `test/focus_history_shared_state_test.dart` **18 PASS**，覆盖真实 SharedPreferences 接口的模拟存储与缓存优先失败、两仓库并发、失败后队列、外部损坏、未确认写入、恢复、通知与销毁。全量默认后端 Flutter 测试 **450 PASS / 34 SKIP（默认后端不支持 Shader ImageFilter）**；`flutter analyze --no-pub` **No issues found**。日志位于忽略目录 `check_out/focus-history-shared-state/`；代码提交 `ac5868d0530861eb6689262a174d327d3c24acd2`。
- 此保护仅协调**同一 isolate 内共用同一 preferences 实例**的仓库。它不提供跨 isolate/同时多进程的事务；写入失败但平台实际持久化的模糊结果仍需设备验证。历史与会话仍是两个键，进程恰在两次写入之间终止时的重复结算风险**未修复**。真实 Android 数据、重启、升级和玻璃/性能均 **UNVERIFIED**，本轮未构建或交付 APK。
- 下一轮先核对远程与设备；继续处理跨进程结算前，先验证可兼容旧会话与历史的持久化检查点及中断恢复方案，不能重置或覆盖用户数据。内部 Beta 仍须完成自动化、构建与用户真机验收。拟议 PR 源 `codex/focus-history-shared-state`，目标 `codex/visual-main-maintenance-sync`。

## 前轮模块：视觉开发链整合 main 的 Actions 维护更新

- 从 `codex/glass-proof-texture` 的 `8e0108445d9512dd2adde1babb7f217f8542d428` 创建 `codex/visual-main-maintenance-sync`，将最新 main `4b390ac4c00345172d210e24415215da4f710e48` 合入该独立分支，合并提交 `05675343ad6c12342a245a17d0cf5f743e7c6e4c`。两父提交关系已核对，未修改 main 或自动合并 PR。
- 继承 main 中 PR #21/#22 的短保留期和手动上传条件。无文本冲突，但发现视觉链额外的 Release 诊断附件仍会在普通 CI 上传，原 Debug 通配符也会包含 Release APK；`ci.yml` 现将 Release 诊断上传限定为手动运行并保留 3 天，Debug 附件只包含 `app-debug.apk`。普通 CI 的 Release 构建和 DEX/JNI 检查继续执行；Startup 证据保留 7 天。`docs/actions-storage-maintenance.md` 追加集成后的实际策略，原维护记录保留。
- 本地 YAML 解析及策略断言通过：普通 push/PR 的构建作业不上传 APK，手动上传保留 3 天，巡演保留 3 天，Startup 证据保留 7 天，CI/Startup 仍为 `contents: read`；相关 3 个工作流全部 `run` 段的 Bash 语法检查通过，Release 工作流相对原视觉链无变化。Startup、DEX、偏好采集与 Shell 回归 **21 PASS**；本轮未改变 Dart/Shader，未重复 Flutter 测试。代码提交 `2b4b07411e7d2ecf32a666ea06b5f520154a564a`。
- 没有触发 GitHub Actions，Git refs 不能证明当前 PR/CI 状态；未重复受限 GitHub API。无 `/dev/kvm`、ADB 设备及 `/dev/dri` render 节点：Android 真机玻璃、性能、启动、图标、数据保存与升级均 **UNVERIFIED**。未创建 Release、构建或交付本轮 APK；番茄钟跨进程结算风险仍未解决。
- 下一轮先核对远程和设备；优先实际 Android 玻璃及性能验证。设备仍受阻时优先处理已有证据的 P0 数据安全问题，尤其是跨进程重复结算，需先验证兼容性和中断恢复，不能重置用户数据。最终内部 Beta 须完成构建、自动化并等待用户手机验收。拟议 PR 源 `codex/visual-main-maintenance-sync`，目标 `codex/glass-proof-texture`；该 PR 会包含 main 维护提交的合并关系。

## 前轮模块：玻璃对照卡背景纹理

- 从 `codex/glass-proof-drag-bounds` 的 `bbde70ac110246d73da5c7b985ad08c39fe5cdd0` 创建 `codex/glass-proof-texture`。Fetch 后 main 为 `4b390ac4c00345172d210e24415215da4f710e48`；PR #21/#22 的 Actions 存储保留期和按需 APK 上传仍须在候选集成时保留。Git refs 不证明 PR/CI 状态，未重复受限 API 请求。
- `lib/pages/theme_center.dart` 在现有渐变上的药丸区域添加静态细斜线和柔和阴影，作为可观察的折射纹理；不增加 BackdropFilter，不遮挡标题说明或拦截手势，保留原玻璃和拖动实现。真实设备的观感及绘制成本仍需测量。
- 在无头 Impeller 的真实 `ThemeCenterPage` 进行同位置对照：临时将 Shader 折射位移设为零，纹理加入前后比较镜片区域平均 RGB 差由约 **1.14** 增至 **5.53** 色阶；临时 Shader 已恢复且未提交。这是合成渲染结果，不是真机截图或视觉验收。
- `test/glass_proof_texture_test.dart` 使用实际设置页，覆盖 1×/2× 和可用 Shader/不支持 Shader 的降级路径，验证背景包含清晰边缘、玻璃拖动时纹理静止且降级有诊断。移除纹理时 **2 FAIL**，恢复后 **2 PASS**；设置、主题、Dock 和玻璃默认后端回归 **46 PASS**，无头 Impeller 相关回归 **45 PASS**；`flutter analyze --no-pub` **No issues found**。日志在忽略目录 `check_out/glass-proof-texture/`；代码提交 `03be42fd8361c01d1c8817e3aead71b81c1b8722`。
- 无 `/dev/kvm`、ADB 设备及 `/dev/dri` render 节点，Android 实际折射、触摸、GLES、性能、启动、图标和数据升级均 **UNVERIFIED**；未构建或交付本轮 Beta APK，番茄钟跨进程结算风险仍未解决。
- 下一轮先核对远程与设备；优先 Android 真机或可运行模拟器验证纹理折射、触摸和性能。环境仍受阻时，选择有证据的独立问题；最终 Beta 集成须保留 main 的 PR #21/#22 并完成构建与自动化，等待用户手机验收。拟议 PR 源 `codex/glass-proof-texture`，目标 `codex/glass-proof-drag-bounds`。

## 前轮模块：玻璃对照卡拖动边界

- 从 `codex/frame-budget-90hz` 的 `d9eafb633eaacc2333e9985bc1b2a3b521e4657f` 创建 `codex/glass-proof-drag-bounds`。Fetch 后 main 为 `4b390ac4c00345172d210e24415215da4f710e48`；PR #21/#22 的 Actions 存储保留期与按需 APK 上传仍需在候选集成时保留。Git refs 不证明 PR/CI 状态，未重复受限 API 请求。
- 在真实 `ThemeCenterPage` Widget 中复现：320 逻辑像素视口下，原固定 190px 拖动上限使 Ultra 药丸右边超出卡片约 **44px**，也超出预留右边距约 **60px**；宽屏拖动后切到窄屏同样复现。测试明确确认药丸实际发生拖动，避免无效手势造成假通过。
- `lib/pages/theme_center.dart` 按实时卡片宽度限制水平位置，并在缩窄时限制显示位置；可拖药丸绘制在标准对照之上，重叠后仍可拖回。连续指针事件在同一帧内按状态累计，纵向手势仍能滚动设置页；不修改 Shader、Dock、主题设置或数据。
- `test/theme_center_layout_test.dart` 新增 **2 PASS**，覆盖窄屏、宽转窄、正反拖动、同帧事件及纵向滚动；临时复用旧式捕获位置更新时同帧测试 **2 FAIL**，已恢复实现。设置、主题、Dock 和玻璃默认后端回归 **44 PASS**，无头 Impeller 相关回归 **43 PASS**；`flutter analyze --no-pub` **No issues found**。日志在忽略目录 `check_out/glass-proof-drag-bounds/`；代码提交 `5f08a5438d33d6e21d28b296ed3011fafd0938f7`。
- 对照卡目前背景主要是平滑渐变和卡片外文本，缺少能清楚显示折射位移的纹理；本轮没有声称其视觉效果通过。无 `/dev/kvm`、ADB 设备及 `/dev/dri` render 节点，Android 实际折射、触摸、性能、启动、图标和数据升级均 **UNVERIFIED**；未生成 Beta APK，番茄钟跨进程结算风险仍未解决。
- 下一轮先核对设备与远程；优先实际 Android 玻璃与性能验证。设备仍受阻时，可针对对照卡背景缺少明显纹理进行单独的像素验证与最小改进；不能用无头截图代替用户设备验收。最终 Beta 须整合 main 的 PR #21/#22 并完成构建和自动化。拟议 PR 源 `codex/glass-proof-drag-bounds`，目标 `codex/frame-budget-90hz`。

## 前轮模块：90Hz 帧预算与无样本诊断

- 从 `codex/frame-stat-freshness` 的 `c11565ee700784b1101a19c16d68b85ab739e748` 创建 `codex/frame-budget-90hz`。Fetch 后 main 为 `4b390ac4c00345172d210e24415215da4f710e48`；后续内部 Beta 集成仍须保留 main 中 PR #21/#22 的 Actions 保留期及按需 APK 上传配置。Git refs 不证明 PR/CI 状态，未重复受限 GitHub API 请求。
- `lib/perf/frame_stats.dart` 增加 90Hz 对应的 11.1ms 总耗时阈值占比，沿用原有 60Hz 的 16.7ms、120Hz 的 8.3ms 四舍五入阈值；`lib/pages/theme_center.dart` 显示 90Hz 对照、无样本时显示“暂无样本”，并说明总耗时阈值占比不等于实际掉帧率。`integration_test/lab_tour_test.dart` 输出 90Hz 数值且无样本时标记 `no_samples`，不把零值当测量。
- `test/frame_stats_test.dart` 用构造的 `FrameTiming` 覆盖三个阈值边界及重置；`test/theme_center_layout_test.dart` 覆盖小屏可达、无样本、输入后 90Hz 数据与重置。主题、持久化、应用、Dock 及玻璃相关回归共 **38 PASS**；`flutter analyze --no-pub` **No issues found**。这些是合成帧数据，集成巡检未在设备执行，不是设备性能报告。日志在忽略目录 `check_out/frame-budget-90hz/`；代码提交 `6ae7dd382055737d5777becaf4960fb6f3b6f69c`。
- 无 `/dev/kvm`、ADB 设备及 `/dev/dri` render 节点；真实 Android 玻璃视觉、触摸、帧耗时、GLES、启动、图标与数据升级均 **UNVERIFIED**。未构建或交付本轮 APK；番茄钟跨进程结算风险仍未解决，不宣布 Beta 完成。
- 下一轮先核对远程和设备；优先真机验证 Liquid Glass 与性能，条件仍受阻时选择有证据的独立问题。最终候选需整合 main 的 PR #21/#22、完成构建及自动化并等待用户实机验收。拟议 PR 源 `codex/frame-budget-90hz`，目标 `codex/frame-stat-freshness`。

## 前轮模块：帧统计读取与通知新鲜度

- 从 `codex/glass-clamped-radius` 的 `5d0eb99b9f85befe524af4ea6812cbbad250e555` 创建 `codex/frame-stat-freshness`。Fetch 后 main 仍为 `4b390ac4c00345172d210e24415215da4f710e48`；PR #21/#22 的 Actions 优化仍须在 Beta 集成时保留。Git refs 不能证明 PR/CI 状态，未重复请求受限 GitHub API。
- 在 `test/frame_stats_test.dart` 中构造 Flutter `FrameTiming` 批次：修复前连续输入 10ms、40ms 时，样本数为 2 但最差帧仍是 10ms；重置后若处于节流窗口，首批统计也可能保持 0。这是统计逻辑复现，不是设备性能测量。
- `lib/perf/frame_stats.dart` 将聚合结果改为读取时按需更新；通知仍以约 500ms 合并，并在最后一批后补发通知以刷新界面。没有监听者时不创建通知计时器；重置会清除待发通知和数据。保留 600 帧窗口、百分位与现有预算定义，不宣称 FPS 或性能达标。
- 新增回归 **5 PASS**：连续批次、最终通知、重置取消、600 帧窗口及实际 Widget 更新；主题中心、应用、Dock 和玻璃相关回归 **40 PASS**；`flutter analyze --no-pub` **No issues found**。日志在忽略目录 `check_out/frame-stat-freshness/`，代码提交 `3d3d2805c8854a7683f25d1cb1093dccf12da1cb`。
- 无 `/dev/kvm`、ADB 设备及 `/dev/dri` render 节点：真实 Android 折射、触摸、GLES、性能、启动、图标和数据升级均 **UNVERIFIED**。此修复只保证所测统计逻辑反映输入，不是设备性能优化或帧率证明。没有生成 Beta APK；跨进程番茄钟结算风险仍未解决。
- 下一轮先核对远程与设备，优先 Android 真实玻璃与性能验证；仍受阻时选择有证据的独立问题。最终候选分支需整合 main 的 PR #21/#22、通过构建及自动化，并等待用户真机验收。拟议 PR 源 `codex/frame-stat-freshness`，目标 `codex/glass-clamped-radius`。

## 前轮模块：玻璃 Shader 圆角归一化

- 从 `codex/dock-visible-refraction` 的 `cdf0e035abb539f46b8807e623091bb8b096d0db` 创建 `codex/glass-clamped-radius`。Fetch 后 main 仍为 `4b390ac4c00345172d210e24415215da4f710e48`；main 的 PR #21/#22 Actions 保留期和按需 APK 上传配置仍待 Beta 集成，不能覆盖。Git refs 不能确认 PR/CI 状态，未重复受限 API 请求。
- `test/glass_corner_radius_test.dart` 使用真实无头 Impeller 镜片/玻璃面、纹理背景和完整窗口截图，比较过大圆形半径与 Flutter 归一化后等效圆角：修复前窄/矮组件在 1×/2× 的 8 项对照均失败，平均 RGB 差约 47–90。与轮廓大小不同的普通半径另做对照，避免把所有半径都固定成同一个值。
- `lib/ui/liquid_glass.dart` 根据实际组件尺寸调用 Flutter `RRect.scaleRadii()`，将归一化后的半径传给镜片和玻璃面 Shader，使现有圆形圆角的 SDF 与裁切一致；保留其余渲染及降级逻辑。当前应用调用均使用圆形统一圆角；Shader 仍只有一个半径，对各角或椭圆半径不同的形状不保证精确匹配。
- 新增像素测试 **12 PASS**（8 项等效轮廓、4 项有效半径变化）；无头 Impeller 玻璃/Dock 相关回归 **61 PASS**；默认后端相关回归 **14 PASS / 2 SKIP**（Shader ImageFilter 不受支持）；`flutter analyze --no-pub` **No issues found**。上一轮全量为 421 PASS / 22 SKIP，本轮没有重复全量。日志在忽略目录 `check_out/glass-clamped-radius/`；代码提交 `adc0d804c7b3090ec0c04c3e727f6163c99c5c3c`。
- 无 `/dev/kvm`、ADB 设备及 `/dev/dri` render 节点：真实 Android 玻璃视觉、触摸、GLES 方向、性能、启动和数据升级均 **UNVERIFIED**。没有构建或交付本轮 APK；番茄钟跨进程结算风险仍未解决，不宣布 Beta 完成。
- 下一轮先核对远程和设备；优先真实 Android 测试 Dock 纹理折射与性能，条件仍受阻时选择有证据的独立玻璃问题。最终内部 Beta 需安全整合 main 的 PR #21/#22、完成全量自动化并等待用户真机验收。拟议 PR 源 `codex/glass-clamped-radius`，目标 `codex/dock-visible-refraction`。

## 前轮模块：Ultra Dock 背景纹理可辨识度

- 从 `codex/glass-subpass-toggle` 的 `e9f3a2367ee810e33b4a1535601b72c3896fd135` 创建 `codex/dock-visible-refraction`。Fetch 后 main 为 `4b390ac4c00345172d210e24415215da4f710e48`；PR #21/#22 已进入 main，其 CI 存储保留期与按需 APK 上传尚未进入视觉链，后续独立 Beta 集成必须保留。Git refs 不代表 PR/CI 当前状态，未重复受限 API 请求。
- 无头 Impeller 中用真实 NavigationDock、12 逻辑像素高对比条纹及同亮度纯色对照：原有 18 模糊下，实际镜片内纹理/纯色平均 RGB 差在 1×/2× 分别约 **0.80/0.87**；实际 Dock 的背景纹理被大幅抹平。临时将 Shader 位移设为 0 做条纹及纯色四组对照，恢复原文件后未提交实验 Shader；背景相关折射响应平均差约 **0.76** 色阶。这是合成场景测量，不是真机可见性或性能证明。
- `lib/ui/liquid_glass.dart` 增加默认值 18 的可配置标准/降级模糊；`lib/ui/navigation_dock.dart` 仅对浮动 Ultra Dock 背景使用 6 的模糊，保留原 Shader、交互、普通标准模式和降级路径。调整后相同条件下条纹/纯色差约 **8.71–11.05**，受控折射响应约 **7.88**；不同纹理、设备与主题的实际观感待验收。无 Shader 时仍回退到模糊，并在诊断中标记；Ultra Dock 回退的背景模糊亦为 6，实际可读性待设备确认。
- `test/dock_background_visibility_test.dart` 覆盖真实 Dock、纹理和纯色对照、1×/2×、两个选中位置及普通/Ultra 切换；新测试在旧参数下 **2 FAIL**，新参数下 **3 PASS**。全量默认后端 Flutter 测试 **421 PASS / 22 SKIP（默认后端不支持 Shader ImageFilter）**；无头 Impeller 玻璃/Dock 针对性回归 **49 PASS**；`flutter analyze --no-pub` **No issues found**。测试集有重叠，日志位于忽略目录 `check_out/dock-visible-refraction/`；代码提交 `d141d368e60058ab689d4a54dc2cd57824f76404`。
- 无 `/dev/kvm`、ADB 设备及 `/dev/dri` render 节点；前期软件模拟器已尝试约 365 秒仍未完成引导，设备条件未改变，本轮不重复。Android 实际折射、动态触摸、GLES 方向、启动、图标、性能、数据及升级均 **UNVERIFIED**；未生成或交付本轮 APK，番茄钟跨进程结算风险仍未解决。
- 下一轮优先在可用 Android 环境验证真实 Dock 纹理折射、不同主题、手势及性能；无设备时选择确有证据的独立玻璃问题或可测性能改进，不以合成结果代替用户视觉验收。后续 Beta 须从本链整合 main 的 PR #21/#22，不覆盖安全/数据修复；完成构建和自动化后交付私有内部测试 APK，等待用户验收。拟议 PR 源 `codex/dock-visible-refraction`，目标 `codex/glass-subpass-toggle`。

## 前轮模块：玻璃父级图层动态变化回归

- 从 `codex/dock-system-inset` 的 `52ba85f776b83663630c9bc6b7f5acf0dc732a84` 创建 `codex/glass-subpass-toggle`。Fetch 后 main 为 `4b390ac4c00345172d210e24415215da4f710e48`；main 的 Actions 保留期及按需 APK 上传变更仍待后续集成。Git refs 不能确认 PR/CI 状态，未重复受限 API 请求。
- `test/glass_coordinate_context_test.dart` 在真实无头 Impeller BackdropFilter 下增加 4 个测试：对 1×/2×、保留镜片子层反复开关父级 `ImageFiltered`，与分别独立挂载的开/关参照比较首帧；先核实滤镜确实改变背景。另检查 `Opacity(.8)` 父层中镜片平移前后的周期纹理像素一致，并检查原背景确实重复。
- 四项新增回归 **4 PASS**：滤镜开关在测试区域的平均 RGB 差为 0；透明度图层移动测试最大平均 RGB 差约 0.009。指定测试场景未复现错位，因此本轮未修改生产渲染代码。这些结果只覆盖合成纹理与所测图层，不能证明其他混合层或设备表现。
- 无头 Impeller 玻璃坐标、滤镜、Shader、生命周期和 Dock 背景相关回归 **40 PASS**；`flutter analyze --no-pub` **No issues found**。日志在忽略目录 `check_out/glass-subpass-toggle/`；测试提交 `80fae4d13d83fdf0334f1224a8033742c1e860fb`。
- 无 `/dev/kvm`、ADB 设备及 `/dev/dri` render 节点：Android 系统导航栏、软键盘、真实触摸、TalkBack、液态折射视觉、性能及 Release 启动均 **UNVERIFIED**。阶段一/二设备验收、阶段四/五和番茄钟跨进程结算风险保留，不交付最终 Beta。
- 下一轮先核对远程与设备；优先真实 Android 上验证 Dock、Liquid Glass 动态效果及性能。环境仍受阻时选择一个已有证据、可独立修复的问题，不重复本轮图层测试。拟议 PR 源 `codex/glass-subpass-toggle`，目标 `codex/dock-system-inset`，外部连接先确认是否已有 PR。

## 前轮模块：固定 Dock 底部安全区域

- 从 `codex/dock-glass-semantics` 的 `ca71ef52030e0acde512d6a72cd20b05442cdbb8` 创建 `codex/dock-system-inset`。Fetch 后 main 为 `4b390ac4c00345172d210e24415215da4f710e48`；Actions 保留期和按需 APK 上传的 main 新变更仍需后续集成保留。Git refs 不能确认 PR/CI 状态，未重复请求受限 GitHub API。
- `test/shell_dock_safe_area_test.dart` 使用真实 `XushiLabApp` 和 24 逻辑像素的模拟系统底部内边距：修复前浮动模式在安全区域上方，固定模式的底边位于屏幕底部、与该区域重叠 24 逻辑像素，1×/3× 均复现。此结果是 Widget 布局证据，不是真机截图。
- `lib/shell.dart` 对固定 Dock 增加仅底部生效的 `SafeArea`，由系统 padding 决定预留空间；浮动模式及主题、手势和玻璃代码不变。模拟内边距在 24、0、48 之间变化时，测试核对两种 Dock 的位置、切页与选择状态；软键盘实际行为未在本轮证明。
- 新增安全区域回归 **4 PASS**；Dock、切页、快速添加及应用相关回归 **96 PASS**；`flutter analyze --no-pub` **No issues found**。日志在忽略目录 `check_out/dock-system-inset/`，代码提交 `9eef4367b90a2fb5c300ded296e1721481a7e020`。
- 无 `/dev/kvm`、ADB 设备及 `/dev/dri` render 节点：Android 系统导航栏、软键盘、真实触摸、TalkBack、折射视觉和性能、Release 启动均 **UNVERIFIED**。阶段一/二设备验收、阶段四/五及番茄钟跨进程结算风险保留，不交付最终 Beta。
- 下一轮先核对设备和远程，优先真实 Android 验证 Dock 安全区域、Liquid Glass 和性能；若仍受阻则选择一个可独立验证的现存问题。拟议 PR 源 `codex/dock-system-inset`，目标 `codex/dock-glass-semantics`，外部连接先确认是否已有 PR。

## 前轮模块：Dock 导航无障碍语义

- 从 `codex/dock-glass-backdrop-coverage` 的 `cf7818f9926573a25d41875037d87c2327da561f` 创建 `codex/dock-glass-semantics`。Fetch 后 main 仍为 `4b390ac4c00345172d210e24415215da4f710e48`；main 新增的 Actions 保留期及按需 APK 上传配置仍须后续集成保留。Git refs 不能证明 PR/CI 状态，未重复请求受限 GitHub API。
- 测试语义树复现两个问题：导航 `Semantics` 的标签与内部文本合并为重复标签；standard/ultra 玻璃模式下，作为折射纹理的图标副本还会暴露一个无点击动作的额外导航节点。实际 TalkBack 朗读效果尚未设备验证。
- `lib/ui/navigation_dock.dart` 对纯折射图标副本排除语义，并让前景导航项只使用明确标签，保留 button、selected 和 tap；不改变视觉、触摸或折射渲染。`test/dock_glass_semantics_test.dart` 覆盖 none/standard/ultra 与浮动/平面共 6 种组合，检查每个标签只出现一次、选中状态和语义点击，且在拖动及取消期间不产生重复节点。
- 新增语义测试 **6 PASS**；常规 Dock、手势及玻璃相关回归 **75 PASS**；无头 Impeller 语义、背景覆盖、端点和玻璃坐标/滤镜回归 **39 PASS**；`flutter analyze --no-pub` **No issues found**。两组测试有重叠，日志在忽略目录 `check_out/dock-glass-semantics/`。代码提交 `41e28fc9f6bb327c35ba91886ef11cd5a2f17bc3`。
- 无 `/dev/kvm`、ADB 设备及 `/dev/dri` render 节点：Android TalkBack、真实触摸、折射视觉和性能、Release 启动均 **UNVERIFIED**。阶段一/二设备验收、阶段四/五及番茄钟跨进程结算风险仍保留，不交付最终 Beta。
- 下一轮先核对设备和远程；优先真实 Android 验收 Dock、Liquid Glass 和性能，若仍受阻则选择一个可独立验证的现存问题。拟议 PR 源 `codex/dock-glass-semantics`，目标 `codex/dock-glass-backdrop-coverage`，外部连接先核对是否已有 PR。

## 前轮模块：Dock 折射背景覆盖

- 从 `codex/dock-lens-edge-fit` 的 `07433b353323af0806d08f9924a18f3da63a6386` 创建 `codex/dock-glass-backdrop-coverage`。Fetch 后 main 仍为 `4b390ac4c00345172d210e24415215da4f710e48`；其 Actions 保留期和按需 APK 上传变更仍待后续集成保留。Git refs 不能证明 PR/CI 状态，未重复受限 API 请求。
- `test/dock_glass_backdrop_coverage_test.dart` 使用真实 Dock Widget 核对背景源和缩放后镜片：修复前中心项按压时背景源相对镜片每侧短约 2.25 逻辑像素；快速回弹首帧一侧短约 8.1。几何不足意味着边缘无法采样被裁掉的图标背景，但尚无真实设备像素证据证明用户必然看见断层。
- `lib/ui/navigation_dock.dart` 使用镜片缩放后与原有尺寸的较大范围作为折射图标背景裁切区，并调整源行平移保持与 Dock 原坐标对齐；不改变命中、动画、Shader 或业务。`test/dock_lens_edge_fit_test.dart` 补充首帧 pump，确保上轮端点与单项测试确实推进到按压动画，而不只验证动画启动前的状态。
- 新增测试 **8 PASS**：standard/ultra、浮动/平面、DPR 1/3 的按压、拖动和 30 帧回弹，验证裁切区包含镜片且原图标行保持对齐；已修正的端点测试 **9 PASS**。常规 Dock、手势及玻璃相关回归 **69 PASS**；无头 Impeller 中新测试、端点和玻璃坐标/滤镜回归 **33 PASS**；`flutter analyze --no-pub` **No issues found**。测试集有重叠，日志在忽略目录 `check_out/dock-glass-backdrop-coverage/`。代码提交 `da5d482d08df78af58d07cae85595225a682e06f`。
- 无 `/dev/kvm`、ADB 设备及 `/dev/dri` render 节点：Android 实际折射、抗锯齿、触摸手感、性能、Release 启动仍 **UNVERIFIED**。本轮验证源层几何，不将其视为真实像素或视觉验收；阶段一/二设备验收、阶段四/五和番茄钟跨进程结算风险仍保留，不交付最终 Beta。
- 下一轮先核对设备及远程，优先真实 Android 的 Dock/Liquid Glass 动态效果和性能；若仍受阻，选择可独立验证的现存问题。拟议 PR 源 `codex/dock-glass-backdrop-coverage`，目标 `codex/dock-lens-edge-fit`，外部连接先核对是否已有 PR。

## 前轮模块：Dock 镜片端点回弹边缘

- 从 `codex/visual-glass-runtime-geometry` 的 `cb81d5f8734f329c8cc1e31542d7c927bc71147e` 创建 `codex/dock-lens-edge-fit`。Fetch 发现 main 已更新为 `4b390ac4c00345172d210e24415215da4f710e48`，合入 PR #21/#22 的 Actions 保留期和手动触发时 APK 上传配置；本分支未包含 main 新提交。未来集成须保留 `.github/workflows/ci.yml`、`startup-check.yml` 和 `docs/actions-storage-maintenance.md` 的新变更，不覆盖已有隐私防护。Git refs 不能确认当前 PR/CI 状态；未重复受限 GitHub API 请求。
- `test/dock_lens_edge_fit_test.dart` 在真实 Dock Widget 模拟 400 宽、8ms 快速左右滑动；修复前平面/浮动四个场景均越界，最先观察到回弹帧左侧约 5.77、右侧约 3.10 逻辑像素超出矩形容器。浮动圆角轮廓还有裁切风险，不能仅凭指示器中心在范围内断言整个形状可见。这是 Widget 几何数据，不是真机截图。
- `lib/ui/navigation_dock.dart` 根据端点可用空间限制镜片横向拉伸，浮动容器保留 5 逻辑像素边距，并在弹簧越界时限制显示位置；触摸位置、命中和弹簧本身不变。边缘按压横向放大受到限制，纵向反馈保留；真实手感待设备验收。单项宽 Dock 的缩放也受边界约束。
- 新增回归 **9 PASS**：左右、浮动/平面、宽 240/400、DPR 1/3 的按压、拖动和 40 个回弹帧；采样比较浮动圆角及镜片轮廓，并核对端点指针位置和选中项；另覆盖单项宽 Dock。常规 Dock/手势及玻璃相关回归 **61 PASS**；无头 Impeller 的新回归和现有玻璃纹理/坐标回归 **25 PASS**；`flutter analyze --no-pub` **No issues found**。两组测试有重叠，日志在忽略目录 `check_out/dock-lens-edge-fit/`。代码提交 `3020a381709aaa72a2bc997aecd69d084e622855`，进度记录位于后续提交。
- 本环境无 `/dev/kvm`、ADB 无设备：Android 实际触摸、圆角抗锯齿视觉、动态折射、性能和 Release 启动仍 **UNVERIFIED**。几何采样不证明真实像素不裁切或所有尺寸、速度均安全。阶段一/二设备验收、阶段四/五及番茄钟跨进程结算风险保留，未发布 Beta。
- 下一轮先核对设备和远程；优先用 Android 实测 Dock 两端触摸、液态玻璃及性能，缺设备时选择一个可独立验证的现存问题。拟议 PR 源 `codex/dock-lens-edge-fit`，目标 `codex/visual-glass-runtime-geometry`，外部连接先确认是否存在对应 PR。

## 前轮模块：液态玻璃实时坐标映射

- 基于 `codex/visual-glass-source-origin` 的 `132cdb12d20f3e0319c99def57bc37abc8329681` 创建 `codex/visual-glass-runtime-geometry`。Fetch 后 main 为 `bac8a5883acac65852b35dc58c3c38f8890c842c`，beta-candidate 为 `d36dbd36e3d7c910efa37b1afa9c991007e4a56b`；Git refs 不能确认 PR/CI，未重复受限的 GitHub API 请求。
- `lib/ui/liquid_glass.dart` 在场景组合时计算实际镜片及表面的位置、尺寸和到最近 ImageFilter 离屏层或窗口的变换，再更新滤镜快照；即使父组件移动时保留子图层，也能在移动帧更新。`shaders/liquid_glass.frag` 在采样时使用局部到输入空间的二维仿射变换，覆盖平移、旋转和缩放；没有新增依赖。对于透视变换、其他特殊离屏层和不同后端不作全面保证。
- `test/glass_coordinate_context_test.dart`、`test/glass_filter_update_test.dart`、`test/glass_refraction_test.dart` 增加/启用回归：无头 Impeller 对真实组件的完整窗口 1×/2×、ImageFiltered、裁剪捕获、保留子图层的首个移动帧及旋转缩放进行纹理像素比较；旋转 Shader 另外与等效轴对齐形状比较。此前四项已知移动回归均已启用且通过。此前保留层移动测试的首次尝试平均 RGB 差最高 72.71，修正后约 0；这属于无头合成纹理结果，不是 Android 实际效果。
- 无头 Impeller 玻璃及 Dock 针对性回归 **49 PASS**；`flutter analyze --no-pub` **No issues found**。完整 Flutter 测试结果：**393 PASS / 16 SKIP**（默认后端不支持 Shader ImageFilter 的测试跳过）。日志在忽略目录 `check_out/glass-runtime-geometry/`。代码提交 `c47ec976de6c1bfe9589cdc40106817be633d973`；进度记录位于后续提交。
- `/dev/kvm` 不存在、ADB 无已连接设备、无 `/dev/dri` render 节点：Android Impeller/GLES 方向、实际折射和交互、视觉、性能及 Release 启动均 **UNVERIFIED**。场景每次组合需要更新滤镜快照；实际性能与层合成开销尚未测量。阶段一/二设备验收、阶段三玻璃边缘裁切、阶段五及番茄钟跨进程结算风险仍待处理，不交付最终 Beta。
- 下一轮先核对设备和远程状态；若设备可用，优先以真实 Android 纹理及移动录屏验收折射、方向与性能。若仍不可用，检查 Dock 两端缩放边缘裁切或其他已有明确证据的独立任务；不要重复实现本轮坐标修复。拟议 PR 源 `codex/visual-glass-runtime-geometry`，目标 `codex/visual-glass-source-origin`，由外部 GitHub 连接先核对是否已有 PR。

## 前轮模块：液态玻璃窗口与离屏输入坐标（当时实际缺陷未修复）

- 基于 `codex/visual-glass-coordinate-map` 的 `2b3227f52b422d044beb74e81db454c380b0b2ba` 建立 `codex/visual-glass-source-origin`。Fetch 分支及 PR head refs 后 main 为 `bac8a5883acac65852b35dc58c3c38f8890c842c`、beta-candidate 为 `d36dbd36e3d7c910efa37b1afa9c991007e4a56b`；Git refs 不证明 PR/CI，未重试已知 Forbidden API。
- 无头 Impeller 坐标探针分别捕获完整 500×300 测试窗口和其内 320×140 的 `ImageFiltered` 离屏层：窗口输入约 500px 宽、镜片中心 x 约 150/246/342；离屏输入约 320px 宽、中心 x 约 60/156/252。两者位于不同原点。探针只改临时 Shader 编码并恢复原文件，没有修改或交付模拟截图。
- 新增 `test/glass_coordinate_context_test.dart`：使用合成棋盘纹理和真实无头 Impeller BackdropFilter，覆盖 1×/2× 完整窗口及 1× 离屏滤镜层，先核对背景重复块一致。**受控显式原点/尺寸 3/3 PASS**，最大平均 RGB 差约 0.067；实际 `LiquidGlassLens` 对应的 **3/3 仍 FAIL**，最大平均 RGB 差分别约 2.19、2.20、21.92。前者由测试提供已知几何，不代表应用已接入或真实设备已通过。
- 实际镜片问题测试默认 **3 项跳过**，可用 `flutter test --no-pub --enable-impeller --dart-define=VERIFY_GLASS_TRANSLATION=true test/glass_coordinate_context_test.dart` 显式复现（受控 3 PASS / 实际 3 FAIL）。上轮裁剪捕获回归仍保留且未修复；本轮未修改生产渲染代码。
- 常规后端相关回归 **102 PASS / 13 SKIP**（后端不支持或已知问题）；无头 Impeller 相关回归 **30 PASS / 4 SKIP**（均为已知问题）；`flutter analyze --no-pub` **No issues found**。跳过与显式失败未计为通过，两组回归有重叠。证据在忽略目录 `check_out/glass-source-origin/`；测试提交 `de0a80314327d7485965b955f71c81d59fe8f8b9`，最终进度提交及推送见任务报告。
- `/dev/kvm` 不存在、ADB 已连接设备数为 0、无 `/dev/dri` render 节点。Android 真机的动态折射、坐标、视觉、触摸、性能及 Release 启动仍 **UNVERIFIED**；阶段一/二设备验收、阶段三玻璃边缘裁切、阶段四/五、其他页面初始化影响和番茄钟跨进程结算风险保留，不交付最终 Beta。
- 下一轮应基于已验证的显式 Shader 坐标，实际接入可随布局/动画更新的镜片与表面坐标：区分窗口和 ImageFiltered 等离屏层原点，处理 DPR 与缩放/旋转，不把测试中的常量当作生产坐标；让实际镜片已知回归通过后再移除跳过。拟议 PR 目标 `codex/visual-glass-coordinate-map`，外部连接先确认是否已有 PR。本轮停止。

## 前轮模块：液态玻璃显式形状坐标基础（Shader 接口完成，实际缺陷未修复）

- 从 `codex/visual-glass-translation` 的 `eabf8f2676e06bd4bba078c06bdb8533e3dd5842` 建立 `codex/visual-glass-coordinate-map`。Fetch 分支及 PR head refs 后 main 为 `bac8a5883acac65852b35dc58c3c38f8890c842c`、beta-candidate 为 `d36dbd36e3d7c910efa37b1afa9c991007e4a56b`；另发现维护分支 `maintenance/actions-storage-cleanup`，本轮未修改。先前 GitHub CLI 请求返回 Forbidden，本轮未重复 API；Git refs 不能确认 PR/CI。
- 本轮先实验将轻微 blur 与 Shader 组合以缩小滤镜输入；无头 Impeller 位置误差仍约 20.47/23.41 色阶，实验未采用。`ImageFilter.shader` 的输入尺寸、离屏层原点与镜片布局/变换属于不同空间，直接使用屏幕坐标或引入额外模糊均不足以安全解决当前问题。
- `shaders/liquid_glass.frag` 增加纹理空间的 `uShapeOrigin` 和物理像素 `uShapeSize`，分别用于 SDF、折射法线和高光；背景 UV 仍使用引擎提供的输入纹理尺寸。形状尺寸无效时明确回退到原输入尺寸/原点。`lib/ui/liquid_glass.dart` 两处调用暂显式初始化新增 uniform 为 0，保留旧路径；真实镜片位置尚未接入，**实际移动坐标缺陷仍未修复**。显式初始化是必要的：本地引擎 native uniform 使用未初始化内存，不能假定新增值天然为零。
- `test/glass_refraction_test.dart` 增加 1×/2× 横纵平移与无效尺寸回退的 Shader 像素检查；在显式原点/尺寸下，相同周期纹理的三个位置局部结果一致且仍有折射。`test/glass_filter_update_test.dart` 增加无头 Impeller 真正 BackdropFilter 的受控输入测试：测试场景明确传入捕获纹理内原点后两个平移位置平均 RGB 差均为 **0**。这证明 Shader 接口在受控几何下可工作，**不证明应用已经获取正确原点或完成 Android 视觉验收**。
- 显式开启原应用镜片已知问题测试仍 **1 FAIL**（平均 RGB 差约 20.47/23.41）；该用例继续默认跳过。默认后端相关回归 **102 PASS / 7 SKIP**；无头 Impeller 相关回归 **27 PASS / 1 SKIP**；`flutter analyze --no-pub` **No issues found**。GLES、GLES3、Vulkan、Skia 离线 Shader bundle 编译成功。两组测试有重叠；跳过和已知失败未计为通过。首次并行跑两个 Flutter test 因共享 native-assets 输出发生文件竞争，改为顺序重跑后通过，没有清理或重装依赖。日志位于忽略目录 `check_out/glass-coordinate-map/`。代码提交 `63f407798640b47db0412b9c5c073e8a90fdab32`。
- 没有 `/dev/kvm`、已连接 Android 设备或 `/dev/dri` render 节点。Android 真实动态折射、视觉、触摸、性能及 Release 启动仍 **UNVERIFIED**；阶段一/二设备验收、阶段三玻璃边缘裁切、阶段四/五、页面按需构建初始化影响及番茄钟跨进程结算风险均保留，不交付最终 Beta。
- 下一轮从本分支继续，先核对远程与设备。单独处理实际镜片/表面的输入纹理原点及坐标映射，覆盖移动、DPR、离屏层、缩放/旋转及布局变化；不得把全局屏幕坐标当成任意捕获纹理坐标。目标是移除已知问题跳过并使真实 LiquidGlassLens 的移动回归通过，之后再做 Android 真实视觉与性能验收。拟议 PR 目标 `codex/visual-glass-translation`，外部连接先确认是否已有 PR。本轮停止。

## 前轮模块：液态玻璃移动坐标缺陷定位（未修复）

- 从 `codex/visual-glass-moving-backdrop` 的 `9190f9a9253b48719a7e5056693e0f2a143b6ce4` 建立 `codex/visual-glass-translation`。Fetch 分支和 PR head refs 后 main 为 `bac8a5883acac65852b35dc58c3c38f8890c842c`、beta-candidate 为 `d36dbd36e3d7c910efa37b1afa9c991007e4a56b`。上轮 GitHub CLI 查询 PR 返回 Forbidden，本轮未重复 API 请求；PR/CI 仍不可由 Git refs 确认。
- 在无头 Impeller 的真实 BackdropFilter 上，以周期 24px 的合成棋盘纹理为背景，将同一已挂载镜片从 x=20 分别移到 x=116、212，局部底纹理论相同；先验证镜片外重复背景逐像素一致。实际镜片区域平均 RGB 差分别为 **20.47、23.41 色阶**，预期均小于 1，说明所测移动场景下效果随位置错误变化。该问题未修复，不能宣布液态玻璃动态验收通过。
- 用临时 Shader 坐标探针在同一无头测试中确认：镜片为 80×64，但 `ImageFilter.shader` 覆写的首个 vec2 是约 320px 宽的背景输入纹理；`FlutterFragCoord` 位于该捕获纹理空间，镜片中心随移动约为 x=60、156、252。当前 Shader 把输入纹理尺寸当镜片尺寸计算 SDF，导致形状与高光/折射中心随捕获层和位置偏移。临时探针恢复原 Shader 后运行正式回归，未把合成图片当成实际界面截图。
- `test/glass_filter_update_test.dart` 保存可复现的预期行为测试，默认明确跳过；可在已激活的 Flutter 环境运行 `flutter test --no-pub --enable-impeller --dart-define=VERIFY_GLASS_TRANSLATION=true test/glass_filter_update_test.dart --plain-name 'known issue: repeating texture remains consistent when moved'`，当前应 **FAIL**。修正 `lib/ui/liquid_glass.dart` 和 Shader 中错误的尺寸注释；没有改变生产渲染行为。测试提交 `e520e48d807915cff9ec7751e7737911036df52d`。
- 相关默认后端回归 **99 PASS / 6 SKIP**（其中 5 项需要 Impeller，1 项为已知未修复问题）；无头 Impeller 相关回归 **23 PASS / 1 SKIP**（已知问题）；`flutter analyze --no-pub` **No issues found**。显式开启的缺陷回归 **1 FAIL**，未计为通过。日志和临时探针位于忽略目录 `check_out/glass-translation/`。
- 没有 `/dev/kvm`、已连接 Android 设备或 `/dev/dri` render 节点。无头 Impeller 捕获证明上述测试场景存在位置依赖，不证明 Android 所有后端的同样表现；真机动态折射、视觉、性能和 Release 启动仍 **UNVERIFIED**。阶段一/二设备验收、阶段三玻璃边缘裁切、阶段四/五、页面按需构建初始化影响及番茄钟跨进程结算风险保留，不交付最终 Beta。
- 下一轮从本分支继续，先核对远程和设备。针对上述问题设计显式镜片尺寸与输入纹理原点/变换映射，先覆盖移动、不同位置、DPR、离屏层与变换；不能直接把 screen global 当作任意捕获纹理坐标。完成修复后移除已知问题跳过并让回归真正通过。拟议 PR 目标 `codex/visual-glass-moving-backdrop`，外部连接先确认是否已有 PR。本轮停止。

## 前轮模块：液态玻璃移动与背景采样（无头 Impeller 像素回归完成）

- 基于 `codex/visual-glass-live-filter` 的 `d2dd7cfbc5543f315c773b408e2e0639c0bf87f0` 建立 `codex/visual-glass-moving-backdrop`。Fetch 分支及 PR head refs 后 main 为 `bac8a5883acac65852b35dc58c3c38f8890c842c`，beta-candidate 为 `d36dbd36e3d7c910efa37b1afa9c991007e4a56b`。Git refs 不能确定 PR 的状态或目标，已按用户要求准备 PR；没有绕过代理或反复请求 GitHub API。
- `test/glass_filter_update_test.dart` 新增两项无头 Impeller 真实 BackdropFilter 像素回归：实际 LiquidGlassLens 在深、浅背景间移动，镜片中心红通道为 41→176，固定镜片后切换背景恢复为 41；表明所测场景读取当前背景位置。第二项在合成棋盘纹理的三个位置分别与相同材质的零折射对照，镜片区域 RGB 差值分别为 283887、25301、259602，区域外差值均为 0。它们属于真实测试器渲染，但背景为合成纹理，不是 Android 真机、界面截图或性能测量。本轮未发现需修改生产代码的问题。
- 按用户要求创建 PR 前，仅执行一次 `gh pr list` 查询当前源分支的开放 PR；CLI 返回 `Forbidden`，未给出可确认的 HTTP 状态码，故停止 GitHub API 请求，未重复尝试或创建 PR。正常 Git 推送可用；外部 GitHub 连接需具备对应仓库 Pull requests 读取和创建权限，并先查询是否已有同源/目标 PR。
- 使用 `--enable-impeller` 的玻璃及 Dock 相关回归 **23/23 PASS**；默认后端相关回归 **99/99 PASS**（两组重叠，不相加）；静态检查 **No issues found**。新增两个测试所在文件在默认不支持 ImageFilter.shader 的后端共 **5 项显式跳过**，需用 `--enable-impeller` 运行，不能计为默认后端通过。证据保存在忽略目录 `check_out/glass-moving-backdrop/`。测试提交 `a6affbb7745312511b9405ed66f50de063811989`；文档提交及推送/PR 结果见本轮报告。
- 没有 `/dev/kvm`、已连接 Android 设备或 `/dev/dri` render 节点。Android 真机/GLES/Vulkan 的采样坐标、动态视觉效果、触摸、性能与 Release 启动均 **UNVERIFIED**；阶段一/二设备验收、阶段三玻璃边缘裁切、阶段四/五、页面按需构建的其他初始化影响和番茄钟跨进程结算风险仍保留。不发布 Beta。
- 下一轮先核对远程、已有 PR 和设备；优先用 Android Impeller 验证真实纹理背景、镜片连续移动和性能。环境仍受限时只推进一个有证据的玻璃小模块。拟议 PR 源 `codex/visual-glass-moving-backdrop`、目标 `codex/visual-glass-live-filter`，外部连接须先检查是否已有 PR。本轮停止。

## 前轮模块：液态玻璃滤镜参数实时更新（无头 Impeller 像素回归完成）

- 从 `codex/visual-glass-rim-compat` 的 `e280fc109653c84c057d22be91b23e0874bb8f73` 建立 `codex/visual-glass-live-filter`。Fetch 分支及 PR head refs 后 main 为 `bac8a5883acac65852b35dc58c3c38f8890c842c`，beta-candidate 为 `d36dbd36e3d7c910efa37b1afa9c991007e4a56b`；Git refs 不能确认 PR/CI，未重试已知 API 403。
- Flutter 引擎 `ReusableFragmentShader::as_image_filter` 会复制 uniform 数据；原 `LiquidGlassSurface` 和 `LiquidGlassLens` 缓存同一 `ImageFilter.shader`，后续参数写入不会更新已生成的滤镜快照。发现 Flutter tester 可通过 `--enable-impeller` 支持真实 ImageFilter.shader；无头 Impeller 实际 BackdropFilter 像素基线 **0/2 PASS**：改变已挂载镜片高光位置或表面色调后，两次输出的 RGB 差值均为 0。此测试是合成背景和本机无头测试器，不是 Android 真机。
- `lib/ui/liquid_glass.dart` 在布局回调设置完当前 uniform 后创建新的 ImageFilter，使颜色、高光和尺寸等后续变化能够生成新的渲染快照；保留共享 FragmentShader、原有材质、level 注册和 Shader 失败时的 blur 降级/诊断。滤镜对象随参数重新构造的性能成本尚未在真实设备测量。
- 新增 `test/glass_filter_update_test.dart`：无头 Impeller 下 **3/3 PASS**，真实 BackdropFilter 的镜片高光和表面色调变化均改变捕获像素，恢复原参数后像素恢复；纹理背景下真实镜片与同材质零折射对照存在像素差异（RGB 绝对差之和 862016，合成 160×80 背景）。前两项旧版基线失败、修复通过。该测试在不支持 shader filter 的默认 Skia tester **3 项显式跳过**，不是 3 项通过；独立通过 `--enable-impeller` 执行验证。
- 相关默认后端回归 **99/99 PASS**；无头 Impeller 的玻璃与 Dock 相关回归 **21/21 PASS**（与默认回归有重叠，不相加）；`flutter analyze --no-pub` **No issues found**。日志在忽略目录 `check_out/glass-input-bounds/`。代码提交 `d4790ffd44f80a7252bea63c917f8630a0e7dea0`；进度提交与推送见任务报告。未引入依赖或改 Android/CI/Release。
- 本轮没有 `/dev/kvm`、已连接 Android 设备或 `/dev/dri` render 节点。无头 Impeller 在合成纹理上的像素结果比离线编译更强，但 Android 真机/GLES/Vulkan 采样坐标、可见动态折射、视觉、触摸、性能、Release 启动仍 **UNVERIFIED**。阶段一/二设备验收、阶段三玻璃边缘裁切、阶段四/五验收、页面按需构建的其他初始化影响与番茄钟跨进程结算风险保留；不交付最终 Beta。
- 下一轮先核对远程与设备，优先在 Android Impeller 上验证带纹理背景的真实镜片移动、位置和性能；设备仍不可用时，可利用无头 Impeller 检查真实背景移动下的采样与位置，明确其局限，不以合成图冒充真机录屏。拟议 PR 目标 `codex/visual-glass-rim-compat`，外部连接先确认是否已有 PR。本轮停止。

## 前轮模块：液态玻璃边缘高光兼容性（Shader 编译/像素回归完成）

- 基于 `codex/visual-glass-lens-lifecycle` 的 `bd4cb7b7971fcb328f670d4cb4d6bef1d77d8ab8` 建立 `codex/visual-glass-rim-compat`。Fetch 分支和 PR head refs 后 main 为 `bac8a5883acac65852b35dc58c3c38f8890c842c`，beta-candidate 为 `d36dbd36e3d7c910efa37b1afa9c991007e4a56b`；Git refs 不能确认 PR/CI，未重试已知 API 403。
- 先复核上轮记录的 GLES Y 轴风险：Flutter API 文档示例要求旧式翻转，但本地 Flutter **3.47.7** 的引擎编译器源码 `impeller/compiler/compiler.cc` 对 GLES/GLES3 runtime stage 同时定义 `IMPELLER_TARGET_OPENGLES` 与 `IMPELLER_OPENGLES_UNFLIPPED_DEPRECATED`，并注明 Flutter 3.44 及以前需旧翻转；参考的 `liquid_glass_easy` 也提示新引擎已统一方向。仓库 CI/Release 固定 3.47.7，因此本轮未加入无条件翻转；旧 SDK、运行时纹理方向和实际 Android 后端仍需设备证据，不宣称全部 GLES 正确。此结论修正前轮“未显示翻转分支即可能有问题”的不完整判断。
- 发现 `shaders/liquid_glass.frag` 的 rim 使用反向 `smoothstep(3, 0, x)`，该参数顺序在 GLSL 规范中结果未定义。改为等价目标 `1 - smoothstep(0, 3, x)`，保留原高光宽度、强度、折射和颜色设计。旧代码在当前测试后端的高光像素基线本来通过；这是跨实现的确定性修复，不声称已复现某设备高光缺陷。
- `test/glass_refraction_test.dart` 新增真实 FragmentShader 像素测试：上下轮廓高光明显、内部不受高光影响；原四项纹理折射测试保留。首次测试底边使用接近白色的背景发生通道饱和，改用横向灰阶后上下两侧处于可测亮度，旧版基线 **5/5 PASS**、修正后 **5/5 PASS**。这是合成纹理直接 Shader 绘制，不是 Android Impeller BackdropFilter。
- 现有 `impellerc` 离线生成包含 GLES、GLES3、Vulkan 和 Skia 目标的 Shader bundle；首次命令缺少必需的 `--spirv` 参数而失败，补上后编译成功。新增测试与玻璃生命周期/降级、Dock、页面、主题、应用及番茄钟相关回归共 **99/99 PASS**；`flutter analyze --no-pub` **No issues found**。日志和离线编译产物位于忽略目录 `check_out/glass-rim-compat/`；代码提交 `ea308d060d285668deccb67ed1400d6dbfe69f81`。没有构建 APK 或新增依赖。
- `/dev/kvm` 不存在、ADB 已连接设备数为 0、`/dev/dri` 无 render 节点。Android 模拟器/真机、Impeller 实际纹理方向和位置变化、视觉、触摸、性能与 Release 启动均 **UNVERIFIED**。阶段一/二设备验收、阶段三 Dock 玻璃边缘裁切、阶段四/五、页面按需构建的其他初始化影响和番茄钟跨进程结算风险仍未完成；不交付最终 Beta。
- 下一轮先核对远程与设备，优先获取 Android Impeller 上纹理背景的真实运行证据；不可用时针对已有证据的玻璃组件问题做一个小模块，不以离线编译或 Skia 像素测试冒充设备折射。拟议 PR 目标 `codex/visual-glass-lens-lifecycle`，外部连接先确认是否已有 PR。本轮停止。

## 前轮模块：液态玻璃镜片动态等级与诊断（代码/Widget 回归完成）

- 从 `codex/visual-glass-rendering` 的 `f9a653facb5e297fef32aae61c0fafe258c2add1` 建立 `codex/visual-glass-lens-lifecycle`。Fetch 分支及 PR head refs 后 main 为 `bac8a5883acac65852b35dc58c3c38f8890c842c`，beta-candidate 为 `d36dbd36e3d7c910efa37b1afa9c991007e4a56b`。Git refs 不能确认 PR/CI；未重试已知 API 403。
- Android/KVM 不可用，无法验证 Impeller BackdropFilter 实际纹理采样与 GLES 方向；依据既定规则转向可独立验证的玻璃组件。真实 `LiquidGlassLens` Widget 基线 **1/1 FAIL**：从 none 切换 Ultra 后，全局 Ultra 表面注册数仍为 0，因此独立镜片不会触发 Shader 加载，且降级诊断可能不准确；这是 Widget 层证据，不代表 Android 视觉验收。
- `lib/ui/liquid_glass.dart` 为镜片增加 `didUpdateWidget` 生命周期同步：切入 Ultra 注册并触发共享加载，离开 Ultra 或销毁时注销；同等级重建不重复登记。沿用现有 Shader、材质、回退和全局诊断机制，不修改 Dock 手势、主题存储或业务。
- `test/glass_lens_lifecycle_test.dart` **3/3 PASS**：镜片 none/Ultra/standard 切换及销毁、真实 NavigationDock 镜片随等级更新、两个镜片独立注册与注销；检查加载状态、注册计数和降级状态。新测试与玻璃像素/回退、Dock、页面、主题、应用和番茄钟相关回归共 **98/98 PASS**；`flutter analyze --no-pub` **No issues found**。日志位于忽略目录 `check_out/glass-lens-lifecycle/`。代码提交 `b868393f8a362523218ecce527c0a4753a273c3b`；最终进度提交和推送见任务报告。
- `/dev/kvm` 不存在、ADB 已连接设备数为 0；Android Impeller/GLES 纹理坐标、背景采样、真实视觉及触摸、性能和 Release 启动均 **UNVERIFIED**。Flutter 文档指出 GLES 使用 ImageFilter.shader 时采样 Y 轴需处理，当前 Shader 未显示相应分支，具体设备表现仍待验证。阶段一/二、阶段三 Dock 玻璃边缘裁切、阶段四/五设备验收、页面按需构建的其他初始化影响和番茄钟跨进程结算风险均保留，不交付最终 Beta。
- 下一轮先核对远程与设备；优先获得可运行的 Android Impeller 环境并用真实纹理及位置变化检查采样、方向和性能。仍受阻时选择一个已有证据的玻璃组件问题独立推进，不能将 Skia 像素测试或降级效果当作真实折射。拟议 PR 目标 `codex/visual-glass-rendering`，外部连接应先确认是否已有 PR。本轮停止。

## 前轮模块：液态玻璃边缘折射（Shader 像素回归完成）

- 用户要求参考 GitHub 液态玻璃项目，本轮从 `codex/visual-stage3-dock-bounded-settle` 的 `a730360038d0d3677045c0e55f8f989caad28283` 建立 `codex/visual-glass-rendering`，开始阶段四的一个独立模块；阶段三玻璃边缘裁切及各阶段设备验收仍待完成。Fetch 分支及 PR head refs 后 main 为 `bac8a5883acac65852b35dc58c3c38f8890c842c`、beta-candidate 为 `d36dbd36e3d7c910efa37b1afa9c991007e4a56b`。Git refs 不能确认 PR/CI，未重试已知 API 403。
- 参考 [flutter_liquid_glass](https://github.com/whynotmake-it/flutter_liquid_glass)（`8e1e7d649bcc220312ba3d3493cfaf76a91382f2`，Apache-2.0；其完整渲染路径需要 Impeller/Flutter GPU）和 [liquid_glass_easy](https://github.com/AhmeedGamil/liquid_glass_easy)（`ba732aa38927a05c2a8604f843fa4bb54b87fb14`，MIT）。学习其边缘折射、形变、背景采样与明确降级的设计原则，未复制第三方代码或引入依赖。参考项目均强调实际设备性能；不能用其截图代替本项目验收。
- 原 `shaders/liquid_glass.frag` 的 edge 权重与注释相反：深处为 1、轮廓附近为 0，导致纹理靠近边缘时位移减弱。测试直接运行本项目 FragmentShader，向它提供合成灰阶纹理并读取输出像素：旧版横/竖纹理、1×/2× 参数 **0/4 PASS**，近边缘亮度变化分别只有 1–4 色阶（测试阈值大于 12）。
- 最小修正只翻转 edge 权重，使其从内部向边缘增强，并为零半径提供非零平滑区间；保持其他 Shader uniform、采样方式、主题、降级和交互不变。`test/glass_refraction_test.dart` **4/4 PASS**，检查横/竖纹理、两侧边缘及 1×/2× 参数，并确认面部位移小于边缘一半。该测试实际执行 FragmentShader 绘制并读取像素，但使用直接绘制和合成采样纹理，**不是** Android Impeller 的 BackdropFilter 或用户界面截图。
- 新增测试及玻璃降级、Dock、页面、主题、应用与番茄钟相关回归共 **95/95 PASS**；`flutter analyze --no-pub` **No issues found**。日志位于忽略目录 `check_out/glass-refraction/`。代码提交 `839a01f456af6e591a190cc4fcbdf2a1958f5564`；最终进度提交与推送见任务报告。本轮未修改 UI、Dock、依赖、Android 或构建发布配置。
- `/dev/kvm` 不存在、ADB 已连接设备数为 0：真实 Android Impeller/GLES 背景折射、视觉、动态形变、截图/录屏、性能和 Release 启动均 **UNVERIFIED**。Flutter 的 ImageFilter.shader 文档提示 GLES 采样 Y 轴方向需处理，现有 Shader 未显示该分支；实际影响、输入纹理坐标和 GPU 表现需在受支持环境确认，不能仅凭编译宣称正确。阶段一/二、阶段三 Dock 边缘裁切及阶段四/五验收、页面按需构建的其他初始化影响和番茄钟跨进程结算风险保留，不交付最终 Beta。
- 下一轮先核对远程与设备，优先围绕真实纹理背景验证 Shader 的 BackdropFilter 输入坐标、移动与 GLES 方向；不能启动 Impeller/Android 时记录阻断，并选择可独立验证的玻璃组件小模块，不将模拟截图或普通模糊当作真实折射。拟议 PR 目标 `codex/visual-stage3-dock-bounded-settle`，外部连接先确认是否已有 PR。本轮停止。

## 前轮模块：Dock 高速滑动回弹中心越界（代码/Widget 回归完成）

- 从 `codex/visual-stage3-dock-settle-sync` 的 `b5781a43352bab7e7c8b327a6ffdfd58ce8ca91e` 建立 `codex/visual-stage3-dock-bounded-settle`。Fetch 分支和 PR head refs 后，main 为 `bac8a5883acac65852b35dc58c3c38f8890c842c`，beta-candidate 为 `d36dbd36e3d7c910efa37b1afa9c991007e4a56b`。PR/CI 不能仅凭 Git refs 确认；未重试已知 API 403。
- 真实 Dock 的合成触摸基线 **3 PASS / 5 FAIL**：400 逻辑像素宽、200 逻辑像素位移在 8ms 或 32ms 内完成时，向左、向右及高速中间目标均可使指示器中心越出 Dock；120ms 的两方向及取消/中断场景通过。基线属于 Widget 输入，不代表 Android 实机测量。
- `lib/ui/navigation_dock.dart` 将松手回弹与父级外部改选时注入 SpringSimulation 的速度限制为正负 12 个单元格/秒；异常的短间隔触摸样本不再把速度无限放大。此限制仅作用于弹簧初速度，不限制指针跟随或更改目标命中、弹簧参数及回调；中低速在阈值内不受限。该值按当前四项 Dock 和弹簧参数的模拟范围选择，连续重定向及其他项数不是数学上的全面边界保证。
- `test/dock_bounded_settle_test.dart` **11/11 PASS**：左右两端 8/32/120ms、高速中间目标、浮动样式与 DPR=3、回弹仍可观察、延迟父级确认、外部改选、取消及新手势打断。逐帧断言的是指示器**中心**在 Dock 范围内，并核对最终索引、回调与位置；不等于缩放后的完整玻璃边缘不裁切，也不证明实际回弹手感。新测试与前轮页面状态、Dock、主题、应用及番茄钟恢复/完成相关回归共 **90/90 PASS**；`flutter analyze --no-pub` **No issues found**。日志位于忽略目录 `check_out/dock-bounded-settle/`。代码提交 `7be9d259aac43edd63a8278e758717bb9d62d043`，最终进度提交和推送见任务报告。
- `/dev/kvm` 不存在，ADB 已连接设备数为 0；未执行 Android 模拟器/真机、真实玻璃、触摸、性能、完整业务或 Release 启动验收，均 **UNVERIFIED**。阶段一/二设备验收、阶段四/五、页面按需构建的其他初始化影响和番茄钟跨进程结算风险保留，不交付最终 Beta。
- 下一轮先核对远程与设备条件，仅检查 Dock 在两端按压和高速回弹时，经过缩放的玻璃边缘是否发生可观察裁切；先用真实 Widget 几何和渲染证据复现，再决定最小修复，不能把中心在边界内视为整个玻璃已通过。拟议 PR 目标为 `codex/visual-stage3-dock-settle-sync`，外部连接先确认是否已有 PR。本轮停止。

## 前轮模块：Dock 父级确认与回弹衔接（Widget 验证完成）

- 基于 `codex/visual-stage3-tab-state` 的 `d5ca5ca5b7d4e0b778408de6f1b743d2c19cb7d6` 建立 `codex/visual-stage3-dock-settle-sync`。Fetch 分支及 PR head refs 后，main 为 `bac8a5883acac65852b35dc58c3c38f8890c842c`，beta-candidate 为 `d36dbd36e3d7c910efa37b1afa9c991007e4a56b`；Git refs 不证明 PR 或 CI 状态，未重试已知 API 403。
- 代码检查确认松手启动回弹后，父级 selectedIndex 更新会重新启动到同一目标的弹簧。`test/dock_settle_sync_test.dart` **5/5 PASS**：父级延迟确认时位置不瞬移且继续向目标运动；回弹中外部重新选页时位置连续并最终到达新目标；8、11、16ms 合成帧间隔下确认不瞬移且最终归位。未复现位置跳变，没有修改生产动画；这不是实际帧率或视觉验收，也不证明重复弹簧对所有手势没有影响。
- **新发现，下一轮优先处理：** 使用 400 逻辑像素宽 Dock、32ms 内水平移动 200 逻辑像素并释放，父级确认末项后逐帧采样：Dock 右边界为 x=450，指示器中心最大约 x=459.92，短暂越界后回弹。该证据来自 Widget 合成输入，诊断测试没有以越界为通过条件，记录在忽略目录 `check_out/dock-settle-sync/diagnostic.log`；并非真机视觉结论。本轮未修复越界，以保持单模块范围。
- 新增测试与前轮页面状态、模式同步、快速切页、页面组件、Dock、主题、应用及番茄钟恢复/完成相关回归共 **79/79 PASS**；`flutter analyze --no-pub` **No issues found**。日志位于忽略目录 `check_out/dock-settle-sync/`。本轮仅新增测试和本文件；测试提交 `e9b99120fe3c3c14e1702dbf4a5cb0a9a0a7ee34`，最终进度提交与推送结果见任务报告。
- `/dev/kvm` 不存在，ADB 已连接设备数为 0。Android 模拟器/真机、视觉、真实触摸、性能、完整业务及 Release 启动仍 **UNVERIFIED**；阶段一/二设备验收、阶段四/五、页面按需构建的其他初始化影响和番茄钟跨进程结算风险保留，不交付最终 Beta。
- 下一轮先核对远程与设备条件，仅处理快速滑动的回弹越界：先用真实 Dock 的合成触摸覆盖左右两端、不同速度及中间目标，并检查指示器、选中回调和取消/中断行为；据证据确定最小修复，保留自然回弹及父级外部更新。拟议 PR 目标为 `codex/visual-stage3-tab-state`，外部连接先检查是否已有 PR。本轮停止。

## 前轮模块：动画模式切换保留页面状态（代码/Widget 回归完成）

- 从 `codex/visual-stage3-tab-mode-sync` 的 `72ed9a2dec3993f4a391bc25f2c155c8124158f3` 建立 `codex/visual-stage3-tab-state`。Fetch 分支及 PR head refs 后，main 仍为 `bac8a5883acac65852b35dc58c3c38f8890c842c`，beta-candidate 仍为 `d36dbd36e3d7c910efa37b1afa9c991007e4a56b`。PR/CI 状态无法仅凭 Git refs 确认；未重试已知 API 403。
- 原实现切换动画模式时替换 PageView 与 IndexedStack。使用真实 `XushiTabView` 和带合成草稿的有状态测试页，双方向旧版基线 **2/2 FAIL**：页面切换前滚动位置为 300，切换后变为 0；早期单独测试也观察到未提交草稿重置。扩展到两个已访问页面后，修正了测试查找器误匹配内层文本滚动组件的问题，再复现上述结果；没有使用真实用户数据。
- `lib/ui/tab_view.dart` 在滑动和淡入模式保留同一个 PageView 与已访问页面状态：淡入模式变更选中项时立即定位并沿用透明度动画，滑动模式仍使用原动画时长/曲线；模式变化时定位当前选中项并取消未完成的滑动。PageController 始终从当前选中项初始化，保留上轮快速切换与模式选中同步修复。淡入模式从 IndexedStack 的预先构建所有页面改为 PageView 按需构建并保留访问过的页面；这项行为差异及其余模块初始化影响仍需设备和端到端验证。
- `test/tab_mode_state_test.dart` **3/3 PASS**：两个方向切换后活动页滚动位置和未提交草稿保留，另一个已访问页面的草稿也保留；真实 FocusPage 位于初始不可见邻页时，淡入模式仍能恢复并结算合成的过期专注会话。新增测试与模式同步、快速切页、页面组件、Dock、主题、应用及番茄钟恢复/完成回归共 **74/74 PASS**；`flutter analyze --no-pub` **No issues found**。日志位于忽略目录 `check_out/tab-mode-state/`。代码提交 `e1fd55c524bd3c956a260d44a1e8f2738ed4c377`；进度提交与推送见任务报告。
- 本轮没有模拟器或真机：`/dev/kvm` 不存在、ADB 已连接设备数为 0。真实视觉、触摸、性能、完整业务和 Release 启动仍 **UNVERIFIED**；上述合成 Widget 回归不证明所有业务状态或无障碍行为通过。阶段一/二设备验收、阶段四/五及番茄钟跨进程结算风险保留，不交付最终 Beta。
- 下一轮先核对远程与设备条件，仅检查 Dock 父级选中同步与回弹衔接是否出现可观察跳变，先复现再决定最小修复；同时保留本轮单容器与用户数据。拟议 PR 目标为 `codex/visual-stage3-tab-mode-sync`，外部连接先确认是否已有 PR。本轮到此停止。

## 前轮模块：页面动画模式切换同步（代码/Widget 回归完成）

- 基于 `codex/visual-stage3-page-dock-sync` 的 `2e0ddc42030c8c59843f19a7f1ffc82721dc5abe` 建立 `codex/visual-stage3-tab-mode-sync`。Fetch 分支及 PR head refs 后，main 仍为 `bac8a5883acac65852b35dc58c3c38f8890c842c`，beta-candidate 仍为 `d36dbd36e3d7c910efa37b1afa9c991007e4a56b`。无法从 Git refs 确定 PR 或 CI 状态，未重试已知 API 403。
- 受控真实 `NavigationDock` 和 `XushiTabView` 基线 **1/1 FAIL**：滑动模式进入淡入模式后选第 4 页，再切回滑动模式的首帧，Dock 仍选第 4 页，PageView 却显示第 1 页（page 0，预期 3）。这是 Widget 模拟证据，未声称 Android 真机复现。
- `lib/ui/tab_view.dart` 从淡入切回滑动时重新创建 PageController，并从当前 index 初始化；关闭旧 PageView 的 PageStorage 页码恢复，以免旧位置覆盖选中值。保留上轮快速切页重定向、Dock 手势、动画时长与曲线，不修改业务数据或存储。
- `test/tab_mode_sync_test.dart` **4/4 PASS**：模式切换首帧页面与 Dock 一致、切换后仍能导航、重复切换并选择不同页面、滑动进行中切换、模式和选择同时改变。新测试与页面组件、Dock、主题中心和应用相关回归共 **59/59 PASS**；`flutter analyze --no-pub` **No issues found**。日志在忽略目录 `check_out/tab-mode-sync/`。代码提交 `f92b5e2f189eb66395961657bd4b426a52e38c12`；最终分支 SHA 与推送结果见任务报告。
- `/dev/kvm` 不存在、ADB 已连接设备数为 0；没有执行 Android 模拟器/真机、视觉、触摸、性能或 Release 启动验收，均 **UNVERIFIED**。阶段一/二设备门槛、阶段四/五和番茄钟跨进程结算风险保留；不能交付最终 Beta。
- 下一轮先核对远程及设备条件，只检查模式变更时 PageView 与 IndexedStack 替换是否丢失页面局部状态（如滚动位置和未提交输入）：先用真实组件和合成数据复现，再决定最小修复；本轮未验证也未宣称该问题已修复。父级选中后的 Dock 双 spring 是否产生可观察跳变仍未确认。拟议 PR 目标为 `codex/visual-stage3-page-dock-sync`，外部连接先确认是否已有 PR。本轮停止。

## 前轮模块：快速切页与 Dock 同步（代码/Widget 回归完成）

- 基于 `codex/visual-stage3-dock-interruption` 的 `50555f5ca76abec5f5b88a3e1e3124d8a9efd1b8` 建立 `codex/visual-stage3-page-dock-sync`。Fetch 分支及 PR head refs 后，main 为 `bac8a5883acac65852b35dc58c3c38f8890c842c`，beta-candidate 为 `d36dbd36e3d7c910efa37b1afa9c991007e4a56b`；PR/CI 结果仍无法从 Git refs 判断，未重试已知 API 403。
- 用真实 `NavigationDock` 与 `XushiTabView` 的受控 Widget 复现：从第 1 页向第 4 页滑动，在当前位置小于半页时点回第 1 页，旧动画没有取消，Dock 选中第 1 页而页面最终停在第 4 页。基线 **1/1 FAIL**，最终 page 值为 3 而目标为 0。首次测试等待 40ms 已超出半页门槛，改为 15ms 并在第二次点击后立即 pump，才得到有效复现；未声称真机复现。
- `lib/ui/tab_view.dart` 在滑动模式选中索引变更且 PageController 已连接时始终重新指定目标；去掉将小数页四舍五入后跳过跳转的判断，使正在远离目标的动画也能中断。不改动画时长、曲线、Dock 手势、业务或数据。
- `test/dock_page_sync_test.dart` **3/3 PASS**：初始页快速返回、末页反方向快速返回、多次连续选择后页面和 Dock 均停在最终项。新测试和页面组件、Dock、主题中心与应用既有回归共 **55/55 PASS**；`flutter analyze --no-pub` **No issues found**。证据在忽略目录 `check_out/dock-page-sync/`。代码提交 `e77825f4297a2c4d4041b2d92174649059b173eb`；进度文档及最终分支 SHA 见任务报告。
- 本轮没有 Android 模拟器或真机：`/dev/kvm` 不存在、ADB 已连接设备数为 0。真实切换动画、触摸、截图/录屏、帧性能及 Release 启动仍 **UNVERIFIED**；Widget 回归不证明无帧卡顿。阶段一/二设备门槛、阶段四/五和番茄钟跨进程结算风险保留，不交付最终 Beta。
- 下一轮先核对远程状态与设备条件，仅检查动画模式切换时所选页面与 Dock 的同步：模式变更而 index 未变时现有 `didUpdateWidget` 提前返回，是否造成实际不一致须先复现，再决定是否修复；父级选中后的 Dock 双 spring 是否产生可观察跳变也仍未确认。拟议 PR 目标为 `codex/visual-stage3-dock-interruption`，外部连接先检查是否已有 PR。本轮到此停止。

## 前轮模块：Dock 回弹中断与快速操作（Widget 验证完成）

- 从 `codex/visual-stage3-dock-scroll-intent` 的 `c3a2a64c0c448f424bff81f02be7cc267ebfdbe7` 建立 `codex/visual-stage3-dock-interruption`。Fetch 远程分支和 PR head refs 后，main 仍为 `bac8a5883acac65852b35dc58c3c38f8890c842c`，beta-candidate 仍为 `d36dbd36e3d7c910efa37b1afa9c991007e4a56b`；没有覆盖未合并工作。PR/CI 状态无法由 Git refs 确认，未重试已知 API 403。
- 新增 `test/dock_interruption_test.dart`：在受控真实 Dock 中验证回弹途中按下的位置连续与停止、继续拖动时跟手，快速连续点击和拖动后最终选择与指示器一致，以及拖动期间外部选中改变后取消能恢复外部选择。三个场景 **3/3 PASS**，未复现需要改生产代码的问题；没有据此宣称所有动画无跳帧、没有重复 spring 或真实设备体验通过。
- 新增测试与上轮 Dock、松手命中、滚动归属、主题中心及应用回归共 **43/43 PASS**；`flutter analyze --no-pub` **No issues found**。日志位于忽略目录 `check_out/dock-interruption/tests.log`。本轮仅新增测试与更新本文件；测试提交 `c46231f0a5b8f57a0d171502b50b59402f837698`，后续文档提交与最终分支 SHA 见任务报告。
- `/dev/kvm` 不存在，ADB 已连接设备数为 0；未运行 Android 模拟器或真机，本轮 APK、实际触摸、截图/录屏、性能和视觉验收均 **UNVERIFIED**。阶段一/二设备门槛、阶段四/五、现有番茄钟跨进程多键结算风险仍待处理，不交付最终 Beta。
- 下一轮先检查远程状态及设备条件，继续阶段三的父级状态更新与快速页面切换衔接：先以可观察行为确认同步选中后两段弹簧是否造成实际中断或跳变，再决定是否需要最小修复；保留此前手势归属、松手命中与数据安全修复。拟议 PR 源分支为本分支，目标为 `codex/visual-stage3-dock-scroll-intent`；外部连接应先确认是否已有 PR。本轮完成后停止。

## 前轮模块：Dock 与纵向列表手势归属

- 本轮从 2026-10-30 未提交断点继续，2026-11-05 再次 Fetch 全部远程分支及 PR head refs，无新增上游代码需要重复整合。main 仍为 `bac8a5883acac65852b35dc58c3c38f8890c842c`；beta-candidate / PR #20 head 为 `d36dbd36e3d7c910efa37b1afa9c991007e4a56b`。
- 当前源分支：`codex/visual-stage3-dock-scroll-intent`；拟议 Draft PR 目标：`codex/visual-stage3-dock-release-hit`，基点 `2688ced157c9c96539c63d60a13e92d9ff8f3aaf`。线性继承前轮修复，main 与目标分支均为祖先。代码提交 **`19e0766e9afe0118b1c3ab57cbc85c2d809b003e`**；随后文档提交记录本进度，最终 HEAD 和实际推送核对见任务报告。未修改 main、前序分支或既有 PR。
- 工具仍无可用 GitHub PR/Actions/Artifact 连接，未重试已知 CONNECT 403。Git refs 不代表 PR 开放状态或 CI 通过；当前代码没有匹配 SHA 的 CI、APK 或 Android 运行证据。外部连接应先按上述源/目标查询，复用或创建 Draft PR，禁止重复创建。

### 前轮详情：Dock 与纵向列表手势归属（代码/Widget 回归完成）

- 复用真实 ThemeCenterPage、Services、ThemeStore 和预览列表。旧代码两项独立基线均 FAIL：纵向拖动列表 96px 时误将预览从索引 0 切到 3；先横向拖到索引 2 再纵移 64px 时，列表也滚动了 64px。二者均由 Flutter Widget 输入复现，未声称 Android 实机复现。
- `lib/ui/navigation_dock.dart` 使用全局位移判定初始方向；纵向意图取消选择及按压反馈，并保持首指归属直到 Up/Cancel，之后横移或回到起点不会恢复选择。横向拖动保留原逐事件跟手、几何命中、最终 Up 落点、触觉与弹簧参数；没有修改玻璃材质、布局尺寸或业务数据。
- 新增局部手势识别器仅负责与父列表协商归属，按单个指针决议。第二指接触被独立消费，不影响首指的点击/拖动，也不能让父列表借第二指夺取首指。取消、松手及销毁均释放识别器跟踪；销毁时清除 State 的 active pointer，避免原命中路径上的迟到 Move/Up/Cancel 调用已销毁动画控制器。没有关闭列表滚动或原选择回调来制造通过。
- 新增 `test/dock_scroll_intent_test.dart` **10/10 PASS**：纵向只滚列表、横向后纵移不滚列表、取消后横移/返回不选中、首指点击不被第二指取消、第二指移动/松手/取消不接管、仅 Up 带纵向位移不选中、轻微抖动/横向跟手、主指取消后恢复、新手势与尚未离开的旧副指隔离、销毁后迟到事件与重新挂载；另覆盖 320×568、系统 2× 字号、DPR=3、浮动/固定两种样式。检查真实列表偏移、selectedIndex、指示器中心及框架异常；未调用私有回调或屏蔽错误。
- 开发中保留失败证据：初版识别器存在编译问题，修正后旧有 30 项通过；新增用例先为 4 PASS / 4 FAIL，其中滚动起步与非法主题字号为测试设置问题，改为跨过滚动阈值后继续移动、通过系统字号注入后为 7 PASS / 1 FAIL。剩余首指取消是真实手势仲裁问题，改为逐指决议后 8 PASS。补生命周期用例首次合计 39 PASS / 1 FAIL，定位销毁后 reverse() 异常并按上述方式修复，未放宽断言。
- 最终运行新增 10 项及既有 dock、dock_release_hit、theme_center_layout、theme_persistence_integration、app 30 项，共 **40/40 PASS**，无点击警告或未处理框架异常。最终 `flutter analyze --no-pub`：**No issues found**。只读复查包含最终识别器、销毁修复及新增生命周期测试，未发现阻塞。差异空白、范围、祖先关系、新增文本隐私模式与仓库本地 noreply 身份检查通过。
- 本轮仅修改 `lib/ui/navigation_dock.dart`、`test/dock_scroll_intent_test.dart` 和本进度。证据位于忽略目录 `check_out/dock-scroll/`：`baseline.log`、`baseline-horizontal.log`、中间失败日志、`all-tests-first.log`、最终 `all-tests-final.log` 与 `analyze-final.log`。复用已配置 Flutter 环境；未安装依赖、改 CI/Android/版本或构建发布 APK。
- **验收边界：** 2026-11-05 `/dev/kvm` 不存在、ADB 已连接设备数为 0。Android 模拟器/真机、真实触摸/振动/TalkBack、截图/录屏、流畅度、性能和本轮 Release 启动均 **UNVERIFIED**。未重复引导受阻模拟器，未将 Widget 测试当作视觉验收。阶段一/二设备门槛、阶段四/五和既有番茄钟跨进程多键结算风险保留；历史阶段一 APK 不包含阶段二/三改动，不交付最终 Beta。
- 当前线性继承无合并冲突；将来修改 Dock 须保留首指归属、逐指仲裁、取消/销毁及最终 Up 命中，不能覆盖未合并分支。下一轮从本分支最终 HEAD 继续，先 Fetch 并核对设备条件，仅推进**Dock 可中断回弹与快速连续操作**：先用受控 Widget 验证松手回弹、父级 selectedIndex 更新与下一次按下是否发生跳变/重复动画；只有复现缺陷才最小修改。此项尚未验收，不预先宣称存在 Bug 或已修复；本轮到此停止。

## 前轮模块：Dock 松手命中与最终索引（代码/Widget 回归完成）

- 先复用既有 Dock 状态机、几何映射与测试，不重新实现已完成的跟手逻辑。新增受控 harness 将回调选择真实回传 `selectedIndex`（旧 dock_test 的局部 harness 只更新文字），通过 Flutter 事件分发发送 PointerDown/Move/Up，而非调用生产私有回调。
- 旧版基线 **1/1 FAIL**：400 逻辑像素宽 Dock，最后 Move 位于 local x=199，Up 位于 x=201，回调返回索引 1 而非实际松手单元格的索引 2。原因是拖动松手路径只使用上次 Move 存入的 `_position.round()`，忽略 Up 最终坐标。此证据来自 Widget 合成输入，未声称实际手机已复现。
- `lib/ui/navigation_dock.dart` 仅调整 `_onUp`：拖动态先用最终 Up 坐标和当前几何更新指示器连续位置，所有松手统一通过 `g.indexForDx` 计算目标，再沿用既有回弹。保留单指归属、重复选择抑制、取消行为和触觉调用。Down/Move、弹簧参数、外部状态更新、布局与玻璃代码逐字保持，没有修改业务模块、数据、主题存储或任何构建/发布配置。
- `test/dock_release_hit_test.dart` **7/7 PASS**：正反跨单元格边界；100/200/300 精确边界与两端出界的原夹取行为；偏移位置、浮动/非浮动与 DPR=3；固定左边界的宽度 400→300 变化后按当前几何松手；第二指 Up/Cancel 不接管与主指 Cancel 不提交；重复选中无新增回调/触觉。逐项核对回调、受控 `selectedIndex` 和最终指示器中心；触觉仅验证平台方法调用次数，未宣称真实振动体验。
- 既有 dock、theme_center_layout、theme_persistence_integration、app **23/23 PASS**，本轮共 **30 项不同测试通过**。首次静态检查仅提示新测试的多余 gestures 导入，删除该导入后 `flutter analyze --no-pub`：**No issues found**。独立只读复查无新增阻塞，差异空白、新增文本隐私模式和仓库本地身份检查通过。
- 本轮文件仅 `lib/ui/navigation_dock.dart`、`test/dock_release_hit_test.dart`、本进度。证据保存在忽略目录 `check_out/dock-release/`：`baseline.log`、`release-tests-final.log`、`existing-regressions.log`、`analyze-first.log`、`analyze-final.log`。复用现有 Flutter 环境，没有安装依赖、构建 APK、调整 Shader 或新增工作流。
- **验证边界：** 本轮 `/dev/kvm` 仍不存在、ADB 已连接设备数为 0，未重复模拟器引导。Android 模拟器/真机、实际触摸/振动/TalkBack、截图/录屏、流畅度及本轮 Release 启动均 **UNVERIFIED**。宽度测试保持左边界固定，不等于任意屏幕旋转/组件重定位已验收；不宣称重复弹簧或所有手势问题已修复。阶段一/二视觉门槛、阶段四/五和既有番茄钟跨进程多键结算风险继续保留；现存阶段一 APK 不包含本轮及阶段二代码，不交付最终 Beta。
- 当前线性继承无合并冲突；后续 Dock 修改须保留已有单指/取消机制、当前 Up 命中及先前 P0/主题修复，不覆盖未合并分支。下一轮从本分支最终 HEAD 继续并先 Fetch，只推进**主题预览列表纵向滚动经过 Dock 的手势归属**：先在真实 ThemeCenterPage Widget 中验证纵向拖动是否意外改变预览选项（当前 Raw Listener 仅判断横向位移，是待复现风险）；若复现，再最小处理取消/选择规则并保留横向拖动。本轮未处理该项，不提前宣布修复。之后再独立验证可中断回弹与其他阶段三任务，设备验收仍不可跳过。

## 前轮模块：主题设置保存反馈（代码/Widget 回归完成）

- 阶段二有限只读核对确认：已记录的四模块布局、表单/详情和删除反馈均有对应代码；主题中心仍只显示即时预览，写入失败只有 FlutterError 诊断，用户没有失败提示或显式重试入口。真实 ThemeCenterPage/ThemeStore 基线 **1/1 FAIL**：StateError 诊断、深色预览、原模拟磁盘保持及一次写入断言通过，失败点是没有保存错误提示。没有将其误报为原磁盘丢失，也没有重做既有修复。
- `lib/theme/theme_store.dart` 仅增加 `ThemeSaveStatus`、公开只读 `saveStatus` 与 `retrySave()`：用户修改后即时标记待保存，保留 250ms 防抖、原串行队列、JSON/存储 Key、读取竞态保护和 dispose 最后写入。写入成功/失败只在对应 revision 仍最新时发布结果，旧请求不能覆盖新选择的待保存状态；实际排队写入开始时恢复 saving。
- 显式重试仅 failed 时可入队，先同步设 saving 再通知，连续点击不重复排队；沿用队列开始时的最新设置快照，不回放过时预览。状态变化在未销毁时通知，销毁后不通知且已排队保存继续；保留原 FlutterError 诊断，不隐藏存储失败。读取错误处理没有扩大修改。
- `lib/pages/theme_center.dart` 在 SafeArea 内、设置列表外增加底部反馈：待保存显示“正在保存主题设置…”，失败显示“主题设置保存失败，当前预览尚未保存。”和“重试保存”。长列表滚动时仍可访问错误，失败时允许继续选主题，沿用主题语义色、字号与 Tokens。状态归属全局 Store，离开主题中心再返回仍可重试；成功后反馈消失。全部设置控件、预览、动画与诊断组件逐字保持，未修改 Dock、Shader 或业务仓库。
- `test/theme_store_test.dart` 既有 **9 项保留**，新增 **6 项**，共 **15/15 PASS**：旧写入成功/失败不能盖住新待保存状态、false/异常显式重试及连续调用去重、失败后新选择仍按原防抖保存、状态监听再更新、结果监听安排销毁后不再通知与最终重试。首次 14 PASS / 1 FAIL 是测试监听器内 `expect` 与 pump 的异步守卫冲突，改用 `expectSync` 保留相同断言后通过；未为此修改生产逻辑。
- `test/theme_save_feedback_test.dart` **7/7 PASS**：真实页面 false/异常保留原磁盘与业务数据并重试/重新读取、连续真实选择防抖、重复实际点击重试及更新版本等待、旧失败不误报新预览、退出/重进保留错误、320×568/2× 字号/安全区下滚至列表底部仍能看到错误与重试。诊断按具体类型验证，未屏蔽 FlutterError 或调用生产私有回调。首轮虽 7 PASS，但日志有一次浅色选项在屏外的点击警告；未将其当作充分证据，已补目标可见定位、中间选择断言，并将点击警告设为测试失败，最终 7 PASS 且无点击警告。
- 既有 theme_center_layout、theme_persistence_integration、app、dock **23/23 PASS**，本轮共 **45 项不同测试通过**。`flutter analyze --no-pub`：**No issues found**。差异空白、新增文本隐私模式和仓库本地身份检查通过。仅修改上述两个生产文件、两个测试文件和本进度。证据在忽略目录 `check_out/theme-save/`：`baseline.log`、`store-tests-first.log`、`store-tests.log`、`feedback-tests-first.log`、`feedback-tests-final.log`、`existing-regressions.log`、`analyze-final.log`。
- **运行边界：** 本轮只检查到 `/dev/kvm` 不存在、ADB 已连接设备数为 0，没有重试软件引导或安装依赖。Android 模拟器/真机、真实触摸/TalkBack、截图/录屏、视觉、性能和本轮 Release 启动均 **UNVERIFIED**。未构建 APK；现存阶段一 APK 不含阶段二代码，不交付最终 Beta。进程被终止时异步最终保存仍不保证完成，既有番茄钟跨进程多键结算风险保留。
- 当前线性继承无合并冲突；后续改 ThemeStore 必须保留 PR #10 的原加载竞态、防抖/串行和 dispose 修复，以及本轮按 revision 的状态与重试。阶段二有限核对未发现需要先处理的其他明确小模块，但设备视觉验收仍未完成。下一轮从本分支最终 HEAD 继续、先 Fetch：设备条件未变化时按用户授权推进**阶段三 Dock 点击命中与索引映射**一个独立模块，先复用 `test/dock_test.dart` 及现有状态机，再用真实 Widget 输入复现未覆盖问题，只修证据支持的缺口，不重写既有实现。阶段一/二视觉门槛保留，不据此宣布通过；本轮不开始 Dock 修改。

## 前轮模块：日程删除失败反馈（代码/Widget 回归完成）

- 旧版真实 SchedulePage 删除基线 **1/1 FAIL**：平台返回 false 后，原对象、完整字段及模拟磁盘均保持，但页面没有错误提示或重试入口。本次基线只证明反馈缺失，不将其误报为数据已丢失或日志已确认异常外抛。
- `lib/pages/schedule_page.dart` 等待既有 `repo.remove`；删除期间显示“正在删除日程…”，锁定该日程的编辑、详情与删除，重复实际触摸仅提交一次；其他记录仍可操作。失败显示“删除失败，请重试。”和“重试删除”，不修改仓库、存储 Key/JSON、日期/时间规则或原数据。
- 日程按日期过滤会移除卡片，因此 pending ID 与失败记录对象保存在现有页面 State。切换日期再回来仍保持待删除锁定或可重试错误；离屏重建也不丢状态，不需要卡片 keepAlive。初次删除和重试实时核对对象身份，后续编辑或同 ID 替换使旧重试失效。错误清理检查全部仓库记录，不仅当前日期。
- 先排队的编辑可能更改日期或替换对象；删除随后失败时绑定实际剩余的已保存版本，不自动切换选中日期。用户选择该记录的新日期后可重试。编辑/详情仅限制待删除状态，保留旧卡片回调按 ID 读取最新记录的原有行为。
- 卡片仅增加状态展示与错误区域，错误到达已挂载卡片时按 mounted、当前错误、RenderBox/attached/hasSize 检查滚动最近列表；离屏或切日返回时错误仍可访问，不推动外层 PageView。页面真正销毁后不更新 UI，已入队写入继续执行。
- `test/schedule_delete_feedback_test.dart` **12/12 PASS**：false/异常保留完整事件/其他记录/模拟磁盘并重试和空态；本行锁定/重复实际触摸/其他记录排队编辑；主动关闭编辑后再删除的队列顺序；先编辑替换或移动日期、再删除失败仍可重试；成功编辑清除旧失败；重建前旧删除/重试与同 ID 替换保护；页面销毁成功/失败；离屏往返；320×568/2× 字号；跨日期 pending/错误保留与其他日期不受影响。全部使用合成数据，无异常屏蔽、断言跳过或调用生产私有回调。
- 新测试首次 **11 PASS / 1 FAIL** 为测试辅助方法试图纵向寻找横向日期栏外的首个 chip；改为定位实际目标日期 chip 后真实点击，最终 **12 PASS**，未为此调整生产代码。既有 schedule_page、schedule_editor、schedule_detail、schedule_save_feedback、schedule_update、editor_sheet、repos、repos_persistence、app **69/69 PASS**，最终共 **81 项不同测试通过**。`flutter analyze --no-pub`：**No issues found**。独立只读复查无新增阻塞，差异空白、新增文本隐私模式和仓库本地身份检查通过。
- 本轮文件仅 `lib/pages/schedule_page.dart`、`test/schedule_delete_feedback_test.dart`、本进度。详情、日期条、编辑入口和完整编辑器逐字保持；卡片时间/标题/备注样式保持。日志仅存忽略目录 `check_out/schedule-delete/`：`baseline.log`、`feedback-tests-first.log`、`feedback-tests-final.log`、`existing-regressions.log`、`analyze-final.log`。复用现有 Flutter 环境，未修改依赖、Android、CI、版本或环境配置，没有构建/发布 APK。
- **限制：整页真正销毁后，本地错误和重试意图不保留；已入队写入继续，失败时既有仓库保留原记录。** 不保证进程终止后的操作。既有番茄钟跨进程多键结算风险保留。Android 模拟器/真机、真实触摸/TalkBack、UI 截图/录屏、性能和本轮 Release 启动均 **UNVERIFIED**；现存阶段一 APK 不含阶段二代码，不交付最终 Beta。
- 当前线性继承无合并冲突；未来修改 schedule_page/进度须保留本轮跨日期反馈及既有编辑/详情/P0 保护，不覆盖未合并分支。下一轮从本分支最终 HEAD 继续，先 Fetch 防重复，进行**阶段二收尾核对**：对照本文件已完成的四模块与主题中心内容、现有代码/测试核对剩余设计与验收项，只补实际缺口，不重复已完成的编辑/删除反馈。设备条件未变时不重复软件模拟器引导，保留图标/UI 真机验收阻断；确认没有可独立推进的阶段二缺口后，再按既定顺序进入阶段三 Dock 点击命中与索引映射，不能据此宣布阶段一/二视觉验收通过。

## 前轮模块：重要日删除失败反馈（代码/Widget 回归完成）

- 旧版真实 DaysPage 删除基线 **1/1 FAIL**：平台返回 false 后，原记录及模拟磁盘已由既有仓库正确保留，但页面未处理 StateError，也没有错误提示或重试入口。没有将其误报为现有仓库删除数据丢失。
- `lib/pages/days_page.dart` 仅将重要日列表行改为保存少量删除状态的 StatefulWidget，并提供按 ID 读取当前记录的私有回调。等待既有 `repo.remove` 时显示“正在删除重要日…”，同步锁定本行编辑、详情和删除，重复触摸只提交一次；其他记录保持可用。失败保留原数据，显示“删除失败，请重试。”和“重试删除”。
- 初次删除和重试实时核对当前对象身份，记录编辑/替换后旧按钮不能删除新版记录。删除失败绑定当时仓库中仍存在的版本：若之前排队的编辑已成功替换原对象，删除随后失败，错误与重试仍跟随已保存的新版本；更晚的编辑或同 ID 替换才撤销旧重试。保留原队列规则，没有引入仓库待更新表或改变数据模型。
- 待删除或失败行通过 keepAlive 保留本地反馈，滚出列表返回后可重试。错误定位仅滚动最近列表，保留 mounted、当前对象、RenderBox/attached/hasSize 检查，离屏未布局时不强制滚动。页面销毁后不更新 UI，已入队删除继续执行。
- `test/days_delete_feedback_test.dart` **10/10 PASS**：false/异常保留 ID、日期、公历/农历重复、其他记录及磁盘并重试；最近日期主卡/最后记录空态更新；本行锁定/重复实际触摸/其他记录排队编辑；主动关闭编辑器后编辑成功或失败再删除；两次独立阻塞验证编辑成功替换对象、随后删除失败仍可重试；成功编辑清除旧重试；重建前旧删除/重试及同 ID 替换保护；销毁成功/失败；离屏往返；320×568/2× 字号可达。全为合成数据，无异常屏蔽、跳过断言或直接调用生产私有回调。
- 既有 days_page、days_editor、days_detail、days_save_feedback、days_update、lunar、editor_sheet、repos、repos_persistence、app **72/72 PASS**；最终共 **82 项不同测试通过**。`flutter analyze --no-pub`：**No issues found**。独立只读复查无新增阻塞，差异空白、新增文本隐私模式和仓库本地身份检查通过。
- 本轮文件仅 `lib/pages/days_page.dart`、`test/days_delete_feedback_test.dart`、本进度。Hero、日期/农历、倒计时、详情和编辑器逐字保持；父页面仅增加当前记录读取回调，仓库、存储 Key/JSON、排序/重复规则不变。日志仅存忽略目录 `check_out/days-delete/`：`baseline.log`、`feedback-tests-final.log`、`existing-regressions.log`、`analyze-final.log`。复用现有 Flutter 环境，未改依赖、Android、CI、版本或环境配置，没有构建/发布 APK。
- **限制：页面真正销毁后，本地删除失败提示和重试意图不保留，但已入队删除继续；失败时既有仓库保留原记录。** 不保证进程终止后的操作，keepAlive 成本尚未设备测量。日程删除失败反馈与既有番茄钟跨进程多键结算风险保留。Android 模拟器/真机、真实触摸/TalkBack、UI 截图/录屏、性能和本轮 Release 启动均 **UNVERIFIED**；现存阶段一 APK 不含阶段二代码，不交付最终 Beta。
- 当前线性继承无合并冲突；后续修改 days_page/进度须保留本轮删除反馈及先前编辑/详情/P0 保护，不覆盖未合并分支。下一轮从本分支最终 HEAD 继续，先 Fetch 防重复，只处理阶段二**日程删除失败反馈**：先以平台 false/异常复现原删除回调，再增加明确错误和安全重试，保留日期导航、详情、时间校验及已有保存行为；覆盖先排队编辑、再删除的完成顺序。之后核对阶段二剩余验收，不跳过设备验证。

## 前轮模块：学习任务删除失败反馈（代码/Widget 回归完成）

- 旧版真实 StudyPage 删除基线 **1/1 FAIL**：平台返回 false 后，原任务、子任务及模拟磁盘已由现有仓库正确保留，但页面未处理 StateError，也没有失败提示/重试入口。没有将其误报为现有仓库删除数据丢失。
- `lib/pages/study_page.dart` 的任务卡现在等待既有 `repo.remove`，删除期间显示“正在删除任务…”并同步锁定当前任务的勾选、编辑、删除，重复实际触摸只发出一次删除。其他任务仍可操作，其写入沿用原队列，删除成功或失败后均能继续。
- 失败显示“删除失败，请重试。”和“重试删除”，保留任务原数据。删除入口及重试实时核对当前任务对象与仓库状态，成功编辑、替换或删除后同 ID 新建会使旧重试失效。新的完成状态操作和删除意图互相取代旧失败重试，避免错误动作混淆；不改变原删除行为或添加无关交互。
- 复用既有卡片 keepAlive 与局部错误区域；仅抽取同一卡片的错误定位方法，保留 mounted、当前失败状态、RenderBox/attached/hasSize 检查和最近列表滚动限制。离屏待删除/失败可返回重试，页面销毁后不再更新 UI；已入队写入继续执行。
- `test/study_delete_feedback_test.dart` **10/10 PASS**：false/异常保持完整任务/子任务/磁盘并重试；最后任务成功删除后的真实空态；等待期间控件锁定/重复实际触摸；删除成功或失败时其他任务排队写入；编辑/完成状态保存与删除互斥；两类失败意图互相替换；成功编辑及重建前旧重试/同 ID 替换保护；页面销毁成功/失败；离屏往返；320×568/2× 字号错误和重试可达。夹具全部为合成数据，无真实用户数据操作、异常屏蔽、跳过断言或私有回调调用。
- 既有 study_page、study_editor、study_goal_editor、study_save_feedback、study_completion_feedback、study_update、editor_sheet、repos、repos_persistence、app **81/81 PASS**；最终共 **91 项不同测试通过**。`flutter analyze --no-pub`：**No issues found**。独立只读复查无新增阻塞，差异空白、新增文本隐私模式和仓库本地身份检查通过。
- 本轮文件仅 `lib/pages/study_page.dart`、`test/study_delete_feedback_test.dart`、本进度。父页面回调、目标设置、任务编辑器及卡片元数据展示逐字保持；仓库、存储 Key/JSON、完成状态与日期规则未改。日志仅在忽略目录 `check_out/study-delete/`：`baseline.log`、`feedback-tests-final.log`、`existing-regressions.log`、`analyze-final.log`。复用现有 Flutter 环境，未改依赖、Android、CI、版本或环境配置，没有构建/发布 APK。
- **限制：页面真正销毁后，本地删除失败提示和重试意图不保留，但已入队删除继续；失败时现有仓库保留原任务。** 不保证进程终止后的操作，keepAlive 成本尚未设备测量。重要日/日程删除失败反馈与既有番茄钟跨进程多键结算风险保留。Android 模拟器/真机、真实触摸/TalkBack、UI 截图/录屏、性能和本轮 Release 启动均 **UNVERIFIED**；现存阶段一 APK 不含阶段二代码，不交付最终 Beta。
- 当前线性继承无合并冲突；后续修改 study_page/进度须保留本轮删除反馈、完成状态与先前编辑/P0 保护，不覆盖未合并分支。下一轮从本分支最终 HEAD 继续，先 Fetch 防重复，只处理阶段二**重要日删除失败反馈**：先以平台 false/异常复现原删除回调，再增加明确错误和安全重试，保护已有日期/农历规则、详情/编辑及保存行为。日程删除反馈与设备验收后续独立处理。

## 前轮模块：学习完成状态保存反馈（代码/Widget 回归完成）

- 旧版真实 StudyPage 主任务勾选基线 **1/1 FAIL**：平台返回 false 后产生未处理 StateError，原任务内存完成状态已改变，磁盘仍是旧值。基线只证明 false 路径；最终同时覆盖主任务/子任务的返回 false 和抛出异常。
- `lib/pages/study_page.dart` 的任务卡改为保留少量本地保存状态的 StatefulWidget；主任务/子任务勾选只改变独立深拷贝草稿，复用既有 `StudyRepo.update` 串行写入，成功后才确认复选框、统计与内存状态。失败显示“完成状态保存失败，请重试。”和“重试保存”，原任务及子任务对象、原始磁盘保持不变。
- 保存期间锁定当前任务的勾选、编辑和删除，显示既有保存提示，重复触摸只提交一次；其他任务仍可操作并排队保存。重试保留本次意图，新的勾选取代旧失败意图；成功编辑/替换任务时清除旧重试，任务/子任务身份与当前失败草稿的实时检查防止旧回调误改新记录。主任务和子任务仍独立完成，不添加联动规则。
- 仅待保存或失败的卡片通过 keepAlive 保留本地状态，滚出列表再返回可继续重试；错误只定位当前列表，不推动外层 PageView。新增离屏测试真实发现初稿在错误区域未布局时调用 ensureVisible 的断言（首次 10 PASS / 1 FAIL）；已增加 RenderBox/attached/hasSize 检查，未布局时保留错误供返回后查看。最终真实滚动往返及重试通过，未屏蔽异常。
- `test/study_completion_feedback_test.dart` **11/11 PASS**：四种失败路径及重试、原对象/磁盘/独立完成状态保持、当前任务锁定/重复实际触摸/其他任务排队、连续操作最终值、替换失败意图、成功编辑后不回放旧草稿、重建前点击旧重试与同 ID 替换保护、页面销毁后的成功/失败、离屏保存失败及往返重试、320×568/2× 字号错误与操作可达。使用合成数据和独立缓存/模拟磁盘。
- 既有 study_page、study_editor、study_goal_editor、study_save_feedback、study_update、editor_sheet、repos、repos_persistence、app **70/70 PASS**，共 **81 项不同测试通过**。既有编辑回归仅调整一处“磁盘仍被阻塞时其他任务已完成”的乐观内存预期：现在应保持旧值并处于待保存状态，释放写入后的成功/磁盘断言全部保留。最终 `flutter analyze --no-pub`：**No issues found**。
- 独立只读复查无新增阻塞，差异空白、新增文本隐私模式和仓库本地身份检查通过；目标设置、任务编辑器和数据仓库未改。存储 Key/JSON、完成状态对应关系、日期/重复规则与现有卡片布局保留，仅增加保存失败反馈区域。
- 本轮文件：`lib/pages/study_page.dart`、`test/study_completion_feedback_test.dart`、`test/study_save_feedback_test.dart`、本进度。证据仅在忽略目录 `check_out/study-completion/`：`baseline.log`、`feedback-tests.log`（含离屏布局失败）、`feedback-tests-final.log`、`existing-regressions.log`、`analyze-final.log`。复用现有 Flutter 环境，未改依赖、Android、CI、版本或环境配置，没有构建/发布 APK。
- **限制：页面真正销毁后，本地失败提示和未成功保存的勾选意图不保留，但已入队写入继续；失败仍保留原始完成状态。** 不保证进程终止后的保存，keepAlive 成本尚未设备测量。各模块删除失败反馈与既有番茄钟跨进程多键结算风险保留。Android 模拟器/真机、真实触摸/TalkBack、UI 截图/录屏、性能和本轮 Release 启动均 **UNVERIFIED**；现存阶段一 APK 不含阶段二代码，不交付最终 Beta。
- 当前线性继承无合并冲突；后续修改 study_page/进度须保留本轮完成状态反馈及先前编辑/P0 保护，不覆盖未合并分支。下一轮从本分支最终 HEAD 继续，先 Fetch 防重复，只处理阶段二**学习任务删除失败反馈**：先以平台 false/异常复现原删除回调未捕获 Future 的问题，再在原任务保留时提供明确反馈和安全重试，保留完成状态与编辑写入的互斥行为。重要日/日程删除反馈与设备验收后续独立处理。

## 前轮模块：日程新增/编辑保存反馈（代码/Widget 回归完成）

- 旧版真实 SchedulePage 基线 **1/1 FAIL**：平台写入返回 false，未处理的 StateError 从 `_edit` 冒出，表单已关闭且原记录内存标题被失败草稿修改。基线仅证明 false 路径；最终测试同时覆盖返回 false 和异常。
- `lib/data/repos.dart` 仅增加 9 行 `ScheduleRepo.update`：提交时冻结完整日程快照，沿用原串行队列，在执行时按 ID 查找，写入成功后才替换内存；缺失记录拒绝更新，原对象、其他记录及原始磁盘在失败时保持。存储 Key/JSON、模型及共用仓库实现不变。
- `lib/pages/schedule_page.dart` 编辑器直接等待新增/更新，失败保留标题、日期、开始/结束时间及备注草稿，显示可重试错误；保留 ID、原标题/备注 trim 与空备注 null 规则、日期范围和时间先后校验。保存时锁定文本、日期/时间选择、清除结束时间及保存/取消按钮，防止重复提交。错误提供 liveRegion 并滚动可见；异步选择器及反馈均检查挂载。
- 保存成功且编辑路由仍为当前路由时才返回保存日期，页面据此切换选中日期。失败或取消不切换日期。入口按 ID 读取最新对象，忽略已删除记录与非当前页面的重复入口，防止旧卡片回调打开过时数据。原页面布局、日期条、详情、卡片及删除路径逐字保持，不引入额外待更新状态或更改共用 Sheet。
- **明确限制：系统返回、遮罩和拖动仍可主动关闭待保存表单；已入队写入继续，但关闭后的草稿和本地错误提示不保留。** 主动关闭后，旧写入完成不能误关新表单或跳转当前日期；不能据此保证进程终止后的保存。
- `test/schedule_save_feedback_test.dart` **10/10 PASS**：新增/编辑 × false/异常的完整草稿、内存/磁盘保留与重试；成功后日期导航；待保存控件锁定和重复实际触摸；返回/遮罩/真实拖动 × 成功/失败时不影响新表单或选中日期；取消、已删除记录保护、旧卡片在重建前点击读取最新对象或忽略删除、320×568/2× 字号/键盘下错误及操作可达。首次测试有一处 Tooltip 被当作 IconButton 的定位错误，修正测试定位后通过，未为此修改生产逻辑。
- `test/schedule_update_test.dart` **5/5 PASS**：false/异常保持原对象/内存/磁盘并可重试、排队增改删与草稿隔离、删除保护及队列继续可用、快速更新最终完整值/空结束时间和备注/日期过滤及磁盘重读。使用合成数据与独立缓存/模拟磁盘，无异常屏蔽、跳过断言或直接调用生产私有回调。
- 既有 schedule_page、schedule_editor、schedule_detail、editor_sheet、repos、repos_persistence、app、days_update、study_update **65/65 PASS**；最终共 **80 项不同测试通过**。`flutter analyze --no-pub`：**No issues found**。独立只读复查无新增阻塞，差异空白、新增文本隐私模式和仓库本地身份检查通过。
- 本轮文件：`lib/data/repos.dart`、`lib/pages/schedule_page.dart`、`test/schedule_save_feedback_test.dart`、`test/schedule_update_test.dart`、本进度。日志仅存忽略目录 `check_out/schedule-save/`：`baseline.log`、`feedback-tests-final.log`、`repo-tests.log`、`existing-regressions.log`、`analyze-final.log`。复用现有 Flutter 环境，未改依赖、Android、CI、版本或环境配置，没有构建/发布 APK。
- **Android 模拟器/真机、真实触摸/TalkBack、UI 截图/录屏、性能与本轮 Release 启动均 UNVERIFIED。** 现存阶段一 APK 不含阶段二代码；阶段二与最终 Beta 未完成。既有番茄钟跨进程多键结算风险、学习任务勾选及各模块删除失败反馈继续保留，本轮不扩展。
- 当前线性继承无合并冲突；未来集成须保留本轮日程更新及已有重要日/学习任务/P0 修复，不能覆盖共享 `repos.dart` 解决冲突。下一轮从本分支最终 HEAD 继续，先 Fetch 防重复，仅处理阶段二**学习主任务与子任务勾选保存失败反馈**：现有卡片先修改完成状态再调用 `repo.save()`，先复现 false/异常，再处理失败反馈/状态恢复及快速操作顺序，保留刚完成的编辑保护、子任务对应关系与布局。其他删除反馈和设备验收后续独立完成。

## 前轮模块：学习任务编辑保存反馈（代码/Widget 回归完成）

- 旧版真实 StudyPage 基线 **1/1 FAIL**：平台写入返回 false 时，未处理的 StateError 从 `_editTask` 冒出，表单已关闭，内存标题已被失败草稿修改。基线只证明 false 路径；最终回归同时覆盖返回 false 和抛出异常。
- `lib/data/repos.dart` 仅在 StudyRepo 增加 `update` 与按 ID 统计的待更新状态。完整任务及嵌套子任务先深拷贝，沿用既有串行队列，在执行时按 ID 查找，写入成功后发布新内存对象；拒绝恢复已删除记录，失败不污染原任务及子任务。多个排队编辑的计数在 finally 释放，失败不会提前解锁仍有后续编辑的任务。
- `lib/pages/study_page.dart` 编辑器等待写入成功后关闭，失败保留草稿并显示可见的重试提示。保留 ID、主任务完成状态、子任务删除/重命名/新增后的完成对应关系、空白过滤、日期/重复规则和已有布局。缺失任务提示重新打开并禁用保存；等待时锁定全部草稿控件，重复触摸只提交一次。错误 liveRegion 与帧后滚动均检查挂载。
- 独立复查还实际复现了本轮初稿的关联竞态：主动关闭待保存编辑后，底层卡片勾选旧对象，后续编辑替换对象会丢失该次勾选（`completion-race.log`）。最终只在该任务待更新时禁用主/子任务勾选、编辑和删除，显示“正在保存任务…”，其他任务保持可用。所有回调实时检查待更新状态与对象仍在仓库中，防止状态变化或替换完成但尚未重建时的旧回调修改失效对象。此处是同一保存路径的必要防护，没有重构仓库或任务模型。
- `test/study_save_feedback_test.dart` **10/10 PASS**：false/异常保留原内存和磁盘、草稿重试、子任务完成对应及日期/重复规则、全部控件锁定/重复实际触摸、返回/遮罩/真实拖动关闭后旧请求不误关其他任务的新表单、取消、已删除任务保护、320×568/2× 字号/键盘可达。新增关联竞态回归验证主动关闭后的锁定、其他任务可用、成功/失败后恢复勾选并落盘；另在更新后不 pump 的旧卡片窗口实际点击，确认不写入失效对象，重建后的操作正常保存。
- `test/study_update_test.dart` **6/6 PASS**：失败原对象/子任务/磁盘不变及重试、深快照隔离、排队增改删、删除保护、连续更新最终值和重读、同任务多请求且首请求失败的状态生命周期。原竞态直接修改对象的临时测试被实际页面锁定回归替代，失败证据保留，未通过跳过断言掩盖问题。
- 既有 study_page、study_editor、study_goal_editor、editor_sheet、repos、repos_persistence、app、days_update **59/59 PASS**；最终共 **75 项不同测试通过**。`flutter analyze --no-pub`：**No issues found**。独立只读复查无新增阻塞，差异空白、新增文本隐私模式和仓库本地身份检查通过。学习目标编辑器逐字保持；共用仓库、原存储 Key/JSON 和其他模块未改。
- 本轮文件：`lib/data/repos.dart`、`lib/pages/study_page.dart`、`test/study_save_feedback_test.dart`、`test/study_update_test.dart`、本进度。证据仅在忽略目录 `check_out/study-save/`：`baseline.log`、`completion-race.log`、`feedback-tests-final.log`、`repo-tests.log`、`existing-regressions-final.log`、`analyze-final.log`。复用已配置的 Flutter 环境，未改依赖、Android、CI、版本或设置草稿，没有构建/发布 APK。
- **限制：系统返回、遮罩和拖动仍可主动关闭待保存表单；已入队写入继续，关闭后的草稿与本地错误提示不保留。** 本轮未处理正常卡片勾选/删除自身的持久化失败反馈，也不保证进程终止后的保存。既有番茄钟跨进程多键结算风险保留。Android 模拟器/真机、真实触摸/TalkBack、UI 截图/录屏、性能和本轮 Release 启动均 **UNVERIFIED**；现存阶段一 APK 不含阶段二修改，不交付最终 Beta。
- 当前线性继承无合并冲突；历史分支共享 `repos.dart`，未来集成须保留任务更新/交互防护、之前的重要日更新及 P0 修复，不能覆盖文件解决冲突。下一轮从本分支最终 HEAD 继续，先 Fetch 防重复，只推进阶段二**日程编辑保存失败反馈**：先复现平台 false/异常，保留日期/时间校验、ID、备注及现有详情/编辑布局，再最小修复草稿和失败反馈。其余数据反馈及设备验收继续保留，不在本轮扩展。

## 前轮模块：重要日新增/编辑保存失败反馈（代码/Widget 回归完成）

- 旧版真实 DaysPage 基线 **1/1 FAIL**：编辑后平台写入返回 false，出现未处理 StateError，表单已关闭，内存标题被失败草稿修改，而磁盘仍为原记录。基线只证明 false 路径；最终回归同时覆盖返回 false 和抛出异常。
- `lib/data/repos.dart` 仅增加 9 行 `DaysRepo.update`：先冻结编辑快照，沿用现有串行写入队列，在执行时按 ID 查找并替换，落盘成功后才发布内存状态。保留排在前面的新增/删除，拒绝重新创建已删除记录；调用方后续修改草稿不改变已排队快照。未改共用仓库实现、原存储键/JSON 或其他模块 API。
- `lib/pages/days_page.dart` 的编辑器等待新增/更新成功后再关闭，失败显示“保存失败，请重试。”并保留草稿。移除先关闭表单再修改原记录/保存的路径；保留记录 ID、日期与周年/农历规则。缺失记录提示重新打开并禁用保存，避免复活已删除数据。
- 保存期间同步锁定重复提交、名称/日期/重复开关与保存/取消按钮；异步返回检查挂载与当前路由，旧请求不会关闭替代表单。错误区域提供 liveRegion 并滚动到可见位置。原卡片、详情、倒计时、日期计算、日期范围及既有表单布局保持，没有调整共用 Sheet 的退出手势。
- **明确限制：系统返回、遮罩和拖动仍可主动关闭待保存表单；已入队写入继续执行，关闭后的草稿及本地错误提示不保留。** 失败不会污染原记录内存或磁盘；这不等于阻止退出、取消写入或保证进程终止后的保存。
- `test/days_save_feedback_test.dart` **9/9 PASS**：新增/编辑的 false 与异常、草稿重试及字段/其他记录不变、等待期间重复触摸与控件锁定、返回/遮罩/真实拖动关闭后旧请求成功或失败不影响新表单、取消、已删除记录保护、320×568/2× 字号/键盘下错误和操作可达。
- `test/days_update_test.dart` **5/5 PASS**：false/异常保留原内存与磁盘并可重试、队列中的新增/更新/删除、调用方快照隔离、删除后拒绝旧编辑且队列可继续使用、快速连续更新最终值及落盘重读。平台夹具有独立缓存与模拟磁盘，全部使用合成数据。
- 既有 days_page、days_editor、days_detail、editor_sheet、lunar、repos、repos_persistence、app **58/58 PASS**；共 **72 项不同测试通过**。最终 `flutter analyze --no-pub`：**No issues found**。独立只读复查无新增阻塞，差异空白、新增文本隐私模式和仓库本地身份检查通过。未以屏蔽异常、跳过断言或直接调用生产私有回调取得通过结果。
- 本轮文件：`lib/data/repos.dart`、`lib/pages/days_page.dart`、`test/days_save_feedback_test.dart`、`test/days_update_test.dart`、本进度。日志保存在忽略目录 `check_out/days-save/`：`baseline.log`、`feedback-tests-final.log`、`repo-tests.log`、`existing-regressions.log`、`analyze-final.log`。复用现有环境，未修改依赖、Android、CI 或版本，没有构建/发布 APK。
- **Android 模拟器/真机、真实触摸/TalkBack、UI 截图/录屏、性能和本轮 Release 启动仍 UNVERIFIED。** 现存阶段一 APK 不含阶段二修改；阶段二及最终 Beta 未完成。既有番茄钟跨进程多键结算风险保留。当前线性继承无合并冲突；历史分支共享 `repos.dart`，未来集成须保留本轮 DaysRepo 更新方法及已有 P0 修复，不能覆盖文件解决冲突。
- 下一轮从本分支最终 HEAD 继续，先 Fetch 防重复，仅处理阶段二**学习任务编辑保存失败反馈**：`StudyPage._editTask` 仍在编辑器关闭后修改原任务并调用 `repo.save()`。先用平台 false/异常复现，再最小处理草稿与失败反馈；保留完成状态与子任务对应关系、ID、日期/重复规则和现有布局。日程编辑保存反馈、设备验收与后续三阶段仍待完成，本轮不继续扩展。

## 前轮模块：番茄钟时长设置保存反馈（代码/Widget 回归完成）

- 旧版真实 FocusPage 基线 **1/1 FAIL**：点击“增加短休息”，平台在第二个设置键返回 false，产生未处理 StateError，页面没有保存失败提示或重试入口。基线日志仅证明 false 路径；最终测试另覆盖异常路径。
- `lib/pages/focus_page.dart` 三个设置回调改用捕获失败的异步保存方法，保留当前选择；显示“正在保存时长设置…”或“时长设置未能全部保存，请重试。”。重试沿用现有 `saveSettings()` 保存四个键的完整当前快照，不将部分写入伪装成成功或在内存中假装整体回滚。既有仓库排队机制、存储 Key/格式及 API 不变。
- 新请求递增版本，只由最新请求更新反馈；连续调整仍可操作，旧失败/成功不能盖掉新请求的等待状态。重试入口有同步防重检查。异步返回与帧后错误定位检查 mounted/版本，设置小分组保持挂载，错误仅滚动当前列表，避免推动外层页面导航。
- 计时引擎、开始/暂停/恢复/重置、会话结算、时长 1–180 边界及运行时专注时长锁定均保持；原专注空闲改值后的 `_reset` 调用不变。控制器/计时器绘制及设置行布局未重做，仅增加保存反馈并将设置区作为一个列表项。
- `test/focus_settings_feedback_test.dart` **8/8 PASS**：平台 false/异常保留选择并重试；最后一个键失败且前三键真实落盘；完整四键重试/等待最后写入及重复点击；三个时长连续修改的排队顺序和最新状态；页面销毁后的成功/失败无异步 UI 异常；320×568/2× 字号错误与重试可达；运行/暂停会话和历史不被休息时长修改重置。使用真实 Services/仓库/SharedPreferences 缓存和独立的平台模拟磁盘，无异常屏蔽或直接调用生产私有回调。
- 既有 focus_page_layout、focus_restore_ownership、focus_recovery、focus_session_persistence、focus_persistence_integration、focus_session_load、focus_settlement、focus_completion、focus_clear_retry、repos_persistence、repos、app 测试 **78/78 PASS**；共 **86 项不同测试通过**。最终 `flutter analyze --no-pub`：**No issues found**。独立只读复查无新增阻塞，计时引擎和控件代码逐字比对、差异空白、新增文本隐私模式及仓库本地身份检查通过。
- 本轮文件仅 `lib/pages/focus_page.dart`、`test/focus_settings_feedback_test.dart`、本进度。证据在忽略目录 `check_out/focus-settings/`：`baseline.log`、`feedback-tests-final.log`、`existing-regressions.log`、`analyze-final.log`。首次新测试误把 Tooltip 当 IconButton，已修正定位后全数通过，未修改生产逻辑来迎合测试。复用现有环境，未改依赖、Android、CI 或版本，未构建/发布 APK。
- **限制：四键写入不是原子事务，重试前可能部分落盘；页面真正销毁后，本地保存错误提示不保留，但已入队写入继续执行。不能据此保证进程终止后的完整设置恢复。** 既有番茄钟跨进程多键结算风险仍未解决。Android 启动器、真实触摸/TalkBack、视觉/录屏、性能及真机仍 **UNVERIFIED**；现存阶段一 APK 不含本轮 UI，阶段二及最终 Beta 未完成。
- 下一轮从本分支最终 HEAD 继续，先 Fetch 防重复，仅处理阶段二遗留的**重要日编辑保存失败反馈**：当前 `DaysPage._edit` 在表单关闭后才写入，失败时无法在原表单重试；先以平台 false/异常复现，再最小处理草稿、失败反馈及编辑内存状态，保留已完成的表单/详情布局和日期规则，不重做仓库架构。其他表单反馈及设备验收继续保留。当前线性继承无合并冲突；后续改 focus_page/进度时须保留本轮反馈和 P0 修复。

## 前轮模块：日程只读详情（代码/Widget 回归完成）

- 原代码只有日程卡片点击编辑，没有独立详情。本轮补齐既定阶段二视图，不声称修复未复现的旧布局问题。`lib/pages/schedule_page.dart` 每张卡片新增具名“查看详情”按钮，原卡片点击编辑和删除按钮保持。
- 详情沿用共用可滚动 Sheet 与统一 Tokens，展示标题、原有 `timeLabel`、日期及完整备注，保留换行和原空格；空备注显示“暂无备注”，无结束时间明确显示“未设置结束时间”，不推算不存在的结束时间、时长或跨日规则。窄屏大字号纵向排列操作，沿用浅/深/纯黑主题、字体与标题语义。
- 浏览、关闭、返回或遮罩退出不写入数据；“编辑日程”关闭详情后进入原编辑器。详情按 ID 响应仓库变更，事件移到其他日期仍更新展示，删除后提示缺失并撤销编辑入口；转入编辑前检查 mounted 并再次查找记录。入口检查当前路由，连续坐标触摸不会叠加多层弹窗。
- `test/schedule_detail_test.dart` **8/8 PASS**：指定记录只读及多种关闭不改存储；00:00–23:59/仅开始时间及 null/空/多行备注；浏览保持选中日期；连续触摸详情/编辑入口；实际日期选择器编辑、取消及保存重读保留 ID/时间/其他记录并切换到保存日期；详情响应日期/标题/时间/备注更新及删除；320×568、2× 字号长内容真实指针滚动与操作可达；浅/深/纯黑与字体继承。合成夹具使用真实 Services/仓库和模拟 SharedPreferences，无异常屏蔽、直接调用生产私有回调或跳过测试。
- 既有 schedule_page、schedule_editor、editor_sheet、repos、repos_persistence、app 测试 **46/46 PASS**；共 **54 项不同测试通过**。最终 `flutter analyze --no-pub`：**No issues found**。独立只读复查无新增阻塞；确认原编辑器、保存回调和日期导航代码逐字不变，差异空白、新增文本隐私模式及仓库本地身份检查通过。
- 本轮文件仅 `lib/pages/schedule_page.dart`、`test/schedule_detail_test.dart`、本进度。最终证据在忽略目录 `check_out/schedule-detail/`：`detail-tests-final.log`、`existing-regressions.log`、`analyze-final.log`。复用现有 Flutter 环境，没有改存储 Key/JSON、数据模型、依赖、Android、CI 或版本，没有构建/发布 APK。
- **Android 启动器、真实触摸/TalkBack、UI 截图/录屏及性能仍 UNVERIFIED。** 未重复受阻模拟器引导；现存阶段一 APK 不含本轮 UI，阶段二及最终 Beta 尚未完成。既有番茄钟跨进程多键结算风险未解决，原编辑表单保存失败反馈也未在本轮扩展。
- 下一轮从本分支最终 HEAD 继续，先 Fetch 防重复，仅推进阶段二遗留的**番茄钟时长设置保存反馈**：`lib/pages/focus_page.dart` 三个时长回调修改内存后丢弃 `saveSettings()` Future，旧进度已明确保留此缺口。先用平台 false/异常复现，再最小处理失败反馈及恢复，保留既有计时器、设置行布局和会话引擎，不重做已完成模块。随后继续阶段二验收收敛。当前线性继承无合并冲突；后续修改 schedule_page/进度时保留详情、原编辑器与 P0 修复，不覆盖未合并分支。

## 前轮模块：重要日只读详情（代码/Widget 回归完成）

- 原代码只有卡片点击编辑，没有独立详情。本轮为既定阶段二补齐视图，不声称修复未复现的旧布局问题。`lib/pages/days_page.dart` 每行增加具名“查看详情”按钮，原卡片点击编辑和删除按钮保留，说明文案同步更新。
- 详情复用原 `_Hero`、倒计时、日期计算和共用可滚动 Sheet；按统一 Tokens 展示原始日期、可用的原始农历、重复方式，年度重复另列下次日期。区分原始记录与下一次发生日期，不重新实现公历/农历算法。窄屏大字号使用纵向按钮，沿用主题颜色/字体、标题及字段语义。
- 浏览、关闭或返回不写入数据；“编辑重要日”关闭详情后进入原编辑器。按 ID 响应仓库更新，记录被删除时显示缺失提示并移除编辑入口；转入编辑前再次查找并检查页面仍挂载，避免使用失效对象。详情入口检查当前路由，真实快速连续触摸不产生多层弹窗。
- `test/days_detail_test.dart` **8/8 PASS**：指定记录只读与关闭/返回不改存储；今天/未来/过去倒计时；原始与下次日期及公历/农历重复；连续触摸详情/编辑入口；编辑取消与保存重读保留 ID、重复规则和其他记录；详情响应仓库更新/删除；320×568、2× 字号长标题真实指针滚动及操作可达；浅/深/纯黑主题与字体继承。合成夹具使用真实 Services/仓库与模拟 SharedPreferences；未直接调用生产私有回调、屏蔽异常或跳过测试。
- 既有 days_page、days_editor、editor_sheet、lunar、repos、repos_persistence、app 测试 **50/50 PASS**；共 **58 项不同测试通过**。最终 `flutter analyze --no-pub`：**No issues found**。独立只读复查无阻塞；确认原编辑器及保存回调、Hero/倒计时/日期展示代码逐字不变，差异空白、新增文本隐私模式和仓库本地身份检查通过。
- 本轮文件仅 `lib/pages/days_page.dart`、`test/days_detail_test.dart`、本进度。最终证据在忽略目录 `check_out/days-detail/`：`detail-tests-final.log`、`existing-regressions.log`、`analyze-final.log`。测试编写中一次在路由已遮挡后继续用 finder 点击的警告，已改为真实重复坐标触摸并验证，无生产异常。复用现有 Flutter 环境，未改存储 Key/JSON、依赖、Android、CI 或版本，没有构建/发布 APK。
- **Android 启动器、真实触摸/TalkBack、UI 截图/录屏及性能仍 UNVERIFIED。** 未重复受阻模拟器引导；现存阶段一 APK 不含本轮 UI，阶段二及最终 Beta 尚未完成。本轮没有新增跨午夜自动刷新，也未改变既有农历边界策略；既有番茄钟跨进程多键结算风险仍未解决。
- 下一轮从本分支最终 HEAD 继续，先 Fetch 防重复，仅推进阶段二**日程详情视图**一个小模块，保留已有创建/编辑/删除、时间校验、备注与数据；随后核对阶段二剩余项并补设备验收。当前线性继承无合并冲突；未来修改 days_page 或进度时保留本轮只读详情及原编辑器/P0 修复，不覆盖未合并分支。

## 前轮模块：学习目标编辑弹窗（代码/Widget 回归完成）

- 修改前从真实 StudyPage 打开弹窗，空白保存会关闭弹窗而不是提示修改；期望保留输入的基线 **1/1 FAIL**，记录在 `baseline.log`。代码检查另发现旧实现先关闭再 await 写入，失败不能在原表单重试，临时控制器没有销毁。没有把修改后的失败模拟日志当作旧版复现证据。
- `lib/pages/study_page.dart`：仅替换学习目标弹窗入口并新增私有状态组件。复用现有卡片圆角、边距和 52dp 控件 Tokens；可滚动标题/内容、多行目标输入、主题字体/色彩继承，操作区沿用原生自适应 OverflowBar。保留原提示、trim/非空规则、`seq.study.goal` 存储格式与仓库 API。
- 空名显示“请输入学习目标”，保留弹窗并聚焦定位；有效输入清除错误。保存先同步锁定及快照，再等待仓库成功才关闭，期间禁用编辑/按钮并阻止返回或遮罩取消；false/异常显示通用“保存失败，请重试。”，保留草稿供重试，不暴露原始错误。未开始保存时取消、返回、遮罩仍不写入。控制器与 FocusNode 随组件销毁，mounted/current-route 检查避免旧异步完成关闭替代页面。
- `test/study_goal_editor_test.dart` **8/8 PASS**：空名纠正与 trim 重读；取消/返回/遮罩不落盘及重开还原；平台 false/异常保持原始磁盘与内存并重试；延迟双击仅一次写入、保存期间退出受阻；销毁后的异步完成不误关替代 UI；320×568/2× 字号/280px 键盘下真实指针滚动可达输入、错误和操作，包括延迟“保存中…”状态；浅/深/纯黑与 serif 字体。使用真实 Services/仓库/SharedPreferences 缓存和平台边界模拟磁盘，任务 JSON 保持不变；无异常屏蔽、直接调用生产回调或跳过测试。
- `test/study_page_test.dart` 仅更新保存按钮类型及空白保持弹窗的断言，保留取消、存储与重读验证。study_page、study_editor、repos_persistence、repos、app 既有测试 **39/39 PASS**；共 **47 项不同测试通过**。最终 `flutter analyze --no-pub`：**No issues found**。独立只读复查无阻塞；确认目标弹窗以外的生产代码逐字不变，差异空白、新增文本隐私模式与仓库本地身份检查通过。
- 本轮文件仅 `lib/pages/study_page.dart`、上述两个测试、本进度。证据在忽略目录 `check_out/study-goal/`：`baseline.log`、`goal-tests-final.log`、`existing-regressions.log`、`analyze-final.log`；`false-after.log` 是新代码的检查，不是旧版基线。复用已配置 Flutter 环境，没有安装依赖、改工作流、构建 APK 或发布版本。
- **Android 启动器、真实键盘过渡、触摸/TalkBack、UI 截图/录屏及性能仍 UNVERIFIED。** 未重复受阻模拟器引导，现存阶段一 APK 不包含本轮 UI。阶段二和最终 Beta 尚未完成；既有番茄钟跨进程多键结算风险未解决。已提交的写入不会因外部强制销毁页面而取消，本轮仅防止完成回调误关替代页面。
- 下一轮从本分支最终 HEAD 继续，先 Fetch 防重复，仅推进阶段二**重要日详情视图**一个小模块：当前卡片点击直接编辑，尚无独立详情；保留原编辑/删除入口、周年/农历计算、ID 和数据持久化，不重做已完成卡片/编辑器。随后补日程详情及设备验收。当前线性继承无合并冲突；未来修改 study_page 或进度时须保留既有 P0 和本轮保存反馈，不能覆盖未合并分支。

## 前轮模块：学习任务快捷新增表单（代码/Widget 回归完成）

- 真实 ShellPage 基线确认：320×568、280px 模拟键盘下，旧 Sheet 仍位于 y=304–568，低于键盘顶部 y=288；延迟写入期间连续点击产生两次真实平台模拟写入；写入返回 false 时异常未在表单内处理。旧日期 ListTile 还触发“有色 DecoratedBox 遮住 Material ink”框架断言。新测试另定位 2× 字号时入口品牌栏横向溢出 49px，没有将这些 Widget 证据冒充 Android 实测。
- `lib/shell.dart`：快捷新增按任务信息/截止日期分组，复用 Design Tokens，提供任务名校验聚焦、可独立清除的日期、明确取消和自适应操作区。使用局部 Material 承载控件，Sheet 外侧避让键盘，保留原 SnapSheet 控制器、停靠点及拖动/滚动算法；有限表单保持挂载，错误可滚动定位。
- 保存前同步锁定并快照任务，阻止快速重复提交；写入异常或 false 导致的仓库失败显示通用错误，保留输入并允许重试，不输出原始异常或用户数据。成功锁持续到关闭动画；异步返回检查 mounted，已销毁表单的旧写入不能关闭后来打开的新表单。控制器/FocusNode 正常销毁，日期范围、trim、可选子任务和 JSON/Key 不变。
- 必要的入口适配仅将 `_BrandBar` 两段文字放入受约束 Wrap：窄屏大字可换行，保留真实系统文字缩放、Logo 和设置按钮。没有修改 Dock、Sheet 手势算法、数据仓库或其他业务模块。
- `test/quick_add_test.dart` 新增 **10/10 PASS**：空名纠正、取消不落盘/重开重置、日期取消/选择/清除及字段重读、false/异常失败保留原存储并重试、延迟写入双击防重、旧表单待写入时关闭重开不误关新表单、320×568/280px 键盘下 1×/2× 字号实际指针拖动可达、品牌缩放与设置命中边界、浅/深/纯黑主题继承。使用真实 Services/仓库/SharedPreferences 缓存及平台边界模拟磁盘，未直接调用生产回调、屏蔽异常或跳过测试。
- 既有 sheet、dock、study_page、repos、repos_persistence、app 测试 **44/44 PASS**；共 **54 项不同测试通过**。品牌栏修改后额外重跑其中 dock/app **13/13 PASS**，不重复计数。最终 `flutter analyze --no-pub`：**No issues found**。独立只读复查无阻塞，差异空白、新增文本隐私模式及仓库本地身份检查通过。
- 本轮文件仅 `lib/shell.dart`、`test/quick_add_test.dart`、本进度。证据保存在忽略目录 `check_out/quick-add/`：`baseline.log`、`baseline-keyboard.log`、`shell-2x-diagnostic.log`、`final-tests.log`、`existing-regressions.log`、`shell-regressions-final.log`、`analyze-final.log`。未改依赖、Android、CI、Release 或版本。
- **未运行 Android 模拟器/真机，未产生真实 UI 截图、录屏、性能数据或本轮 APK。** 真实键盘过渡、触摸/TalkBack 和视觉仍待验收；没有重复受阻的软件引导。现存阶段一 APK 不含阶段二 UI；启动器验收与既有番茄钟跨进程多键结算风险继续保留，阶段二及最终 Beta 未完成。
- 保存按钮触发后，既有返回/拖动关闭仍可关闭表单，已提交写入可能继续完成；本轮只保证不误关新表单，不声称可取消底层写入。真实设备体验与异步失败时关闭后的反馈仍需后续验收。
- 下一轮从本分支最终 HEAD 继续，先 Fetch 防重复，仅处理阶段二**学习目标编辑 Dialog**一个小模块，核对 `lib/pages/study_page.dart` 的目标保存/取消与窄屏大字号行为；之后继续详情及设备验收。当前线性继承无合并冲突；未来修改 shell 或进度时须保留本轮保存防重、键盘适配及既有 P0 修复，不覆盖未合并分支。

## 前轮模块：日程编辑表单分组与日期时间操作（代码/Widget 回归完成）

- 修改前真实页面基线 **2/2 PASS**：新建/编辑表单在 320×568、2× 文字、280px 模拟键盘下控件与保存可达；实际时间选择器输入相同/更早结束时间后，保存禁用且原 JSON 不变，改为较晚时间可保存。没有复现旧布局溢出或失效的时间校验，不宣称修复不存在的缺陷。
- `lib/pages/schedule_page.dart`：仅 `_EventEditorState` 改动，按“日程信息 / 日期与时间”分组，复用卡片圆角、间距和按钮高度 Tokens。日期/时间条目分层显示标签与值，提供合并按钮语义；结束时间清除按钮独立命中并命名。备注支持 2–4 行输入，保存仍 trim，空白备注仍写 null。
- 增加明确取消入口、空标题“请输入标题”错误及聚焦/滚动定位；有效输入清除错误。窄屏/大字号纵向放置操作按钮，较宽视口并排。时间错误继续禁用保存，另提供 liveRegion 反馈；严格结束时间 > 开始时间、默认 09:00、未设结束时间、2020 年至 `DateTime(2100)` 的日期范围均保留。新增 FocusNode 正常销毁，日期/时间异步选择和帧后定位检查 mounted。
- EventEditorState 之前的页面、日期导航、事件卡片和保存回调逐字不变；未改模型、数据仓库、存储 Key/JSON、ID 或排序，没有新增跨日/冲突处理规则。
- `test/schedule_editor_test.dart` 新增 **9/9 PASS**：新建/编辑窄屏大字号键盘操作和保存取消；相同/更早结束时间禁用且不落盘，再修正保存；日期选择取消/确认及边界；开始/结束选择取消/确认/独立清除；取消保持原 JSON，保存保留 ID/其他记录并重读多行备注；空名错误可见且获焦；浅/深/纯黑主题字体与颜色。均从真实页面操作，使用合成夹具，无直接调用回调、异常屏蔽或跳过测试。
- 既有 editor_sheet、schedule_page、repos、repos_persistence、app 测试 **37/37 PASS**；共 **46 项不同测试通过**。最终 `flutter analyze --no-pub`：**No issues found**。独立只读复查无阻塞，差异空白/新增文本隐私模式/仓库身份检查通过。
- 本轮文件仅 `lib/pages/schedule_page.dart`、`test/schedule_editor_test.dart`、本进度。证据仅在忽略目录 `check_out/schedule-editor/`：`agent-baseline.log`、`agent-final-first.log`、`existing-regressions.log`、`analyze-final.log`。未改其他模块、依赖、Android、CI、Release 或版本。
- **未运行 Android 模拟器/真机，未产生真实 UI 截图、录屏、性能数据或本轮 APK。** 真正键盘动画、触摸/TalkBack、选择器大字号与视觉仍待设备验收；没有重复已知受阻的软件引导。现存阶段一 APK 不含阶段二 UI；图标启动器与既有番茄钟跨进程多键结算风险继续保留。阶段二及最终 Beta 尚未完成。
- 下一轮从本分支最终 HEAD 继续，先 Fetch 防重复，处理阶段二**学习任务快捷新增表单**一个小模块，核对 `lib/shell.dart` 的 `_SheetQuickAdd`，保留既有任务/子任务/日期保存与物理 Sheet 的手势归属；之后补学习目标/详情及设备验收。当前线性继承无合并冲突；未来修改 schedule_page 或进度时保留本轮及 P0 修复，不覆盖未合并分支。

## 前轮模块：学习任务编辑表单与子任务状态保留（代码/Widget 回归完成）

- 修改前用真实 StudyPage → 编辑弹层复现数据缺陷：三个子任务完成状态为 `[true, false, true]`，删除第一项并保存，剩余状态应为 `[false, true]`，旧代码实际写成 `[true, false]`，基线测试 1/1 FAIL。原因是只删除文字控制器，保存时仍按原列表索引取完成状态。没有把静态推测或布局代码存在当作验证证据。
- `lib/pages/study_page.dart`：仅 `_TaskEditorState` 改动。为每个子任务创建独立的文字/完成状态副本，保存按各自副本取值，取消不修改仓库对象。稳定行 key 与引用副本的回调避免删除后输入状态错位；TextFormField 自行管理并销毁控制器，不再在删除回调中提前 dispose 仍挂载的输入框控制器。新增子任务默认未完成，空子任务仍按原规则过滤，保持存储 Key/JSON 不变。
- 表单按“任务信息 / 重复规则 / 子任务”分组，沿用卡片、边距、按钮高度 Tokens；子任务字段提供序号标签、删除名称和已完成提示。截止日期与清除按钮独立命中，保留原 2020 年至 `DateTime(2100)` 日期范围；异步返回检查 mounted。每天/每周/不重复仍只编辑原 repeatLabel，没有新增重复调度逻辑。
- 增加明确取消入口及空名称错误“请输入任务名称”，聚焦并滚动到名称框，修正后清除提示；维持原 trim/非空规则。窄屏/大字号操作区纵向排列，较宽视口并排。TaskEditorState 之前的 StudyPage、卡片、学习目标、保存回调逐字不变；shell 快捷新增、模型、数据仓库和任务完成行为未改。
- `test/study_editor_test.dart` 新增 **9/9 PASS**：删除首项保留存活完成状态；删除正在输入的中间项后内容/状态、空项过滤与新增未完成；取消保持全部偏好、重开还原且保存保留主任务 ID/done 与其他记录；日期选择取消/确认/清除和重复标签重读；空名错误在键盘上方可见并获焦；320×568、2× 字体、280px 模拟键盘下各操作与保存取消可达；浅/深/纯黑三种主题继承。夹具均为合成数据，未屏蔽框架异常。
- 既有 editor_sheet、study_page、repos、repos_persistence、app 测试 **37/37 PASS**；共 **46 项不同测试通过**。最终 `flutter analyze --no-pub`：**No issues found**。测试开发中修正了懒列表未构建编辑按钮的定位及输入框自动滚动等待，不删除功能断言；独立只读复查无阻塞，差异空白/新增文本隐私模式/仓库身份检查通过。
- 本轮文件仅 `lib/pages/study_page.dart`、`test/study_editor_test.dart`、本进度；未改其他模块、依赖、Android、CI、Release 或版本。证据仅在忽略目录 `check_out/study-editor/`：`baseline-subtask-flags.log`、`editor-tests-final.log`、`existing-regressions.log`、`analyze-final.log`。
- **未运行 Android 模拟器/真机，未产生真实 UI 截图、录屏、性能数据或本轮 APK。** 真实键盘动画、触摸/TalkBack、日期选择器大字号与视觉仍待设备验收；没有重复已知受阻的软件模拟器引导。现存阶段一 APK 不包含阶段二 UI；图标启动器与既有番茄钟跨进程多键结算风险继续保留。不能据本轮结果宣布阶段二或最终 Beta 完成。
- 下一轮从本分支最终 HEAD 继续，先 Fetch 防重复，处理阶段二**日程编辑表单分组与日期/时间操作布局**一个完整小模块，保留时间校验、备注、保存取消和数据。之后补快捷新增、学习目标/详情及设备验收。当前线性继承无合并冲突；未来修改 study_page 或进度时保留本轮子任务状态关联和 P0 修复，不覆盖未合并分支。

## 前轮模块：重要日编辑表单分组与反馈（代码/Widget 回归完成）

- 修改前先运行真实 DaysPage → 编辑弹层基线：320×568、2× 文字、280px 模拟键盘场景可以操作日期/重复选项并保存，没有复现溢出。本轮属于既定视觉统一与反馈完善，不声称修复不存在的布局故障。原空名称保存仅静默返回、没有明确取消入口，这两项缺口已补齐。
- `lib/pages/days_page.dart`：仅 `_DayEditorState` 改动，按“基本信息 / 重复规则”分组，复用现有卡片圆角、边距与按钮最小高度 Tokens；日期与农历说明分层，标题及日期入口有语义，开关保持原生交互。窄屏/大字号纵向安排保存和取消，较宽视口并排；沿用既有键盘安全区与可滚动编辑弹层，未新建共享框架。
- 空名称仍按原 trim/非空规则拒绝保存，新增“请输入名称”反馈，并聚焦/滚动到输入框；输入有效名称后清除反馈。取消返回 null，不写入仓库。新增 FocusNode 正常销毁，帧后滚动与日期选择异步返回均检查 mounted。
- 日期选择的初始日期、`DateTime(1920)` 至 `DateTime(2100)` 边界、公历/农历周年开关及 `lunarRepeat = _repeat && _lunar` 保持。DayEditorState 之前的 DaysPage、保存回调、卡片代码逐字不变；无存储 Key/JSON、ID、排序、农历计算或仓库逻辑变更。
- `test/days_editor_test.dart` 新增 **8/8 PASS**：真实页面入口的 2× 文字/键盘操作和保存取消可达；日期选择取消及实际确认后重读；农历开关随周年开关显隐及保存门控；编辑保留 ID/其他字段且取消保持原始 JSON；空名错误位于键盘上方、输入框获焦、修正后可保存；浅/深/纯黑三种主题字体和颜色继承。夹具均为合成数据，未屏蔽框架异常。
- 既有 editor_sheet、days_page、repos、repos_persistence、app 测试 **38/38 PASS**；共 **46 项不同测试通过**。最终 `flutter analyze --no-pub`：**No issues found**。首次分析在测试文件编写中报告三个临时未使用 import，完整测试完成后最终分析通过。独立只读复查无阻塞，差异空白/新增文本隐私模式/仓库提交身份检查通过。
- 本轮文件仅 `lib/pages/days_page.dart`、`test/days_editor_test.dart`、本进度；没有修改其他模块、持久化、Dock、Shader、依赖、Android、CI 或 Release。证据仅存忽略目录 `check_out/days-editor/`：`baseline-layout.log`、`editor-suite-final.log`、`existing-regressions.log`、`analyze-final.log`。
- **未运行 Android 模拟器/真机，未产生真实 UI 截图、录屏、性能数据或本轮 APK。** 真正键盘动画、触摸/TalkBack、日期选择器大字号与视觉仍待设备验收；没有重复已知受阻的软件模拟器引导。现存阶段一 APK 不包含阶段二 UI；阶段一启动器与既有番茄钟跨进程多键结算风险继续保留。不能据本轮结果宣布阶段二或最终 Beta 完成。
- 下一轮从本分支最终 HEAD 继续，先 Fetch 防重复，处理阶段二**学习任务编辑表单分组与窄屏/大文字布局**一个完整小模块，保留子任务、日期/重复、完成状态、保存取消及原校验；之后继续日程编辑/详情及设备验收。当前线性继承无合并冲突；未来修改 days_page 或进度时须保留本轮和 P0 修复，不覆盖未合并分支。

## 前轮模块：主题设计中心分组与基础布局（代码/Widget 回归完成）

- 真实 ThemeCenterPage 的窄屏基线复现预览标题、色彩摘要、装饰性 Dock 缩略图及长诊断信息溢出；320×568、2× 文字下预览标题右溢 49px、色彩摘要右溢 172px。另复现首次创建/切换玻璃设置时共享通知器同步通知正在构建的其他组件，引发构建期间 setState 错误。均使用合成夹具，无真实用户数据。
- `lib/pages/theme_center.dart`：复用 ModulePage 的 720dp 最大宽度与统一边距、卡片 Tokens 和 Material 分组；标题/选项/色彩提供名称、选中及禁用语义，装饰缩略图不重复朗读。色彩摘要、风格入口、预览标题和诊断值可换行，文字缩放纳入分组；预览按实际宽度缩放、Dock 缩略图按自然布局适配。有限设置列表与实时预览保持挂载，滚出屏幕后不重置预览选中模块。
- `lib/ui/controls.dart`：仅 SectionTitle 使用统一间距与标题语义，窄屏/大字号时尾随操作独立换行；其他控件不变。十组设置及原控制回调、ThemeStore、存储键/JSON 保留；浅/深/纯黑、色彩、自定义颜色、字体、缩放、底栏、动画与玻璃选项均实际通过页面操作测试。
- `lib/ui/liquid_glass.dart`：只补共享状态/诊断通知的生命周期处理，值立即更新，构建/布局/卸载阶段的通知合并到帧末，销毁后不再通知。这是设置页可靠切换的必要依赖；表面/镜片渲染代码逐字不变，没有改 Shader、折射或降级策略，不代表阶段四完成。
- `test/theme_center_layout_test.dart` 新增 **8/8 PASS**：320×568 的 1×/2× 内容与控件可达、宽屏/安全区/返回、模式与禁用纯黑、预设/自定义色增删取消、配色、真实预览 Dock 及滚动后选中状态、字体/缩放实时继承、销毁后设置重读且业务偏好不变、浅/深/纯黑主题语义与字体。框架异常不被屏蔽。
- 相关既有测试共 **34 项 PASS**：首次组合运行 33 PASS / 1 FAIL，唯一失败为 Dock 测试仍引用旧版重要日主卡文案；`test/dock_test.dart` 只将三处旧标题匹配改为当前“新年”，保留切页前后有/无内容断言，修正后单独重跑 Dock **9/9 PASS**，其余 25 项此前已通过且相关代码未再改。故本轮 **42 项不同测试通过**，没有声称旧组合日志全绿。最终 `flutter analyze --no-pub`：**No issues found**。
- 日志仅存忽略目录 `check_out/theme-layout/`：`theme-center-tests-final.log`、`existing-regressions-final.log`（含上述旧断言失败）、`dock-regression-final.log`、`analyze-final.log`；早期 `regressions.log` 存在并行命名碰撞，不作为最终证据。独立只读复查无阻塞，差异空白/新增文本隐私模式/仓库提交身份检查通过。
- 本轮修改文件：上述三个生产文件、两个测试文件及本进度；没有改业务仓库、主题持久化、实际 Dock、Shader、依赖、Android、CI、Release 或版本。线性继承当前无合并冲突；未来修改 theme_center/controls/liquid_glass/进度时须保留已有数据安全修复及本轮通知时机处理，不能覆盖未合并分支。
- **未运行 Android 模拟器/真机，未产生真实 UI 截图、录屏、性能数据或本轮 APK。** 真实触摸/TalkBack、视觉与渲染仍 UNVERIFIED；有限列表持续挂载的成本未实测，不能宣称性能优化。现有阶段一 APK 来源仍是 `d5fb52b2336c6586b6226e2962525ad06b7ebe69`，不包含本轮 UI；阶段一启动器与既有番茄钟跨进程多键结算风险继续保留。五阶段整体未完成，不交付最终 Beta。
- 下一轮从本分支最终 HEAD 继续，先 Fetch 防重复，处理阶段二**重要日编辑表单的分组与窄屏/大文字布局**一个完整小模块，保留日期/农历/周年重复、保存取消及原数据校验。其他模块编辑/详情视图之后逐项完成；设备可用时补图标与 UI 实测，不跳过最终验收。

## 前轮模块：日程日期导航与事件卡片（代码/Widget 回归完成）

- 在真实 SchedulePage Widget 基线复现两处缺陷：320×568、2× 文本时日期选项底部溢出 **7px**；删除记录后 mock 存储已正确移除该记录并保留其他日期数据，但界面仍显示已删除事件。夹具全部是合成数据。
- `lib/pages/schedule_page.dart`：日期栏改用自然高度的横向滚动容器，保留原今天前 3 天至后 10 天的 14 日范围；每个选项提供完整年月日/星期/今天语义和原生选中状态，关闭选中勾号避免选择后宽度跳动。继承用户字体/缩放、主题语义色与既有卡片 Tokens；没有新增滚动控制器或扩展任意日期导航功能。
- 事件卡以时间、完整标题、备注分层展示，时间可换行、标题/备注不截断；卡片点击编辑和独立删除按钮保留，用记录 ID 设置稳定 key。颜色、圆角、间距沿用前轮设计体系，无新增 Tokens 或共享框架。
- 删除刷新缺陷的原因是 `repo.forDay(_day)` 位于 AnimatedBuilder 回调外，监听通知仍引用旧列表；仅将读取移入回调，删除成功后即时刷新及显示空态。原日期过滤/排序由同一仓库方法提供；`_edit` 和完整 `_EventEditor` 逐字不变，保存/删除回调、存储 Key/JSON、日期与时间校验均保持。
- `test/schedule_page_test.dart` 新增 **9/9 PASS**：大字号长内容可达、14 日标签/选择/横向滚动、排序与包含非零时刻日期的过滤、同名事件编辑/取消/存储重读、删除身份隔离及即时空态、所选未来日期的新增入口、浅/深/纯黑主题及字体。既有 editor_sheet/page_widgets、repos/repos_persistence、app/theme_persistence_integration **39/39 PASS**；最终 `flutter analyze --no-pub`：**No issues found**。日志保存在忽略目录 `check_out/schedule-cards/`。
- 本轮仅改日程页面、新测试及本进度；不触及数据仓库、其他模块、主题持久化、Dock、Shader、依赖、Android、CI 或 Release。独立只读复查无阻塞，差异/隐私与仓库提交身份检查通过。
- **未运行 Android、未产生设备截图/录屏、性能数据或本轮 APK**。真实触摸、TalkBack、视觉观感仍待验收；日期选择器和编辑器的完整视觉整理未完成。阶段一启动器及既有番茄钟跨进程结算风险仍保留，不能据本轮 Widget 结果宣布 Beta 完成。
- 下一轮从本分支最终 HEAD 继续，先 Fetch 防重复，处理阶段二**主题设计中心分组与基础布局**一个小模块，保留所有设置项、实时预览和持久化行为；之后继续编辑/详情视图及设备验收。当前为线性继承，无基线合并冲突；后续修改 schedule_page/进度时须保留数据安全修复和本轮监听刷新逻辑，不覆盖未合并代码。

## 前轮模块：学习目标、任务卡片与完成状态（代码/Widget 回归完成）

- 延续上轮尚未提交的草稿，没有重新实现该模块；已完成测试草稿的合并语义读取与句柄生命周期修正，保留所有功能断言。真实 StudyPage 基线在 320×568、2× 文本、长任务/子任务及逾期重复说明下复现 **右侧 RenderFlex overflow 795px**；夹具均为合成数据。
- `lib/pages/study_page.dart`：目标卡复用 featuredCard Tokens 与 primaryContainer 语义色，将目标正文与编辑入口分开；进度条增加“学习总进度”无障碍名称，任务/子任务总数分行展示。任务区标题改为“学习任务”，符合现有未按今天筛选的列表行为，没有改变日期过滤或排序。
- 任务卡复用卡片 Tokens；标题/复选框、可换行的截止日期/重复/逾期信息、编辑删除操作、子任务区分别排布，记录 ID 作为稳定 key。日期补全年份；完成后保留删除线及“已完成”文字，逾期判定保持原模型。原生 CheckboxListTile 让标题也可勾选并提供完整名称/选中状态；主任务和子任务继续独立完成，不联动篡改数据。
- 回归曾发现编辑按钮放在子任务之后会把入口推到屏幕外；已移到子任务列表之前，不再要求先滚完全部子任务。原编辑弹层回归随之通过，未删除断言或屏蔽点击警告。
- 目标/任务编辑方法、完整 `_TaskEditor`、进度计算逐字保持；完成状态赋值、保存/删除回调原样保留。没有改数据仓库、存储键/JSON、其他页面、主题持久化、Dock、Shader、依赖、Android、CI 或 Release。仅复用现有 Tokens，无新增底层组件。
- `test/study_page_test.dart` 新增 **9 项 PASS**，覆盖大字号长内容可达、独立完成与存储重读、进度/逾期状态、编辑/删除隔离、空态新增入口、目标更新和浅/深/纯黑主题及字体。组合针对性回归 **48/48 PASS**；`flutter analyze --no-pub`：**No issues found**。组合覆盖新增测试、editor_sheet/page_widgets、repos/repos_persistence、app 及 theme_persistence_integration。基线/最终日志保存在忽略目录 `check_out/study-cards/`；独立只读复查无阻塞，差异/隐私/身份检查通过。
- 本轮文件仅 `lib/pages/study_page.dart`、新增测试、本进度。**未运行 Android、未生成真实 UI 截图/录屏或性能测量、未构建 APK**；不能将 Widget 通过当作视觉、TalkBack 或真机验收。阶段一设备图标、后续阶段及既有番茄钟跨进程多键结算风险继续待验收/处理，不宣布 Beta 完成。
- 下一轮从本分支最终 HEAD 继续，先 Fetch 防重复，处理阶段二**日程日期导航与事件卡片**一个小模块，保留已有增删改与存储行为；学习任务编辑器、详情和主题中心完整视觉整理仍未完成。当前线性继承无合并冲突；未来修改 study_page/进度时保留原数据安全和本轮布局，不覆盖未合并分支。

## 前轮模块：番茄钟计时器与控制区自适应（代码/Widget 回归完成）

- 真实 FocusPage Widget 基线在 320×568、2× 文本、180 分钟设置下复现 **计时器底部溢出 174px、阶段选择区右侧溢出 284px**；均为合成数据，无真实用户数据。没有重复构建 APK、启动软件模拟器或读取额度。
- `lib/pages/focus_page.dart`：计时器按当前字体、字号和可用宽度测量；内容放得下时保留圆环内的 `mm:ss`，放不下时显示可换行的分钟/秒与线性进度，不缩小用户字体。数字采用字体支持的等宽数字特性；统一阶段、剩余时间、状态语义，避免重复读出进度。运行按钮文字由错误的“开始”改为“暂停”，保留原回调。
- 阶段选项、操作按钮、统计信息和设置行允许换行；设置数值不再限制为 34dp 固定宽度，增减按钮增加明确名称。统计卡复用既有圆角/间距 Tokens，颜色和字体继续继承浅/深/纯黑主题；`lib/theme/design_tokens.dart` 只追加间距、控件最小高度和计时器尺寸。
- 从枚举到 build 前的会话引擎，以及三个设置回调，逐字核对保持不变。未改存储键/JSON、数据仓库、结算逻辑、其他模块、Dock、Shader、依赖、Android、CI 或 Release。
- `test/focus_page_layout_test.dart` 新增 **7 项 PASS**：320dp 的 1×/2× 最大时长显示及页面内容可达、保留文字缩放、完整计时语义、开始/暂停/继续/重置的真实 mock 偏好内容、运行和暂停时禁止切换阶段、空闲切换及不误记历史、三种主题/字体、时长增减存储与上下限。
- 已有专注完成/恢复/清除重试/恢复所有权/会话加载与保存/结算/数据集成及应用/主题回归 **56/56 PASS**；最终 `flutter analyze --no-pub`：**No issues found**。独立只读复查无阻塞；差异、隐私与仓库提交身份检查通过。日志仅存忽略目录 `check_out/focus-layout/`。
- 本轮仅改上述两个生产文件、新测试和本进度。**没有 Android 截图、录屏、安装/启动或性能数据，没有构建本轮 APK**；设备字体、TalkBack、真实操作观感及超过 2× 字号继续待验收。本轮 Widget 结果不是视觉或真机 PASS，不宣布 Beta 完成。
- 剩余：阶段一启动器显示未验收；番茄钟跨进程多键结算风险尚未处理；本轮不改变原时长设置写入/错误反馈逻辑，也不宣称这些风险已解决。五阶段整体仍未完成。
- 下一轮从当前分支最终 HEAD 继续，先 Fetch 防重复，再处理阶段二**学习计划卡片、完成状态和进度展示**一个小模块，保留增删改、任务完成与持久化行为。后续独立补齐编辑/详情、日程和主题中心；取得设备后补图标及 UI 实测。当前线性继承无合并冲突，未来修改 focus_page/design_tokens/进度时保留本轮及 P0 修复，不覆盖前序分支。

## 前轮模块：重要日卡片与倒计时信息层级（代码/Widget 回归完成）

- 直接延续上一轮分支，未重做共用布局、图标或 P0 修复。没有重试软件模拟器、请求受限 GitHub API 或读取额度。
- 先在真实 DaysPage 的 Widget 测试复现旧界面：320×568、2× 文本、长标题和 2099 年一次性日期触发 **右侧 RenderFlex overflow 383px**。该数据为测试夹具，未接触真实用户数据。
- `lib/pages/days_page.dart`：主卡按标题、倒计时、日期/农历/重复信息分层排布；手机采用较紧凑的 display 字体层级，数字和单位允许换行，保留用户 textScaler。列表卡片把日期和删除操作从原 trailing 挤压布局中分离，长标题获得完整内容宽度；保留点击编辑、独立删除回调及 Material 按压反馈，并按记录 ID 设置稳定 key。提示文案纠正为与原行为一致的“点按删除按钮”。
- 今天统一显示“就是今天”，未来显示“还有 N 天”，过去显示“已过去 N 天”，不再呈现负倒计时；仅调整展示，不修改 daysUntil、nextOccurrence、排序或农历计算。主卡提供完整倒计时语义标签，具体 TalkBack 朗读仍待设备验证。
- `lib/theme/design_tokens.dart`：补充共用卡片圆角、内边距和宽屏数字层级阈值。颜色继续取 Theme 的 primaryContainer/onPrimaryContainer、surfaceContainerLow/onSurfaceVariant/primary；不改主题设置或存储格式。
- `test/days_page_test.dart` 新增 **10 项**回归：320dp/2× 长标题和五位数倒计时可达、今天/过去/未来语义与列表文案、编辑取消/保存后重读完整 mock JSON、删除不误触编辑且不影响其他记录、周年/农历信息与原排序、浅/深/纯黑三主题及字体继承。原 `_edit` 和 `_DayEditor` 源码逐字保留，未改模型、持久化、其他模块、Dock、Shader、CI 或依赖。
- 组合命令 `flutter test --no-pub test/days_page_test.dart test/editor_sheet_test.dart test/page_widgets_test.dart test/repos_test.dart test/lunar_test.dart test/app_test.dart test/theme_persistence_integration_test.dart --reporter expanded`：**38/38 PASS**。最终 `flutter analyze --no-pub`：**No issues found**；差异空白、提交身份、范围及隐私检查通过，独立只读复查未发现阻塞。本轮不重复完整套件/Release 构建。
- 本轮文件仅 `lib/pages/days_page.dart`、`lib/theme/design_tokens.dart`、`test/days_page_test.dart`、本进度。旧失败和新通过日志保存在忽略目录 `check_out/days-cards/`，不提交日志或二进制。
- **未执行 Android 安装/启动，未取得真实截图/录屏或性能数据，未构建本轮 APK。** 重要日卡片在真实字体/设备上的观感、TalkBack、超过 2× 字号及编辑器自身大字号布局仍待验收；重要日编辑/详情视图的完整视觉整理也未完成。阶段一启动器、后续阶段以及已知跨进程结算风险仍保留，不因此宣布 Beta 完成。
- 本轮线性继承，无基线合并冲突。未来其他分支修改 days_page 或 design_tokens 时保留已整合的持久化回调和共用 Tokens，不覆盖未合并代码。下轮从本分支最新 HEAD 继续，优先处理阶段二**番茄钟计时器与控制区布局**一个模块，保留会话引擎并验证窄屏/大字和开始、暂停、继续操作；获得设备时补齐所有待验收项目。

## 前轮模块：四模块共用页面布局、标题和空状态（代码/Widget 回归完成）

- 延续上一轮断点，没有重复模拟器引导、安装依赖或重做弹层；当前阶段仍为二，阶段一设备图标验收继续 **UNVERIFIED**。
- `lib/theme/design_tokens.dart`：建立首组共用布局 Tokens，集中页面边距、最大阅读宽度、标题/操作间距和空状态尺寸。颜色与文字样式继续取自现有 ThemeData，不覆盖用户字体、配色、纯黑或文本缩放设置；不宣称全项目设计系统已完成。
- `lib/pages/page_widgets.dart`：新增 `ModulePage`，沿用 20/8/20/24 的窄屏边距，宽屏正文最大 720dp 且居中；通过 ListView 内边距限宽，整个视口边缘仍可滚动，没有新建滚动控制器或重复加入 Scaffold/SafeArea/Dock 留白。标题增加 header 语义，窄于 320dp 正文或标题经缩放大于 40dp 时操作区移到说明下方，常规宽度保持横排；不截断或缩小用户文字。空状态标题/说明/按钮文字居中，内容最大 360dp。
- 四页 `days_page.dart`、`focus_page.dart`、`study_page.dart`、`schedule_page.dart` 仅将最外层 ListView 和重复边距替换为 ModulePage，内部卡片、排序、计时器、回调和数据逻辑不变。逐字核对前轮 `showEditorSheet` 保持不变；未改 lib/data、主题持久化、导航/Shader、依赖、CI 或 Release 配置。
- `test/page_widgets_test.dart` 新增 **9 项**回归，覆盖窄屏与 2× 字体两个独立自适应条件、标题实际无障碍语义与可点击操作、空态居中/限宽、宽屏从外侧边缘滚动至末尾、浅/深/纯黑配色与字体继承、slide/fade 切页后各页滚动位置保持。
- `flutter test --no-pub --reporter expanded`：**123/123 PASS**（本轮共用容器影响四模块，执行一次完整 Flutter 回归）。随后静态检查提示测试中的旧语义 API 已弃用，换用 flagsCollection 后仅重跑新增 **9/9 PASS**；生产代码未再改变。最终 `flutter analyze --no-pub`：**No issues found**。格式、差异空白、提交身份及新增文本隐私检查通过；独立复查无阻塞。
- 本轮文件：上述 6 个生产文件、`test/page_widgets_test.dart`、本进度文件，共 8 个。日志在忽略目录 `check_out/page-layout/`；没有新工作流、依赖、版本或产物发布。
- **未取得 Android 截图/录屏、设备启动或性能测量，没有为本轮构建 APK**。共用组件在 320dp/2× 字体下通过不代表四模块旧卡片内部的大字号布局都已适配；真实视觉与手势观感继续待验收。已知番茄钟跨进程结算风险保持记录，本轮不扩展业务修复。
- 当前分支线性继承上一轮，无基线合并冲突。后续修改 page_widgets、四页或进度文件时保留本轮布局与既有持久化修复，禁止覆盖未合并代码。下轮从此分支最新 HEAD 起步，优先做**重要日卡片与倒计时信息层级**一个模块，兼顾长标题/大字号和原编辑、删除行为；获得设备时补图标及 UI 实测，最终 Beta 前不得省略。

## 前轮模块：共用编辑弹层键盘与安全区适配（代码/Widget 回归完成）

- 当前仍无 `/dev/kvm` 或连接设备；按最新用户要求不重复上一轮软件引导、安装依赖或构建 APK，而是推进阶段二可独立验证的共用组件。阶段一的普通/主题图标、遮罩、启动器截图仍 **UNVERIFIED**。
- 实际复现旧实现：重要日真实编辑入口在 320×568 测试窗口、280px 模拟键盘占用时触发 **底部 RenderFlex overflow 104px**。原弹层只有键盘 Padding，没有滚动视口。
- `lib/pages/page_widgets.dart`：仅修改 `showEditorSheet`；滚动视口避开键盘，长表单可拖动到最后一项和保存按钮；避让顶部/左右切口及底部系统安全区，沿原 28dp 圆角裁切。保留原拖动手柄、24dp 内容边距、返回值、主题继承和业务回调。没有改数据层、存储键/JSON、任务结算、主题持久化、Dock、Shader 或构建/发布配置。
- `test/editor_sheet_test.dart`：新增 **7 项** Widget 回归。三个真实页面入口覆盖重要日新增、日程标题/备注保存、任务取消后重开和保存，重新读取 mock SharedPreferences 核对记录、ID 与子任务状态；用实际测试拖动到保存按钮。另用共用弹层测试表单覆盖 2× 字号、浅/深/纯黑主题与字体继承、键盘开关不丢输入、横屏安全区、短表单不撑满屏及取消返回 null。2× 字号证据只覆盖共用容器，不代表三个真实表单或整页的全部大字布局已验收。
- `flutter test --no-pub test/editor_sheet_test.dart test/app_test.dart test/theme_persistence_integration_test.dart test/sheet_test.dart --reporter expanded`：**18/18 PASS**；包含新增 7 项和既有 11 项启动 Widget、主题/数据集成与物理 Sheet 回归。`flutter analyze --no-pub`：**No issues found**。差异空白、提交身份和新增文本脱敏检查通过。独立只读复查未发现生产改动阻塞问题；测试中一次过宽文本 finder 已收窄并重跑通过。
- 首次静态分析因默认分析器缓存目录只读失败；核对 analyzer 源码后，使用其官方 `ANALYZER_STATE_LOCATION_OVERRIDE` 指向工作目录。没有改变 HOME 或系统目录；本地激活和环境草稿已保存，草稿尚未发布。此为工具环境修复，不是应用缺陷。
- 本轮文件：`lib/pages/page_widgets.dart`、`test/editor_sheet_test.dart`、`docs/CODEX_PROGRESS.md`。前后回归与分析日志位于忽略目录 `check_out/editor-sheet/`。没有新增依赖、工作流、应用版本或公开产物，未合并 main。
- **未运行 Android 模拟器/真机，未产生实际 UI 截图、交互录屏或性能数据，未为本次 UI 提交构建 APK。** 现存阶段一 APK 来源仍是 `d5fb52b2336c6586b6226e2962525ad06b7ebe69`，不包含本轮修改，不能拿它证明本轮编辑弹层通过设备验收。
- 剩余风险：真实 Android 键盘过渡、滚动/拖动手柄的手势手感仍待实测；各真实表单内部大字号布局、四模块整体视觉仍未完成。本轮未动番茄钟跨进程多键结算风险。当前改动与既有集成基线无冲突；未来修改同一共用弹层或进度文件时须保留本轮安全区/滚动及历史进度，不能覆盖其他分支。
- 下一轮从本分支最新 HEAD 继续，先 Fetch 防重复；若设备条件仍未变化，不重试软件引导，优先做阶段二**统一页面容器/标题/空状态**这一小模块（含必要的间距/宽度 Design Tokens 与窄屏/大文字测试），保留四模块行为。获得设备后补齐阶段一和本轮弹层实际验收，最终 Beta 前不能省略。

## 前轮模块：Android 启动器实测环境与限时引导（验收阻塞）

- 起点 `ddb8732cf569e50fb42d461195bf7c3152a0374d`，仍在 `codex/visual-stage1-icons`，目标 `codex/beta-candidate`。已正常 Fetch main、Codex 分支和 PR #20 head；上述候选/main/PR #20 没有新代码。无 GitHub API/Actions 连接，未重复请求已知 CONNECT 403 接口，PR 开放状态和最新 CI 仍未知。
- 本轮只推进阶段一真实启动器运行条件；没有修改图标或应用代码，没有重新构建 APK、重跑已通过的静态资源测试、查询额度或进入阶段二。现存阶段 APK 的 SHA-256 重新核对一致，仍对应 `d5fb52b2336c6586b6226e2962525ad06b7ebe69`。
- 独立检查：ADB 可用，连接设备数 0；没有 KVM 设备，CPU 未暴露 vmx/svm。不能仅凭缺 KVM 就断言软件模拟不可行，因此通过现有官方 SDK 管理器安装 Android Emulator **37.2.12** 和 Android 33 AOSP x86_64 镜像 **revision 2**，安装退出 0，包注册及 emulator 版本检查通过。没有绕过代理、校验或安装系统级软件。
- 创建专用空白 AVD（720×1280、320dpi、2GiB RAM），未接触用户设备或数据。首次命令因 emulator 未沿用 `ANDROID_USER_HOME` 查找 AVD 而立即退出；补充工作目录内的 `ANDROID_AVD_HOME` 后，`emulator -list-avds` 正确识别。仅修改本地激活配置，未改仓库源码。
- 随后仅做一次实际软件引导：`-accel off -gpu swiftshader -no-window -no-audio -no-boot-anim -no-snapshot`，引导上限 360 秒。ADB 初期 offline，约 220 秒起可响应；各次 `sys.boot_completed` 均未返回 `1`。采样循环约 365 秒结束并停止本次模拟器进程，没有延长上限或继续重启。
- 结束前实际采集了 Android 系统日志和服务列表；日志处于 system_server 初始化/`UpdatePackagesIfNeeded`/dexopt 阶段，已采集片段无 `FATAL EXCEPTION` 标记。这不足以确定所有引导缓慢原因，更不是应用无崩溃的证明。不是 Runner shutdown 事件，也没有证据认定 OOM 或 Sequetra Bug；停止原因是本地验收时限。
- **APK 未安装、应用未启动、启动器截图未取得**。普通/主题图标、圆方遮罩、真机与整体阶段一继续 **UNVERIFIED**。本轮完成了环境安装与真实限时尝试，没有完成视觉验收，也没有交付最终 Beta。
- 脱敏证据在忽略目录 `check_out/icon-launcher-runtime/`：`boot-result.json`、`emulator.log`、`android-boot.log`、`android-services.txt`，另保留首次 AVD 路径错误记录。无二进制、日志或设备信息提交到 Git。仓库本轮仅更新本进度；提交 SHA 和推送结果见最终任务报告。
- 可复用环境草稿补入模拟器/镜像与 AVD 路径配置，保留原 JDK、Flutter 和构建设置；仅保存不代表发布或新环境恢复验证。**在设备或加速条件没有变化时，下轮不重复软件引导或下载。** 下一步接入可用 Android 设备，或在支持 KVM 的环境复用同源 APK 取得启动器证据；验收前不跳到阶段二。

## 前轮模块：真实 Release APK 图标静态验收（完成）

- 从 `codex/visual-stage1-icons` 的 `d5fb52b2336c6586b6226e2962525ad06b7ebe69` 继续；Fetch 后 main、候选分支、PR #20 及图标分支没有新代码。未重做图标、UI 或已完成的 P0 修复；未查询或猜测额度。
- 补齐完整 OpenJDK 21.0.12.1：从现有允许的官方 Debian security 软件源取得匹配的 JDK/JRE 包，先用系统 Debian archive keyring 验证 InRelease 签名，再逐级验证 Packages.xz 和两个包的 SHA-256。仅解包到工作目录，未改系统安装、代理、凭据或 TLS 校验；`java`/`javac` 及可复用安装步骤验证通过。Gradle 自动补齐已接受许可证的 Android Platform 35 和 CMake 3.22.1。
- 首次编译越过原 JAVA_COMPILER 缺项，遇到生成的 `GeneratedPluginRegistrant` 包含 Release 不依赖的 `integration_test`。已核对 Flutter 3.47.7 源码：`--no-pub` 会跳过平台插件重新生成。使用 `flutter build apk --release --config-only` 让 Flutter 正常更新 Release 注册文件，再继续 `flutter build apk --release --no-pub` 成功。没有手改注册文件、移除依赖或修改锁文件；这是本地生成状态问题，不是新增应用 Bug。
- **实测 APK 来源 SHA：`d5fb52b2336c6586b6226e2962525ad06b7ebe69`**。本轮仓库提交仅更新 `docs/DEVELOPMENT.md` 和本进度；后续文档 HEAD 不冒充已构建 APK 的来源。
- 实际包名 `com.coldice.xushi`，versionName `0.3.2`，versionCode `5`；54,244,569 字节。Release/AOT、R8 开启、Manifest 非 debuggable，含 arm64-v8a / armeabi-v7a / x86_64 的 libapp.so。APK SHA-256：`3a0f3585b48039f918f623a64e189203145610b87271fc27158f09c5418b94d8`。
- `apksigner verify` **PASS**；证书实际为 Android debug certificate，这是 debug 签名的 Release 模式 APK。签名指纹已保存在本地元数据；尚未与用户已安装版本比较，不保证覆盖安装兼容，也不允许清数据规避。
- 现有 `tool/verify_dex.py` 对此实际 APK 执行 **PASS**：Continuation 名称及 registrar getAll/setString 的 JNI 描述符正确。没有使用合成测试替代这项 APK 检查；应用运行中是否发生其他 JNI/启动异常仍未实测。
- 独立检查实际 APK 的 Manifest icon ID → adaptive XML → 背景/前景/monochrome 资源链，背景为 `#FFF8F9FD`。15 张 PNG（legacy/foreground/monochrome × 五档 DPI）解码后的 **826,632 个 RGBA 像素与生成资源完全一致，差异 0**。未声明 roundIcon，未引用的 round XML 被资源收缩去除；正常 adaptive 资源链完整，不因此判定缺陷。
- 证据与阶段验收 APK 保存在忽略目录 `check_out/icon-apk-acceptance/`：`apk-metadata.json`、`apk-icon-evidence.json`/`.txt`、`dex-verification.log`、脱敏构建日志、`sequetra-icon-check-0.3.2+5-d5fb52b.apk`。这是阶段一内部验收产物，**不是最终 Beta 交付**，没有上传 GitHub Release 或提交二进制到 Git。
- 没有新应用代码，复用前轮图标 6 项及静态检查结果，本轮必要验证为真实编译、签名、实际 DEX/JNI 与打包资源像素比对。未运行 Android 模拟器/真机，未取得启动器截图或录屏；安装、启动、普通/主题图标、遮罩、数据及性能仍为 **UNVERIFIED**。
- 云环境安装/启动说明已修正，避免下轮再次把 JRE 当完整 JDK，或因缓存的开发插件注册失败而重做应用修复。`install_script`/`start_skill` 环境草稿已保存，平台返回 requires_publish；尚未发布，也未验证跨环境恢复。

## 阶段一此前已完成的最小修复（不重复实施）

- `tool/generate_icons.dart`：低 DPI 输出由“1024px 母版最近邻缩小”改为各目标尺寸直接按原矢量形状进行 4×4 采样；坐标精确对齐既有 `assets/icon/icon.svg`，去掉约数偏差。仍为原时间轴、三个节点、三条横线，蓝 `#2378ED` / 青 `#24C7C4` / 背景 `#F8F9FD`，不重设计 Logo。Adaptive 前景 `scale=.80/off=.10` 不变。
- `test/launcher_icons_test.dart`：6 项回归涵盖实际生成 PNG 解码、五档 DPI 尺寸、小尺寸抗锯齿、SVG 节点/横线边界与颜色、66dp 圆形安全区、单色图标透明度与白色轮廓、自适应 XML 资源引用。
- `.github/workflows/ci.yml`：仅向既有 push/PR 路径过滤加入 `assets/icon/**` 和 `tool/generate_icons.dart`，让图标单独修改也运行既有检查；未新增工作流或改变 jobs/权限。保留 `contents: read`、隐私防护、R8/JNI 和所有已有数据/主题修复。
- `docs/DEVELOPMENT.md`：补齐本地生成/复制图标及 Sequetra label 的步骤，避免干净脚手架仍使用 Flutter 默认图标；明确 Debug 和图标资源预览不是 Release/启动器验收。
- 未改 `lib/`、已确认 SVG、版本、依赖、签名或 Release 流程，没有开始第二阶段。

## 验证证据与边界

- `flutter test --no-pub test/launcher_icons_test.dart --reporter expanded`：**6/6 PASS**；`flutter analyze --no-pub`：无问题。前轮 101 项业务测试证据保留，本轮业务代码未改，未重复全套运行。
- 真实生成资源前后对比：48px legacy 图标轮廓中部分透明像素 **4 → 68**，部分透明值种类 **1 → 7**；原 SVG 节点内边界采样由混色恢复为蓝色 `(35,120,237,255)`。这些是资源像素统计，不是帧率或启动器测量。
- 所有五档 PNG 可解码；前景与单色层 alpha 相同，非透明像素都在 66dp 圆形安全区内。已有 Adaptive XML 含背景/前景/monochrome，背景颜色正确。生成目录复制到本地 Android scaffold 后以 SDK 36 AAPT2 编译/链接成功。
- AAPT2 检查使用本地生成 Manifest 的资源测试副本（补入 package、解析 applicationName 占位）；产物 `resources.ap_` **仅是资源链接测试包，不包含应用代码，不是 Sequetra APK，不可当作安装包交付**。
- 本地 Manifest 的 `android:icon="@mipmap/ic_launcher"` 对应生成的 adaptive/legacy 资源；round adaptive XML 存在但 Manifest 未单独声明 roundIcon。普通 adaptive 图标可由启动器按圆/方遮罩显示，现有证据不支持为此盲目修改 Manifest。实际主题图标配色、系统遮罩、缓存和用户此前旧图标现象的原因尚未确认。
- 原 PNG/新 PNG、母版、像素对比 JSON 和脱敏日志保存在忽略目录 `check_out/icon-stage1/`，可作为生成资源对比，**不是应用截图或录屏**。未生成模拟应用截图；UI 截图、录屏、启动器显示与性能数据均未取得。
- 独立只读复查无阻塞；差异/隐私检查通过。生成 PNG、Android scaffold 和资源测试包不提交到 Git。

## 当前设备验收阻断（保留，不阻塞独立开发）

- 完整 JDK、阶段 APK、Android emulator 和系统镜像现已可用，不再重复安装或构建同源 APK。当前无连接设备或 `/dev/kvm`，本轮软件引导未在限时内完成；需要可用设备或硬件加速运行环境取得实际启动器证据，不要把 APK 静态资源一致性当作设备显示通过。
- 外部 GitHub 连接按本文件顶部当前源/目标分支创建或复用 Draft PR；如需通过 Actions Artifact 提供阶段验收文件，先复用匹配来源 SHA 的产物，否则使用既有非发布型 `.github/workflows/ci.yml`。禁止 `release.yml`，也不把 PR #20 的旧 SHA 当作图标或本轮 UI 证据。GitHub API 已知限制未重试，未查询新的远程运行结果。
- 设备可用后，图标验收可复用此前已核验 SHA-256 的阶段 APK；本轮 UI 必须使用包含本轮提交的实际产物。若外部 CI 提供不同 APK，重新记录实际 checkout SHA/候选 head、文件哈希与签名，不能沿用本地文件证据。PR CI 可能使用临时 merge SHA。
- 随后在 Android 启动器检查普通/主题图标、圆形/方形系统遮罩及代表性 DPI，保留真实截图；遇到旧图标先核对 APK/安装包身份与更新结果，不清除用户应用数据。此阶段构建只能用于阶段验收，不能宣布五阶段 Beta 完成。
- 最新用户允许先推进独立的阶段二开发；缺少实际设备证据的项目保持 **UNVERIFIED**，最终交付前必须补齐，不以更多脚本替代运行。
- 每轮优先一个可验证的小模块，不读取或猜测额度；完成本轮检查、提交/推送并保存进度后停止。未合并 main、未发布 Beta/Release、未更改标签/仓库可见性，也未删除用户数据。

## 历史记录（以下为旧轮次，不再作为当前任务优先级）


更新时间：2026-10-22。当前阶段：**内部 Beta 候选交付**。本轮按用户新目标停止扩大 Startup Check 修复链，复用已有修复；尚未产出候选 APK，未通过真机验收。

## 本轮 Beta 集成与交付状态

- 源分支：`codex/beta-candidate`；拟议 Draft PR 目标：`main`。未创建新 PR、未合并现有 PR、未向 main 或原开发分支推送。外部连接先查询同 head/base 的 PR，存在则复用，不重复创建。
- 本轮 Fetch 后从最新 main `bac8a5883acac65852b35dc58c3c38f8890c842c` 创建分支，以正常 merge 保留原提交依赖，整合 `codex/startup-runner-stability` 的 `c724e766e76bbf6e1a8b3903590ce19e6cb5b7dd`。没有冲突，没有覆盖文件解决冲突，没有重写既有提交。
- 集成代码提交：`e5c6f166dab7606412fbb17e90f6a040290a81df`；两个父提交依次为上述 main 和 c724。代码树与 c724 完全一致，包含已完成的 R8/JNI、数据安全、番茄钟、主题及相关回归。后续本轮提交仅更新此进度文档；最终分支 SHA 见 Git head/任务报告。
- main 的隐私补丁、CI `contents: read`、Release 日志脱敏均保留。没有本轮新增业务逻辑、UI、工作流、测试脚本、依赖或版本修改。现有候选版本 `0.3.2+5` 来自原修复链，`pubspec.lock` 与 main 一致。
- Flutter 3.47.7 / Dart 3.13.5；`flutter pub get --offline --enforce-lockfile` 成功；`flutter analyze --no-pub` 无问题；`flutter test --no-pub --reporter expanded` **101 项通过**。差异空白检查、提交身份和新增文本隐私扫描通过。这些不是 Android Release 启动证据。
- 按现有 `.github/workflows/ci.yml` 的 Android 脚手架、品牌资源和 ProGuard/R8 配置，在已提交的代码 SHA 上尝试 `flutter build apk --release --no-pub`。所有生成文件均被现有 ignore 规则排除；生成的模板测试/lint 文件已移除，脚手架引起的临时 lockfile 变化已恢复并重新验证锁定依赖。
- 初次 Gradle 下载遇到 Java DNS 解析失败；通过环境现有代理取得官方 Gradle 9.3.1 归档并验证官方 SHA-256，复用缓存后进入 Gradle 配置。仅该构建进程沿用已有代理参数，未修改系统代理、凭证或 TLS 校验，也未请求 GitHub API。
- **本轮唯一已确认的 Release 构建阻断：云环境只有 Java 21 运行时，没有 javac。** Gradle 报错 `Toolchain installation ... does not provide the required capabilities: [JAVA_COMPILER]`，退出 1，尚未进入应用编译。系统 apt 无可用 JDK 包索引；一次官方 Temurin 元数据/下载尝试发生连接 OSError，未取得可用 JDK；未保留 HTTP 状态，不能断言它是 GitHub 身份验证失败。此后停止尝试，未安装未经校验的 JDK。
- 没有候选 APK，实际包名、版本、签名指纹和 DEX/JNI 结果均 **UNVERIFIED**。按既有 CI 配置预期 applicationId `com.coldice.xushi`、versionName `0.3.2`、versionCode `5`，Release 模式/R8，使用 debug 签名证书；这不是 Debug APK，但证书须在最终产物核验，不保证能覆盖此前不同证书签名的安装。不要通过卸载/清数据规避升级验证。
- 未运行模拟器、Startup Check 或真机；首页、SharedPreferences、重启和覆盖升级均 **UNVERIFIED**。未发现新的应用 Bug。已知番茄钟跨进程多键结算原子性风险保留，本轮不扩展修复。
- 本地脱敏证据：忽略目录 `check_out/beta-candidate/` 下的 Flutter 测试日志、两次构建阶段日志、JDK 包查询日志和 `result.json`。没有上传到 GitHub Artifact，不将日志文件或二进制提交进 Git。无可用 GitHub Actions/Artifact 连接，未重复请求已确认受代理限制的 API；因此未取得与本轮 SHA 匹配的远程运行结果。
- 额度：当前没有实时剩余额度接口，不报告百分比。此轮完成集成、必要检查并保留构建失败证据后收尾，不继续其他模块。

## 下一轮唯一交付动作

由外部 GitHub 连接为 `codex/beta-candidate` → `main` 创建或复用 Draft PR，执行已有 **Sequetra CI**（`.github/workflows/ci.yml`）的 `Analyze, test and build APK` Job。候选相对 main 的 lib/test 差异匹配现有 pull_request 路径过滤；该事件不会运行仅手动触发的 tour。普通候选 push 本身不匹配 CI 的 main 分支过滤。不要触发 `release.yml`，不要求 Startup Check 全绿才能交付内部测试包。

取得成功构建后下载该运行的 **`sequetra-release-diagnostics`** Artifact 中的 `app-release.apk`，核对运行的实际 checkout SHA（PR 可能测试临时 merge SHA）、候选 head、APK SHA-256、包名/版本、签名及实际 `verify_dex.py` 结果。Artifact 可在失败时上传，必须确认 APK 和构建/DEX 步骤结果；禁止以旧 APK 或脚本单测替代。将 APK 标记“仅供内部测试，未通过真机验收”，交用户安装后停止，不发布 Release、不自动合并。现有 JDK 21 配置由 GitHub Actions setup-java 提供；本地缺失编译器不是增加 CI 修复分支的理由。

## 历史记录（以下旧轮次目标与操作不再作为本轮待办）


更新时间：2026-10-21（PR #19 真实启动验收待执行）。当前阶段：等待匹配 SHA 的真实 Actions 运行证据。本轮只核对 Git 并更新已有交接分支，不新增代码、测试脚本、CI 分支或 PR。
本文件是断点记录，不代表批准合并或实际 Android 验收通过。等待用户下一次启动后继续。

## 本轮 PR #19 验收核对与唯一下一步

- 已 Fetch main、全部开发分支及 PR #18/#19 head。PR #18 = `1fbc592464b9d27615b17c6fcab665f58caaf281`，对应 `codex/startup-evidence-gate`；PR #19 = `c724e766e76bbf6e1a8b3903590ce19e6cb5b7dd`，对应 `codex/startup-runner-stability`，用户已确认其为 Draft PR。PR #19 相对目标 `codex/startup-evidence-gate` 领先 2 个线性提交，父子关系正确；main 和原分支未变。
- PR #18/#19 已存在，禁止重复创建。沿用 PR #19：源 `codex/startup-runner-stability` → 目标 `codex/startup-evidence-gate`。旧证据校验和单 shell 修复均不重做，PR #19 待测完整 SHA 保持不变。
- 当前工具中无可用 GitHub Actions/API 连接，已知代理 CONNECT 403 没有已确认的解除信息。本轮没有重复诊断、请求被拒接口、改代理/凭证或触发 Actions；因此**不知道是否已有匹配 SHA 的 Startup Check**，不能把未知当成不存在，也不能提供新 run ID。
- 最近一条已知失败记录仍为 [39531226731](https://github.com/Cold-ice-1/sequetra/actions/runs/39531226731) / Job `118997325248`，它对应旧 SHA `1fbc592...`，不能证明 PR #19 结果。用户提供的旧证据：OLD/NEW Release 构建成功，但 Android 未完成引导，Runner 最终收到 shutdown signal；取消/回收、引导/ADB、KVM/内存/磁盘/CPU等原因均未确认，应用运行时故障无证据支持。
- PR #19 的真实 Release 构建、DEX/JNI、模拟器引导、首页/黑屏/错误页、目标应用异常、偏好保存/升级/重启、真实 verify_startup 执行全部为 **UNVERIFIED**。没有新增应用 Bug 证据；不是证明应用无 Bug。本轮没有构建 APK、运行模拟器或重新运行合成测试。
- 本轮仅在已有 `codex/release-startup-handoff` 更新本文件并提交推送，避免改变 PR #19 的待测 SHA；该文档分支不是测试目标，无需另建 PR。最后提交见任务报告。只执行文档 diff/脱敏及远程引用核对，既有测试证据保留在下文。

外部连接唯一优先工作：取得 PR #19 精确 SHA 的真实运行记录。先查询（以下命令均为交接，未在本环境执行）：

```bash
gh run list --repo Cold-ice-1/sequetra --workflow startup-check.yml --commit c724e766e76bbf6e1a8b3903590ce19e6cb5b7dd --limit 100 --json databaseId,headSha,status,conclusion,url
```

已有成功/失败/进行中的匹配运行时，读取或等待该运行，不重复触发；失败先定位第一个阻断。只有查询确认没有匹配运行，且分支仍指向上述 SHA，才执行一次：

```bash
gh workflow run startup-check.yml --repo Cold-ice-1/sequetra --ref codex/startup-runner-stability
```

工作流名称 **Sequetra Startup Check**，manual workflow_dispatch、无输入、contents: read，非发布型；不运行 release.yml。外部调用者需要已有 Actions 读取/执行权限，不在本环境索要 Token 或登录。

需回传：新 run URL/ID、完整 head_sha、状态/结论，startup Job ID 和完整脱敏日志/步骤时间线，同一运行的 startup-check Artifact，以及 Verify startup evidence 实际步骤结果。Artifact 存在本身不等于通过；分析 Runner 关闭还需原失败 Job 的结束状态/时间线，不能由 Shell 修复反推关闭原因。

既有验收边界不变：Startup Artifact 不留存实测 APK/哈希，缺少重启后的偏好快照，也未单独验证 NEW 全新安装；未覆盖项继续 UNVERIFIED。拿到真实日志前停止开发，不再增加替代脚本、超时或 CI 分支。

## 前轮 Runner 中断分析与修复（历史记录）

- 来源：[Actions run 39531226731](https://github.com/Cold-ice-1/sequetra/actions/runs/39531226731)，Job `118997325248`，提交 `1fbc592464b9d27615b17c6fcab665f58caaf281`。用户确认 OLD/NEW Release 构建成功；模拟器启动后仍未完成系统引导，早期 ADB offline、后续 boot_completed 未到 1，最终 Runner 收到 shutdown signal。未执行应用测试、Artifact 上传或验证器。完整日志和服务端结束状态尚不可读，不能判定 OOM、超时、人工取消或应用崩溃。
- 已 Fetch 最新远程分支及相关 refs；候选 `codex/startup-evidence-gate` 仍为上述 SHA，main/Muse/其他原分支未变。本轮从候选建立 `codex/startup-runner-stability`，PR 目标 `codex/startup-evidence-gate`；代码提交 `353762f5d77907117d98dd3ea06e44ca486fb536`，后续文档提交仅保存本记录，最终推送 SHA 见任务报告。上一轮交接文档内容已保留，不重复集成代码。
- 当前没有 Actions API/日志连接，未重试已确认的 CONNECT 403。通过正常 Git 只读取得上游 Action 当前 v2 源码，解析为 `a421e43855164a8197daf9d8d40fe71c6996bb0d`；这不代表失败运行当时解析到同一 SHA，仍需完整日志核对。
- 可确认的配置：手动 workflow_dispatch、无 concurrency/cancel-in-progress，job 上限 120 分钟；API 35/google_apis/x86_64/pixel_6，数据分区 2048M，RAM 未显式指定、上游默认 2 核；KVM 已有 udev 配置。没有本次 Runner 的真实磁盘、内存、CPU/KVM 可用性或阶段耗时证据，因此未调资源、设备配置、快照选项或超时。
- 当前上游会捕获 ADB 初期错误并每 2 秒重试 boot_completed，默认引导等待 600 秒；因此 offline 本身不足以证明故障，也不需要盲目叠加等待循环。硬件加速在 KVM 无读写权限时可能自动关闭，但没有运行日志不能认定实际发生。
- **已复现的独立阻断**：上游 `src/script-parser.ts` 按行分割输入，`src/main.ts` 用独立 `sh -c` 执行每行。现有多行输入的第三条命令 `boot_app () {` 单独语法检查退出 2；函数、续行及 shell 状态不能跨调用保留。这个缺陷发生在系统引导完成后，不能解释本次引导前的 shutdown。
- 最小修复：`.github/workflows/startup-check.yml` 改为单行 `bash tool/run_startup_legs.sh`；`tool/run_startup_legs.sh` 原样承接既有四阶段命令。除新增文件头外，命令正文与候选逐字一致，工作流解析后也只有 script 输入变化。没有改应用、包名/签名、Release、Git Tags 或其他配置，未修改 main/原分支。
- `tool/test_run_startup_legs.py` 新增 2 项测试：按 Action 的逐行独立 shell 边界执行真实工作流输入，使用合成 adb 跑完四阶段并通过既有验证器；注入安装、logcat、UI dump、偏好读取失败时正确中止。前轮直接用整段 Bash 验证采集流程，没有覆盖这一 Action 边界，本轮补齐。
- 本轮 `python3 -B -m unittest -v tool.test_run_startup_legs tool.test_verify_startup tool.test_verify_dex tool.test_capture_startup_prefs`：21 项通过（2 项新增、19 项既有）。2 份辅助 shell 的 bash -n、3 份 YAML/33 段 Bash 语法、Python 编译及 diff 检查通过；独立只读复查无阻塞，隐私扫描通过。
- 真实验收边界：用户提供的旧运行支持“OLD/NEW APK 构建成功”，本地未重新构建或运行模拟器。缺少直接 DEX 结果、应用运行日志与数据快照，新分支的实际 DEX/JNI、引导完成、首页、保存/重启/覆盖升级和真实 verify_startup 执行均为 **UNVERIFIED**；本轮合成测试不是 Android 验收。
- 尚存诊断缺口：check_out 在引导后才创建，故引导失败可能无可上传的应用取证；Action 在可处理的异常路径会尝试清理模拟器，后置采集也未必可用。已有 always() 上传不能在 Runner 已终止时保证运行。此轮只处理上述一个明确执行阻断，没有另建监控/等待/替代验收框架，也没有声称解决关闭原因。

外部连接下一步：先读取该 Job 完整脱敏日志和步骤时间线、run/job conclusion、取消/关闭提示、当次 Action 解析 SHA、KVM/加速模式与引导耗时；保留失败原始证据。按新源/目标分支复用或建立一个 Draft PR，再在**新分支最终 SHA**手动执行非发布型 Sequetra Startup Check。不要只重跑旧 SHA，也不要触发 Release。若再次在引导阶段中断，先据新日志分类 Runner/模拟器问题，不重复修改应用或扩大本轮补丁。

## 前轮真实验收交接（历史记录，本轮结果见上）

- 待验收源分支：`codex/startup-evidence-gate`，精确 SHA `1fbc592464b9d27615b17c6fcab665f58caaf281`。PR 目标：`codex/startup-ci-integration`，SHA `57801676b2204d4b1ee33e315f6cd106deabd047`。merge-base 等于目标，源领先 2 个线性提交，无分叉；diff 只有 Startup 工作流、验证器、对应测试和进度文件。原 PR 源/目标均保持不变。
- 本轮记录另存于 `codex/release-startup-handoff`，只改本文件，避免进度提交改变待验收 SHA；最终记录提交见任务报告。此记录分支不是新的 APK 验收目标，不需要为它另开代码 PR。
- 已正常 Fetch 所有远程开发分支及 PR #6、#10–#17 head；main 与原分支均未变化。main、PR #6/#10–#15/#17 的 head 已是待验收 SHA 的祖先，PR #16 的独立标签/CI 清理分支不是祖先，本轮没有重复整合或合并它。
- Git 全部 PR head refs 中没有与待验收 SHA 完全相同的条目；这不能确认 PR 的开放状态或目标分支。当前无可用 GitHub API/Actions 连接，未重试已诊断的代理 CONNECT 403，也未重复创建 PR。外部连接必须先按上述 head/base 查询全部状态并复用已有 PR，确认不存在后才创建一个 Draft PR。
- 未取得匹配 SHA 的 Actions 运行、日志或 Artifact；不等于它们不存在。标准本地输出位置没有 APK、startup evidence 或 dist；当前 SDK 没有 emulator 可执行文件和系统镜像。本轮没有安装工具链、构建 APK、启动模拟器、运行 Flutter/Python 回归或触发 Actions。
- 验收结果均为 **UNVERIFIED**：真实 Release 构建、实际 DEX/JNI 签名、模拟器首页、SharedPreferences 读写、重要日重启保留、覆盖升级、目标进程致命异常及真实 `verify_startup.py` 执行。真机也未验证。前轮合成测试证据不能替代这些结果。

外部连接执行顺序（本环境未执行）：

1. 按 head `Cold-ice-1:codex/startup-evidence-gate` 和 base `codex/startup-ci-integration` 查找已有 PR；准备标题 `fix: reject incomplete or invalid startup evidence`。描述仅说明必要取证校验、采集失败传播、脱敏输出及前轮 19 项合成回归通过，明确真实 Android 未验收。
2. 查询仓库 Actions runs，限定 `head_sha=1fbc592464b9d27615b17c6fcab665f58caaf281`，先复用已有成功或运行中的 CI/Startup Check；已失败则先读取该运行的日志，不盲目重跑。历史 run `39078985226` 不得当作当前提交的证据。
3. 如无匹配 Startup 运行，确认源分支仍精确指向该 SHA、工作流已注册且 active、调用者具备 Actions 读取/执行权限。`main` 和源分支均包含 `.github/workflows/startup-check.yml`，但 Git 内容不能证明服务器端 Actions 开关或权限。
4. 仅手动执行 **Sequetra Startup Check**：`gh workflow run startup-check.yml --repo Cold-ice-1/sequetra --ref codex/startup-evidence-gate`。这是交接命令，未在本环境运行。工作流只有 `workflow_dispatch`，令牌为 `contents: read`；构建 OLD/NEW Release、检查 NEW DEX 并在 API 35 x86_64 模拟器执行。禁止触发 `release.yml`（会发布版本）。
5. 记录运行 URL/ID、`head_sha`、步骤结论，下载 `startup-check` Artifact，检查实际首页截图、UI/XML、各阶段日志及 `Verify startup evidence` 步骤结果；Artifact 在断言前上传且失败时也可能存在，不能以产物存在判定成功。若已有同 SHA 的 Sequetra CI，复用其 `sequetra-release-diagnostics`，记录 APK SHA-256、包名/版本/签名及实际 DEX 结果，不打印原始隐私数据。

现有工作流的验收边界（只记录，不改脚本）：

- CI 的 push 只匹配 main；pull_request 路径不包含本 PR 的四个增量文件，因此不能假定创建 PR 就会自动构建。Startup Check 只接受手动触发。
- Startup Check 只上传 `check_out/`；没有保留实际运行的 OLD/NEW APK 或 APK SHA-256。另一个同提交 CI 产生的 APK 可能使用不同临时签名，不能证明它就是模拟器运行的那一份。
- 现有已安装/覆盖升级偏好快照会比较重要日 JSON 及记录 ID；重启阶段仅有 UI/日志/截图/PID，没有重启后的偏好快照，不能完整证明重要日数据重启后仍一致。后续需实际设备读取证据，不能以启动成功替代。
- NEW 当前是覆盖 OLD 后再覆盖自身，未单独覆盖 NEW 全新安装；OLD 是固定源码在当次工具链/临时密钥下重建，并非历史发布 APK。通过时仅报告实际执行的路径。
- 没有与目标 SHA 匹配的真实失败日志，本轮没有依据修改应用或工作流。外部操作不可用时就停在本交接，不新增替代测试脚本或转入其他模块。

## 分支与已完成工作

| 工作 | 已核对的提交 | 状态 |
| --- | --- | --- |
| main | `bac8a5883acac65852b35dc58c3c38f8890c842c` | 包含安全修复；本轮未修改 |
| PR #6 / `muse/r8-release-integrity` | `9fff4f9792cbb0bae3e66b27930cf20d6a6c7568` | 与上一轮相同；包含旧版本固定 commit、Release 示例更新，未修改该分支 |
| PR #16 / `muse/tag-dependency-cleanup` | `dc524ab405494a16edcb6ef1844ee53c1a13a641` | 与上一轮相同，仅 CI/.gitignore 差异，本轮未修改 |
| PR #10 / `codex/theme-store-persistence` | `ce5b0c04811a04136c4bd4a1c549a270f2835c78` | 前轮原样纳入主题集成分支；本轮保留，原 PR/分支未改、未合并到 main |
| PR #11 / `codex/repo-persistence-safety` | `ebc0e3fdcf9c49a7cf0aec98c3cee8694ad00687` | 原分支未改；前轮已在独立集成分支保留原提交历史，纳入已有修复，PR 创建仍受阻 |
| PR #12 / `codex/dex-gate-failure-handling` | `a75b93d165a1fc4ac4c1a0ac7e5c5d118872cf95` | 已推送；含 DEX 修复 `9ae0bf78f6eac961e48f090897174e3f0a1df56a`，前轮已保留原提交整合，本轮未改 |
| PR #13 / `codex/startup-release-prefs-check` | `3282ee274f04096f5981af5c879c6452abf8ac0a` | 已推送；含取证修复 `132af95c657774f0348669fb22da32798917d87d`，前轮已保留原提交整合，本轮未改 |
| PR #14 / `codex/focus-completion-persistence` | `98d3ffe8af00fdf995018f11c5d2909c2f74052d` | 已推送；含正常完成清理及新会话归属修复 `c84917e500c8f3d3544521b61a610b49c89a98d2`，本轮保留 |
| PR #15 / `codex/focus-session-write-safety` | `7e2fa84b3747561ce74b3d4c03b946156d9d94e4` | 已推送；含写入失败反馈及队列修复 `d0a31a317f440ea97fdf659c8d6b4f2acaac0964`，本轮保留 |
| `codex/focus-session-load-safety` | `853a543e9b3486013904a63bc3ac0386ea7599e2` | 已推送；含损坏会话保护 `5ffc620e7e06487784ca9989511e147d8ceea330`，本轮保留 |
| `codex/focus-restore-ownership` | `17bdc388e176f2e85d71eecc9495036053c70505` | 已推送；含恢复归属修复 `ed0aa9ce3ec06c68a1df317d767e154477e8e669`，本轮保留 |
| `codex/focus-settlement-sharing` | `13752d7f81c816dde2f465740fbb7ceab3d843bf` | 已推送；含共享结算修复 `3c32e270fdef04afee3229abdcc15b89e22bf952`，本轮保留 |
| PR #17 / `codex/persistence-integration` | `04510a84ca9f65ea50b6a046034aeec3d1b0b313` | 已推送；含集成提交 `6394fa508bf046a9e1c5a97e9f0a0201da39b1ed`，保留原提交关系 |
| `codex/focus-clear-retry` | `3dc494a154988a261e2960f5c7da8460c3fe0895` | 已推送；含清除重试修复 `cf2dc44a6c3942beb94eaebda6bb64b29160afc4`，本轮保留 |
| `codex/theme-persistence-integration` | `777905a8a20594103d2d2b84bc584284a68a417f` | 已推送；含集成提交 `4eadea93388697abfe891701409cfcdc31169fd2`，本轮保留 |
| 上一轮 `codex/startup-ci-integration` | `57801676b2204d4b1ee33e315f6cd106deabd047` | 已推送；含工具集成 `aeb39b0b623ba0e296ad620bfdb3b827954a897b` 和 Muse CI 集成 `841ee9a932c43a73d553add220d563cc90a62ad8`，本轮保留 |
| PR #18 / `codex/startup-evidence-gate` | `1fbc592464b9d27615b17c6fcab665f58caaf281` | 含门禁修复 `9f0bc344a2baa7139271e75b7e7ce3c86ff7289d` 与进度记录，本轮未改 |
| PR #19 / `codex/startup-runner-stability` | `c724e766e76bbf6e1a8b3903590ce19e6cb5b7dd` | Draft 已由用户确认，Git head 已核对；等待真实运行，不重复修复 |

上一轮门禁修改（本轮未重做）：

- `tool/verify_startup.py`：用 Python 标准库验证 10 份必要取证；拒绝缺失、空、不可读或损坏 XML/JSON，UI 只认目标包的节点文本/描述。检查 new/upgraded/restarted 的启动错误页与日志崩溃/JNI 标记，比较升级前后的重要日数据，防止重新初始化掩盖丢失。输出仅含固定文件名和错误类别，不展示捕获内容或本地路径。
- `tool/test_verify_startup.py`：11 项新增测试，包含各文件/阶段的参数化子用例；保留 OLD 崩溃后显示启动器、或旧应用错误页作为有效缺陷证据的场景。
- `.github/workflows/startup-check.yml`：调用上述验证器；各阶段分开清理/捕获 logcat，补齐 upgraded 日志；每次清除对应临时 UI 文件再 dump/pull，必要采集失败立即使流程失败。截图和 PID 仍为辅助证据，允许旧应用崩溃后无 PID。
- `docs/CODEX_PROGRESS.md`：本记录。没有修改应用、主题、依赖、Android、资源、Release 工作流或版本号。

待准备 PR 目标为 `codex/startup-ci-integration`，仅包含上一轮验收门禁增量，无合并冲突；原分支和 PR #6/#10 均未改。与 Muse 后续修改 Startup Check 同一区域时可能冲突，须保留固定 OLD 提交、取证修复及新的失败门禁。
前序启动 CI 集成以主题集成为目标，主题以清除重试为目标，清除重试以数据集成为目标，数据集成以共享结算为目标，共享结算以恢复归属为目标，恢复归属以读取为目标，读取以写入为目标，写入以专注完成为目标，专注完成及 DEX 以 Muse 为目标，启动取证以 DEX 为目标；这些 PR 交由外部 GitHub 连接创建。未合并任何 GitHub PR、未向 main 推送、未发布；不要将整条 Muse 分支直接合入 main。

## 前轮工具验证证据（不是本轮真实运行结果）

- 修复前以合成夹具执行原工作流断言：缺失 new.logcat、损坏偏好 XML、损坏 UI XML、重启日志含 FATAL EXCEPTION 四种情况均错误返回 0，已复现。
- 前轮 `python3 -B -m unittest -v tool.test_verify_startup tool.test_verify_dex tool.test_capture_startup_prefs`：19 项通过（11 项新增、8 项既有）。覆盖每份必要文件缺失/空/不可读、XML 根及编码错误、标记只在注释/非目标节点/无关键、错误页与正常标记并存、各固定阶段崩溃、升级后重新生成记录、诊断脱敏及有效取证通过。
- 3 份工作流 YAML 和其中 33 段 Bash 语法检查通过，新 Python 文件编译检查及 `git diff --check` 通过。没有新增依赖。
- CI/Startup 的 `contents: read`、手动 Startup 触发、Release 日志脱敏及 Token 引用、DEX 与偏好捕获脚本均保留；应用和依赖路径与上一轮完全相同。存储键的 `flutter.` 前缀已与缓存中的插件源码核对。
- 独立只读代码复查无阻塞：OLD 的正常启动器 XML 加 JNI 错误日志仍可证明旧缺陷，不把旧进程已退出误判为采集失败。
- 独立合成采集验证执行了工作流实际 Boot legs 脚本：fake adb/sleep 的完整四阶段采集通过门禁，旧 PID 可为空；逐阶段临时 UI 清理和独立 logcat 窗口已核对。注入日志清理/读取、UI dump/pull 四类失败均产生非零退出，部分日志输出也不能通过。仅临时夹具，未访问设备或网络。
- 前轮证据保留：启动工具 8 项及合成敏感数据扫描，主题组合 44 项、清除重试 50 项、数据集成 62 项、共享结算 36 项、恢复归属 24 项、会话读取保护 28 项及对应静态检查通过。前轮未改 Dart，未重复运行 Flutter 套件。
- 前轮未构建 APK、未运行模拟器/真机或触发 Actions；合成取证只验证验收工具，不能证明实际 Release 启动通过。普通文本日志没有完整性格式保证；日志标记可能来自环境或其他进程，仍需人工归因，不能仅凭门禁失败宣布应用崩溃。

## 访问限制与剩余 P0

- Git fetch 可读取 main、远程分支及 PR #6/#10–#17 的 head。分支存在不代表 PR 仍开放或 CI 已通过。
- 前轮 `GET /repos/Cold-ice-1/sequetra/pulls?state=open&per_page=100` 在代理 CONNECT 阶段返回 403；本轮仅用 Git 核对远程，main、PR #6/#10–#17 与对应原开发分支 head 一致，已知原分支提交未变化，未再次请求 API。无法确认最新 PR/CI 状态，不能据此断言 GitHub Token 缺少权限。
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
- 本轮只保存真实启动验收交接；Startup 工具、主题、业务模块和 UI 实现未修改。Muse 后续修改相同代码时须保留持久化保护；多分支进度文件集成时需合并记录，不能覆盖其他分支的完成状态。
- 主题持久化、数据安全与会话修复已有本地组合证据；最新 Muse CI 及 DEX/取证分支现已整合并通过本地工具测试，远程执行证据仍缺失。异步 dispose 保存不能保证系统强杀时完成；Focus 多键设置也不是原子事务。
- 全新安装、覆盖升级、重启数据恢复、模拟器启动及真机启动均仍需实际验证。

## 下一轮直接继续

1. 先读本记录并 Fetch，复用已有 PR #18/#19。当前唯一待测源是 `codex/startup-runner-stability`，SHA `c724e766e76bbf6e1a8b3903590ce19e6cb5b7dd`，PR 目标 `codex/startup-evidence-gate`。文档交接分支无需运行 CI。
2. 优先由外部连接查询该完整 SHA 的 Startup Check，复用已有运行；确认不存在时才触发一次。取得真实 run/Job 日志及 Artifact 后继续，禁止把旧 run `39531226731` 或合成测试当成新提交运行证据。
3. 若新运行失败，只修日志证明的第一个阻断；若属于无法由仓库解决的 Runner 外部设施问题，报告并停止。没有新日志就保持代码，不反复修测试脚本或制造 CI 分支。已修 shell 执行问题不能解释引导前关闭。
4. 实际 DEX/JNI、引导、首页、数据和重启项目逐项验收，工作流未覆盖项保持 UNVERIFIED；成功后再安排后续 P0。本轮不进入其他模块。

既有环境可使用 `/workspace/setup-sequetra/activate.sh`（仅在该文件仍存在时）；本轮仅用现有 Git/Python 核对和保存交接，未安装依赖、修改环境配置或依赖锁文件。旧失败 Release 清理已完成，不重复删除或发布。

额度：当前没有可读取的 Codex 实时额度接口，无法报告剩余百分比；本轮在缺少 Actions 连接时保存准确目标并安全停止，不自动唤醒或启动下一模块。
