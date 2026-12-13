# 贡献说明

欢迎 Issue 与 Pull Request。

## 开发约定

- 先读 [DESIGN.md](DESIGN.md) 与 [docs/DEVELOPMENT.md](docs/DEVELOPMENT.md)：
  代码只引用设计 token，禁止页面魔法数与硬编码颜色；玻璃只在导航层。
- 改动前先定位问题，改后跑完整回归：`flutter analyze` + `flutter test`
  全绿再提交；未完成的功能不要声称通过。
- 一个 PR 只做一件事，说明改了什么、怎么验证的；涉及 UI 的附截图。
- 不要提交密钥、签名文件、私人邮箱或本地构建产物（.gitignore 已覆盖
  常见项，提交前自查 `git status`）。
- 第三方代码引入前先核对许可证：宽松协议（MIT / BSD / Apache-2.0）
  可用并登记到 THIRD_PARTY_NOTICES.md；升级依赖版本时同步更新
  THIRD_PARTY_NOTICES.md 的版本号与 Used-by；GPL 等 copyleft 代码
  不要复制进本仓库，也不要作为依赖引入。

## 提交身份

请使用与你 GitHub 账号关联的邮箱（推荐 noreply 隐私邮箱）提交，
不要伪造他人或机器人署名。

## 许可证

提交贡献即表示同意你的贡献按 Apache License 2.0 授权
（inbound = outbound），与仓库 [LICENSE](LICENSE) 一致。
