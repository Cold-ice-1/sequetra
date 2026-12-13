# 开发说明

## 技术栈

Flutter 3.47.7 / Dart，Android applicationId 保持 `com.coldice.xushi`。
注意：覆盖升级还要求签名证书相同；调试签名期间每包证书不同，
换版需导出备份、卸载、重装、导入（见 [RELEASE.md](RELEASE.md)）。
平台脚手架（android/ 等）不入库，由本地或 CI 用 `flutter create` 生成。

## 本地构建

```bash
flutter create --project-name xushi --org com.coldice .
rm -f test/widget_test.dart
# analysis_options.yaml 为仓库配置，保留，不要删
flutter pub get
# 平台脚手架默认仍是 Flutter 图标；与 CI 一样安装 Sequetra 图标。
sed -i 's/android:label="xushi"/android:label="Sequetra"/' android/app/src/main/AndroidManifest.xml
dart run tool/generate_icons.dart
cp -r assets/icon/android-res/. android/app/src/main/res/
flutter analyze
flutter test
flutter build apk --debug
```

上面的 Debug 构建仅用于本地开发，不能作为 Release 验收。
图标生成预览也不是启动器截图；阶段验收须检查实际 APK 的 Manifest、
打包图标与签名，并在 Android 启动器验证普通及主题图标。
仅图标变更也会触发 PR 的现有 CI；不要为视觉验收运行发布工作流。

Release 构建需要完整 JDK 21：同时检查 `java --version` 和
`javac --version`，只有运行时不足以编译 Android 项目。按现有 CI 完成
品牌资源与 ProGuard 配置后，通常运行 `flutter build apk --release`。
Flutter 3.47.7 的 `--no-pub` 也会跳过平台插件注册文件更新；从开发/测试
配置切换到 Release 时，应先运行 `flutter build apk --release --config-only`，
确认 `pubspec.yaml`/`pubspec.lock` 未改变，再使用 `--no-pub` 复用依赖。
不要手动删掉 `integration_test` 依赖或编辑生成的插件注册文件来绕过编译错误。

## CI 与发布

- 普通提交只跑 CI（分析、测试、构建），不自动发版。
- 发版由维护者在 Actions 中手动运行 Release 工作流并填写语义化版本号
  （如 `v0.1.0-beta.1`）；测试版自动标记为 Pre-release。
- 正式签名密钥只允许存放在 GitHub Environment `release` 的 Secrets，
  严禁进入仓库、构建日志与 Release 附件。缺签名配置时发布终止，
  绝不降级 debug 签名（规范见 [RELEASE.md](RELEASE.md)）。

## 提交身份（贡献归属）

- 开发提交必须使用与仓库所有者 GitHub 账号关联的 noreply 隐私身份；
  该身份只在各开发工具（Muse / Codex 等）各自的私有环境中配置，
  不写入任何仓库文件。
- 提交前检查作者身份，合并后核对提交页面的作者归属。
- 不得使用私人邮箱创建开发提交，不得伪造他人或机器人署名，
  不得以空提交刷贡献统计。

## 目录结构（以代码为准）

- `lib/data/` — 各模块仓库（SharedPreferences JSON）、备份导入导出
  与农历（`lunar.dart`，锚点测试覆盖）。
- `lib/pages/` — 今天 / 计划 / 日程 / 专注四页、设置与主题中心，
  及共享页面组件（`page_widgets.dart`）。
- `lib/ui/` — Liquid Glass 导航层：`navigation_dock.dart`（底栏与
  选中透镜）、`global_glass.dart`、`tab_view.dart`（PageView 滑动 /
  IndexedStack 淡入淡出，保活页面状态）。
- `lib/theme/` — 蓝白灰语义色与设计 token；配色强制，不跟随系统
  动态取色种子。
- 启动器图标生成而非入库 PNG：`dart run tool/generate_icons.dart`
  由 `assets/icon/icon.svg` 写出 `assets/icon/android-res/`，CI 在
  复制进脚手架 Android 工程前运行。
