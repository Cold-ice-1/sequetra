<p align="center">
  <img src="docs/screenshots/app-icon.png" width="120" alt="Sequetra（序时）应用图标">
</p>

# Sequetra（序时）

**Time, Beautifully Ordered.**

Sequetra（序时）是一款围绕「今天 · 计划 · 日程 · 专注」的时间管理
应用，Flutter 实现，Android 优先。设计语言为蓝白苹果风 + Liquid
Glass 液态玻璃导航层，标志性母题是「刻度」。

> 当前版本：**1.3.0**，正式签名版。安装包约 9.5MB（arm64），
> 与后续正式版同签名，可直接覆盖升级。

## 界面预览

| 今天 | 计划 | 日程 | 专注 |
| :---: | :---: | :---: | :---: |
| <img src="docs/screenshots/screenshot-today.jpg" width="200" alt="今天页面"> | <img src="docs/screenshots/screenshot-plan.jpg" width="200" alt="计划页面"> | <img src="docs/screenshots/screenshot-schedule.jpg" width="200" alt="日程页面"> | <img src="docs/screenshots/screenshot-focus.jpg" width="200" alt="专注页面"> |

> 以上为 v1.3.0 真机截图。

## 功能

- **今天**：大日期、倒计时刻度尺、今日任务与日程聚合，一键开始专注
- **计划**：学习计划按上午 / 下午 / 晚上分组，重要日倒计时并入同一页；
  词间小记 / 今日手记 / 添一件事，遗忘曲线复习
- **日程**：月历 + 时间线，事件增删改与本地持久化
- **专注**：刻度表盘番茄钟，结算与历史记录可靠落盘
- **通知**：本地通知，默认关闭，开启后才申请权限；无联网权限
- **数据**：全部本地存储（SharedPreferences JSON）；支持明文 JSON
  导出 / 导入备份，损坏记录逐模块隔离不砖机；删除可撤销
- **外观**：跟随系统浅 / 深色，蓝白语义色，玻璃只在导航层
  （底栏面板 + 选中透镜，真折射，静止零重绘）

## 下载与安装

前往本仓库的 **Releases** 页面下载 `Sequetra-v<版本号>.apk`
（当前为 `Sequetra-v1.3.0.apk`，并附同名 `.sha256` 校验文件，
见 [docs/RELEASE.md](docs/RELEASE.md)），允许「安装未知应用」
后安装。applicationId 为 `com.coldice.xushi`。正式签名版之间
可直接覆盖升级；从内部测试包升级因签名不同，须先导出备份、
卸载、安装正式版再导入。

## 构建

见 [docs/DEVELOPMENT.md](docs/DEVELOPMENT.md)。简版（仅验证
编译；产物为调试签名，不可作发布包）：

```bash
flutter pub get
flutter analyze
flutter test
flutter build apk --release --target-platform android-arm64
```

Android 平台工程（`android/`）已纳入仓库；启动器图标源文件为
`assets/icon/icon.svg`。

## 文档

- [DESIGN.md](DESIGN.md) — 设计规范（色彩 / 字阶 / 玻璃地图 / 动效）
- [docs/DEVELOPMENT.md](docs/DEVELOPMENT.md) — 开发说明
- [docs/RELEASE.md](docs/RELEASE.md) — 发布与签名规范
- [CHANGELOG.md](CHANGELOG.md) — 变更记录
- [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md) — 第三方组件与许可证声明

## 许可证

本项目采用 Apache License 2.0，见 [LICENSE](LICENSE)。
第三方组件许可证见 [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md)，
归属声明见 [NOTICE](NOTICE)。
