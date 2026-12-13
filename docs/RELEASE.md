# 发布与签名规范

## 版本与命名

- 正式版 `vX.Y.Z`，非 Pre-release；测试版 `vX.Y.Z-beta.N` 等后缀，
  标记 Pre-release。
- 当前 v1.0.1（调试签名）资产名为 `sequetra-v1.0.1.apk`。首个正式
  签名版起，APK 命名 `Sequetra-vX.Y.Z.apk`，同步上传同名
  `.sha256` 校验文件；命名切换随 release workflow 改造一同落地，
  落地前不要提前改 README 的下载名。
- Tag、Release、APK 名、pubspec 版本、CHANGELOG 章节（`vX.Y.Z`）
  必须一致；versionCode 只增不减。
- 已发布资产不覆盖、不移动 tag；修复发新补丁版。Release 先建
  draft，核对资产名、哈希与证书指纹后再手动 publish。

## 正式签名（待维护者生成 keystore 并完成 workflow 改造后启用）

- 长期 Release Keystore 由维护者本地生成并离线备份（3-2-1），
  私钥不进仓库/聊天/云电脑；DN 只放项目名。
- GitHub Environment `release`（人工审批、仅 `main` 分支）注入
  4 个 Secrets：`ANDROID_KEYSTORE_BASE64` /
  `ANDROID_KEYSTORE_PASSWORD` / `ANDROID_KEY_ALIAS` /
  `ANDROID_KEY_PASSWORD`；证书 SHA-256 指纹放同 Environment 的
  Variable `ANDROID_CERT_SHA256`（64 位小写十六进制、无冒号），
  构建前核 keystore 指纹、构建后用 apksigner 复核 APK 签名，
  两处都必须与钉扎值一致。
- 缺任何签名配置时发布终止，绝不降级 debug 签名。
- 启用顺序：先以同一密钥发 `v1.1.0-beta.1`（Pre-release）验证
  签名链路与数据迁移，再发首个正式签名版 `v1.1.0`（pubspec
  同步升至 `1.1.0+22`）。正式签名启用后，把证书指纹补进本文与
  README，供用户自行 `apksigner verify --print-certs` 核对。
- 发布说明含 APK SHA-256、证书指纹、升级说明、已知问题。

## 调试签名迁移

v1.0.1 及更早为每包不同的 debug 证书，无法覆盖升级。首个正式
签名版需：导出备份 → 卸载旧版 → 安装新版 → 导入备份（选替换）。
未导出就卸载，数据无法恢复。
