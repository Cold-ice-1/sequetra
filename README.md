<div align="center">

<img src="docs/screenshots/app-icon.png" width="112" alt="Sequetra 应用图标" />

# Sequetra · 序时

**Time, Beautifully Ordered.**

让时间井然有序，让专注回归纯粹。

一款轻量、离线优先的 Android 时间管理应用。

[![Release](https://img.shields.io/github/v/release/Cold-ice-1/sequetra?label=Release&color=007AFF&style=flat-square)](https://github.com/Cold-ice-1/sequetra/releases/latest)
[![Android](https://img.shields.io/badge/Android-arm64-3DDC84?style=flat-square)](https://github.com/Cold-ice-1/sequetra/releases)
[![Flutter](https://img.shields.io/badge/Flutter-02569B?style=flat-square&logo=flutter&logoColor=white)](https://flutter.dev/)
[![License](https://img.shields.io/badge/License-Apache%202.0-6E6E73?style=flat-square)](LICENSE)

**[下载最新版本](https://github.com/Cold-ice-1/sequetra/releases/latest)**　·　[界面预览](#界面预览)　·　[更新日志](CHANGELOG.md)　·　[问题反馈](https://github.com/Cold-ice-1/sequetra/issues)

</div>

## 关于序时

从清晨的待办，到晚间的回顾；从一个重要日的倒计时，到一段不被打扰的专注时光。

序时将每日任务、学习计划、日程安排和专注计时整合在一起。无需注册，无需联网，也不必在多个应用之间来回切换。用清晰的计划安排今天，用自己的节奏度过每一天。

## 界面预览

<p align="center">
  <img src="docs/screenshots/screenshot-today.jpg" width="22%" alt="今天：日期、倒计时和今日待办" />&nbsp;&nbsp;<img src="docs/screenshots/screenshot-plan.jpg" width="22%" alt="计划：学习任务与重要日" />&nbsp;&nbsp;<img src="docs/screenshots/screenshot-schedule.jpg" width="22%" alt="日程：月历与时间线" />&nbsp;&nbsp;<img src="docs/screenshots/screenshot-focus.jpg" width="22%" alt="专注：刻度计时表盘" />
</p>

<p align="center">
  <a href="docs/screenshots/screenshot-today.jpg">今天</a>　·　<a href="docs/screenshots/screenshot-plan.jpg">计划</a>　·　<a href="docs/screenshots/screenshot-schedule.jpg">日程</a>　·　<a href="docs/screenshots/screenshot-focus.jpg">专注</a>
</p>
<p align="center"><sub>v1.3.0 Android 真机截图 · 点击查看原图</sub></p>

## 核心功能

| 模块 | 功能 |
| :--- | :--- |
| **今天** | 一览今日日期、重要日倒计时、待办与日程，快速进入专注。 |
| **计划** | 按上午、下午和晚上安排学习任务，管理重要日；词间小记、今日手记、添一件事，支持按遗忘曲线复习。 |
| **日程** | 通过月历与时间线查看安排，自由创建、编辑和删除日程。 |
| **专注** | 以刻度表盘呈现番茄钟，记录每次专注与历史时长。 |

此外，序时支持本地日程提醒与专注完成通知、删除撤销，以及完整的数据备份与恢复。

## 设计理念

**以刻度为识别，以留白为秩序。**

- **刻度表盘** — 将时间的流逝与倒计时转化为直观的视觉语言。
- **Liquid Glass** — 液态玻璃折射与流畅的底部导航，让切换自然连贯，同时保持内容区域清晰。
- **浅色与深色主题** — 默认采用克制的蓝白配色，支持跟随系统外观。
- **专注于内容** — 减少视觉干扰，让任务、日期和时间成为界面的主角。

更多细节见 [设计规范](DESIGN.md)。

## 隐私与数据

你的时间，属于你自己。

- **离线使用：** 无需网络连接或账号，正式版不申请联网权限。
- **本地存储：** 任务、日程、学习笔记与专注记录保存在设备本地。
- **自主备份：** 支持 JSON 数据导出与导入，迁移设备或更新应用时可自行备份。
- **通知由你决定：** 本地提醒默认关闭，仅在主动开启时申请相应通知权限。

> 导出的 JSON 备份为明文文件，请妥善保管，不要公开分享含个人信息的备份。

## 下载与安装

**[前往 GitHub Releases 下载最新版 →](https://github.com/Cold-ice-1/sequetra/releases/latest)**

| 项目 | 说明 |
| :--- | :--- |
| 支持平台 | Android（arm64-v8a） |
| 安装包 | `Sequetra-v版本号.apk` |
| 应用包名 | `com.coldice.xushi` |
| 文件校验 | Release 中附同名 `.sha256` 校验文件 |

1. 在 Release 页面下载 APK 文件。
2. 如系统提示，允许当前安装来源安装未知应用。
3. 打开 APK 完成安装。

### 升级说明

自 v1.1.0 起的正式签名版本使用相同签名，可直接覆盖升级。建议在升级前备份数据。

若此前安装的是内部测试包或调试签名版本，请先导出备份，再卸载旧版、安装正式版并导入数据。未经备份直接卸载可能导致本地数据丢失。

详见 [发布与签名规范](docs/RELEASE.md) · [历史版本](https://github.com/Cold-ice-1/sequetra/releases)。

## 开发

序时基于 Flutter 与 Dart 开发，目前以 Android 为主要平台。

| 技术 | 用途 |
| :--- | :--- |
| Flutter / Dart | 界面与应用逻辑 |
| fluid_glass | 液态玻璃与导航折射 |
| SharedPreferences（JSON） | 本地数据持久化 |
| flutter_local_notifications | 本地提醒 |
| GitHub Actions | 自动化检查、构建与发布 |

开发环境要求以 [pubspec.yaml](pubspec.yaml) 为准。克隆仓库后，可执行以下基本检查：

```bash
git clone https://github.com/Cold-ice-1/sequetra.git
cd sequetra
flutter pub get
flutter analyze
flutter test
```

完整构建、资源生成及发布流程请参阅 [开发说明](docs/DEVELOPMENT.md)。本地调试构建不等同于官方签名发布包。

## 反馈与贡献

欢迎通过 [Issues](https://github.com/Cold-ice-1/sequetra/issues) 提交问题、功能建议或体验反馈。

报告问题时，建议附上软件版本、Android 系统版本、复现步骤及相关截图。欢迎提交 Pull Request；请勿上传个人数据、签名密钥或其他敏感信息。

## 开源许可

Sequetra 采用 [Apache License 2.0](LICENSE) 开源许可证。

第三方组件及归属声明见 [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md) 与 [NOTICE](NOTICE)。

---

<div align="center">

**Sequetra · 序时**

<sub>Time, Beautifully Ordered.</sub>

</div>
