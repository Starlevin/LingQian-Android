# 领签 LingQian · Android (Flutter v0.5.0)

本机加密存储、无云服务器的多平台 AI 签到客户端，基于 **Flutter + `prism_ui` 液态玻璃** 重构升级（包名保持 `com.qinghan.aicheckin`），与 Android 原生 `Keystore AES-GCM 256` 凭据库及 `JobScheduler` 后台巡检引擎深度协同。

## 支持的 8 大 AI 签到平台

| 平台 | 认证方式 | 说明 |
| --- | --- | --- |
| **WorkBuddy · 国内版** | 一键浏览器 OAuth（支持手动录入兜底） | 自动回退 `workbuddy.cn` / `codebuddy.cn` / `copilot.tencent.com`，支持 `refreshToken` 自动续期 |
| **WorkBuddy · 国际版** | 一键浏览器 OAuth（支持手动录入兜底） | 接入 `www.workbuddy.ai`，支持 `refreshToken` 自动续期 |
| **Trae · 国内版** | 手动粘贴 JWT（可选 Device ID） | 调用 `api.trae.cn` 每日积分签到接口 |
| **WPS 灵犀** | 手动粘贴 `wps_sid` Cookie | 每日签到领智点，展示连签天数 |
| **商汤小浣熊** | 手动粘贴 `xhx_token` / Cookie（可选 Org Code） | 先激活当日会话再领取每日积分（幂等） |
| **有道 LobsterAI** | 手动粘贴 `accessToken` + 可选 `refreshToken` | 自动探测活动位、签到并支持自动续期 |
| **NewAPI / AnyRouter** | 自定义 HTTPS 域名 + Cookie / Access Token | 通用 `/api/user/checkin`，支持 `New-Api-User` 请求头 |
| **Qoder · 国内版** | 一键浏览器 OAuth (PKCE S256) | 保留活动查询与福利领取（当前常无免费签到） |

> 注：以上新增接口均核实自开源签到社区（`AIcivilization/dsh-checkin-all`、`millylee/anyrouter-check-in`）公开协议；请以各平台最新政策与真机实测结果为准。

## 安全与隐私

- **纯本机运行**：无自建服务器、无遥测上报，所有凭据仅保存在 Android `Keystore AES-GCM 256` 中。
- **禁用自动备份**：`allowBackup="false"`、`fullBackupContent="false"`、`usesCleartextTraffic="false"`。
- **严格 HTTPS 白名单**：内置平台严格校验官方域名；通用中转站仅允许账号显式配置的合法 HTTPS 域名（拒绝 `http://`、`localhost` 与 IP 地址）。
- **前后台一致**：Dart 前台与 Kotlin `CheckinJob` 后台定时巡检（每 6 小时）共用同一套加密库与 8 平台签到逻辑。

## 从源码构建

环境要求：**Flutter 3.47+**（实测 Flutter 3.50.4 / Dart 3.14.4）、**JDK 17**、**Android SDK Platform 35+**。

```powershell
flutter pub get
flutter analyze
flutter test
flutter build apk --release --split-per-abi
```

正式签名可在本地或 CI 配置 `android/key.properties`（已被 `.gitignore` 忽略，请勿提交密钥）：

```properties
storeFile=/path/to/release.keystore
storePassword=...
keyAlias=...
keyPassword=...
```

未提供 `android/key.properties` 时自动退回 debug 签名（仍为完整 AOT `--release` 构建）。

## 历史分支

- `main`：保留早期原生 Kotlin `v0.1.0-alpha` 版本。
- `feat/flutter-v0.5.0`：Flutter + `prism_ui` 液态玻璃多平台重构版（由 `v0.4.3` 升级而来）。
