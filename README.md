# Sequetra（序时）

**Time, Beautifully Ordered.**

Sequetra（序时）是一款围绕「今天 · 计划 · 日程 · 专注」的时间管理
应用，Flutter 实现，Android 优先。设计语言为蓝白苹果风 + Liquid
Glass 液态玻璃导航层，标志性母题是「刻度」。

> 当前版本：**1.0.1**。安装包为调试签名（debug-signed），每包证书不同，
> 换版需先在设置里导出备份、卸载旧版再安装并导入；正式签名版发布后可覆盖升级。

## 界面预览

![Sequetra 设计定稿效果图（示意，非实机截图）](docs/screenshots/design-preview.webp)

> 上图为 1.0.1 设计定稿效果图，仅示意界面方向；真实截图将在
> 后续版本补入。

## 功能

- **今天**：大日期、倒计时刻度尺、今日任务与日程聚合，一键开始专注
- **计划**：学习计划按上午 / 下午 / 晚上分组，重要日倒计时并入同一页
- **日程**：月历 + 时间线，事件增删改与本地持久化
- **专注**：刻度表盘番茄钟，结算与历史记录可靠落盘
- **数据**：全部本地存储（SharedPreferences JSON）；支持明文 JSON
  导出 / 导入备份，损坏记录逐模块隔离不砖机；删除可撤销
- **外观**：跟随系统浅 / 深色，蓝白灰语义色，玻璃只在导航层
  （底栏面板 + 选中透镜，真折射，静止零重绘）

## 下载与安装

前往本仓库的 **Releases** 页面下载 `sequetra-v<版本号>.apk`
（当前 v1.0.1 资产名；首个正式签名版起改用 `Sequetra-v<版本号>.apk`
并附同名 `.sha256`，见 [docs/RELEASE.md](docs/RELEASE.md)），
允许「安装未知应用」后安装。applicationId 为
`com.coldice.xushi`。调试签名期间换版无法覆盖安装：先导出备份，卸载旧版，安装新版后导入备份。

## 构建

见 [docs/DEVELOPMENT.md](docs/DEVELOPMENT.md)。简版（仅验证
编译；缺图标/品牌/ProGuard/签名等发布步骤，产物为调试签名，
不可作发布包）：

```bash
flutter create --project-name xushi --org com.coldice .
rm -f test/widget_test.dart
flutter pub get
flutter analyze
flutter test
flutter build apk --release
```

平台脚手架（android/ 等）不入库，由 CI / 本地 `flutter create`
生成；启动器图标由 `tool/generate_icons.dart` 生成。

## 文档

- [DESIGN.md](DESIGN.md) — 设计规范（色彩 / 字阶 / 玻璃地图 / 动效）
- [docs/DEVELOPMENT.md](docs/DEVELOPMENT.md) — 开发说明
- [docs/RELEASE.md](docs/RELEASE.md) — 发布与签名规范
- [CHANGELOG.md](CHANGELOG.md) — 变更记录
- [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md) — 第三方组件与许可证声明
- [CONTRIBUTING.md](CONTRIBUTING.md) — 贡献说明

## 许可证

本项目采用 Apache License 2.0，见 [LICENSE](LICENSE)。
第三方组件许可证见 [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md)，
归属声明见 [NOTICE](NOTICE)。
