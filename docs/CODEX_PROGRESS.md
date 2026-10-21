# Codex 开发进度

更新时间：2026-10-21（模拟器 Action 执行修复）。当前阶段：P0 Startup Check 阻断排查；本轮仅修复已复现的逐行 shell 执行缺陷。Runner shutdown 原因和 Android 引导失败仍未确认。
本文件是断点记录，不代表批准合并或实际 Android 验收通过。等待用户下一次启动后继续。

## 本轮 Runner 中断分析与最小修复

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
| 待验收 `codex/startup-evidence-gate` | `1fbc592464b9d27615b17c6fcab665f58caaf281` | 含门禁修复 `9f0bc344a2baa7139271e75b7e7ce3c86ff7289d` 与进度记录，本轮未改 |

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

1. 读取本文件并 Fetch；核对 `codex/startup-runner-stability` 的最终推送 SHA（任务报告），PR 目标 `codex/startup-evidence-gate`。原候选 `1fbc592464b9d27615b17c6fcab665f58caaf281` 保持不变，作为已失败运行的基准。
2. 外部连接先取得 run `39531226731` / Job `118997325248` 的完整时间线和关闭原因信息，再执行新分支的非发布型 Startup Check。准确记录新 run/Job、head_sha 和阶段结果，不重复诊断已知 API 代理限制。
3. Runner shutdown 的原因仍未确认。若真实运行仍失败，每轮只修一个日志证明的阻断；引导完成后才能评价应用/JNI。脚本单进程执行缺陷已修，不重复实现。没有新证据就停止，不调大超时或反复重构。
4. 现有实际 APK 未留存、重启偏好快照缺失及未单独测试 NEW 全新安装的边界仍保留；不能只凭门禁或构建通过宣称完整验收。真实启动通过后再处理跨进程结算、损坏恢复等后续 P0，本轮不开展其他模块。

既有环境可使用 `/workspace/setup-sequetra/activate.sh`（仅在该文件仍存在时）；本轮复用现有 Git/Python/PyYAML/Bash，未安装大型依赖或修改环境配置、依赖锁文件。旧失败 Release 清理已完成，不重复删除或发布。

额度：当前没有可读取的 Codex 实时额度接口，无法报告剩余百分比；本轮完成一个已复现的 Action 执行修复后保存进度并安全收尾，不自动唤醒或启动下一模块。
