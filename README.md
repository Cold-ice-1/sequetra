# Sequetra（序时）

**Time, Beautifully Ordered.**

Sequetra（序时）是一款围绕「重要日 · 番茄钟 · 学习计划 · 日程」的时间管理
应用。本仓库是序时的全新 Flutter 工程：以 FlClash 级别的主题系统与动效
手感为基准独立实现，旧 Kotlin / Compose 实现已停止维护并单独归档保留，
本仓库不继承其 Git 历史。

> 当前状态：重构基线阶段。主题设计中心、动态 Dock、页面转场、物理 Sheet
> 与 Liquid Glass 已落地；四大模块的业务数据正在接入中。测试版功能尚不
> 完整，请勿作为正式版使用。

## 下载与安装

前往本仓库的 **Releases** 页面下载最新 APK（测试版会标注为 Pre-release，
且为调试签名包，仅供体验验证）：

1. 在手机上打开 Releases，下载 `sequetra-<版本号>.apk`；
2. 点击安装，如系统提示，允许「安装未知应用」；
3. applicationId 与旧版一致（`com.coldice.xushi`），可覆盖升级；
   但测试阶段数据结构未定型，重要数据请先自行备份。

## 功能基线（已落地）

- 主题引擎：主题色管理、颜色风格四档（鲜明 / 着色 / 柔和 / 单色）、
  纯黑模式、字体、文字缩放，全部设置即时生效并持久化
- 主题设计中心：用真实组件构成的实时预览（非静态效果图）
- 动态悬浮 Dock：原始指针驱动、弹簧跟手、lens 指示器形变
- 页面转场：450ms 共享运动曲线 + 左缘拖动跟手返回
- 物理 Sheet：双停靠点、投射选点、内容滚动仲裁
- Liquid Glass：无 / 标准模糊 / Ultra（自定义 SDF 折射 Shader），
  渲染失败自动降级
- 帧耗时实测面板：滚动与手势期间的真实帧数据（软件渲染环境数据会单独标注）

## 构建

见 [docs/DEVELOPMENT.md](docs/DEVELOPMENT.md)。

## 版本

采用语义化版本；测试版形如 `v0.1.0-beta.1` 并标记为 Pre-release。
变更记录见 [CHANGELOG.md](CHANGELOG.md)。
