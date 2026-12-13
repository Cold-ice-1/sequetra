# 发布与签名规范

## 版本与命名
- 正式版 `vX.Y.Z`，非 Pre-release；测试版 `vX.Y.Z-beta.N` 等后缀，标记 Pre-release。
- APK 命名 `Sequetra-vX.Y.Z.apk`，同步上传 `.sha256` 校验文件。
- Tag、Release、APK 名、pubspec 版本、CHANGELOG 章节必须一致；versionCode 只增不减。
- 已发布资产不覆盖、不移动 tag；修复发新补丁版。

## 正式签名（待维护者生成 keystore 后启用）
- 长期 Release Keystore 由维护者本地生成并离线备份（3-2-1），私钥不进仓库/聊天/云电脑。
- GitHub Environment `release`（人工审批）+ Secrets 注入；证书指纹钉扎校验。
- 缺签名配置时发布终止，绝不降级 debug 签名。
- 发布说明含 SHA-256、证书指纹、升级说明、已知问题。

## 调试签名迁移
v1.0.1 及更早为每包不同的 debug 证书，无法覆盖升级。首个正式签名版需：导出备份 → 卸载旧版 → 安装新版 → 导入备份（选替换）。未导出就卸载数据无法恢复。
