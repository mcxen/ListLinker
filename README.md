
# ListLinker

一个基于 Flutter 开发的跨平台文件管理客户端，为 [OpenList](https://github.com/alist-org/alist) / [Alist](https://github.com/alist-org/alist) 文件管理服务器提供原生的移动端体验。

## 简介

ListLinker 是一款功能丰富的文件管理应用，支持 Android、iOS、macOS、Windows、Linux 和 Web 六大平台。它为用户提供了流畅的文件浏览、多媒体播放和文件管理体验，可随时随地连接您的 Alist 服务器，像使用本地文件管理器一样操作云端文件。

## 功能特性

**文件管理** — 浏览服务器文件与文件夹，支持文件搜索、收藏夹、最近访问记录，以及文件夹密码保护和双因素认证（2FA）。

**Everything 搜索** — 可独立连接 Everything HTTP 服务器，按文件类型、大小、路径和修改时间筛选或排序。支持目录浏览、下载、文本和图片预览，以及音视频播放和 PDF 阅读。

**多媒体播放** — 内置视频播放器（支持横屏、倍速播放、字幕、音轨切换、硬件加速），音频播放器（播放列表、后台播放、单曲循环、随机播放），图片浏览器（手势缩放、滑动浏览、保存至相册），以及 PDF 和文本文件预览。

**文件操作** — 支持文件下载管理（后台下载、断点续传、队列控制）、文件上传（图片、视频、文档）、复制/移动文件、删除与重命名、新建文件夹、分享文件链接。

**用户体验** — Material 3 设计语言，深色/浅色主题自动切换，中英双语支持，自适应界面设计，应用内版本更新检测。

## 技术架构

| 模块 | 技术选型 |
|------|---------|
| 框架 | Flutter 3.47.2 (Dart >=3.13) |
| 状态管理 | GetX |
| 网络请求 | Dio |
| 本地数据库 | Floor (SQLite) |
| 视频播放 | flutter_aliplayer / GSYVideoPlayer (Android) |
| 音频播放 | just_audio + just_audio_background |
| 图片加载 | extended_image |
| PDF 阅读 | flutter_pdfview |
| WebView | flutter_inappwebview |

## 支持平台

| 平台 | 最低版本 | 状态 |
|------|---------|------|
| Android | 5.0 (API 21) | ✅ |
| iOS | 15.0 | 需 Xcode 安装对应 iOS 平台 |
| macOS | — | ✅ |
| Windows | — | ✅ |
| Linux | — | ✅ |
| Web | — | ✅ |

## 快速开始

### 环境要求

- Flutter SDK >= 3.47.2
- Dart SDK >= 3.13
- [FVM](https://fvm.app/) (推荐，项目已配置 FVM)

### 构建步骤

```bash
# 1. 克隆仓库
git clone https://github.com/mcxen/ListLinker.git
cd ListLinker

# 2. 安装依赖
flutter pub get

# 3. 生成数据库代码（Floor）
flutter packages pub run build_runner build

# 4. 运行
flutter run
```

如果使用 FVM：

```bash
fvm install
fvm flutter pub get
fvm flutter packages pub run build_runner build
fvm flutter run
```

### 服务器配置

启动应用后在登录界面输入您的 Alist / OpenList 服务器地址（如 `http://example.com:5244` 或 `https://example.com`），填写用户名和密码后即可连接。也支持以游客模式匿名访问公开资源。

### Everything HTTP 服务器

1. 在电脑上启用 Everything 的 HTTP 服务器。若要预览或下载，请确认服务器允许读取对应文件。
2. 在 ListLinker 登录页或设置页打开 **Everything**，选择「添加服务器」，输入地址（例如 `http://192.168.1.10:8080`），测试连接后保存。无需登录 Alist。
3. 输入关键词或 Everything 搜索表达式。按回车会记录搜索词，可从历史菜单清空。桌面支持 `Ctrl+F` 或 `⌘F` 聚焦搜索框。
4. 点击搜索结果会进入对应目录并定位文件，返回时恢复之前的搜索词、结果列表、选择项和滚动位置。文件预览可长按或双击打开。宽屏并排显示搜索结果和预览，窄屏进入独立页面。文本最多读取前 256 KB。音视频通过 HTTP Range 边下边播；需要认证时经本地代理转发，无需先完整下载。

服务器地址和用户名保存在设备上，密码只在本次运行期间保留。HTTP 基本认证不会加密凭据，请使用可信局域网或通过 HTTPS 反向代理连接。手动下载的文件位于桌面系统下载目录或移动端应用文档目录的 `Everything` 子目录中。

## 项目结构

```
lib/
├── database/          # Floor 数据库定义与 DAO
├── entity/            # 数据模型与 JSON 序列化
├── generated/         # 生成的代码（主题色、JSON 解析）
├── l10n/              # 国际化资源（中/英）
├── net/               # 网络层（Dio 封装、拦截器、错误处理）
├── screen/            # 页面（文件列表、播放器、设置等）
├── util/              # 工具类（下载管理、文件类型、排序等）
├── widget/            # 自定义组件
├── router.dart        # 路由配置
└── main.dart          # 入口
```

## CI/CD

项目使用 GitHub Actions 实现全平台自动构建。每次推送至 `main` 分支或提交 Pull Request 时，将自动触发 Android、iOS、macOS、Windows、Linux 和 Web 六个平台的构建流水线，构建产物以 Artifact 形式上传。

iOS 的 `Runner.app` 和 `unsigned.ipa` 构建不需要签名，仅用于构建产物检查；可安装的签名 IPA 需要在仓库 Secrets 中配置 Apple Distribution 证书、Provisioning Profile 和 Team ID。当前仓库未配置这些 Secrets，因此 Release 中的 iOS IPA 明确标记为未签名，不能直接安装到普通 iPhone。

推送 `v*` 标签会单独触发 Release 工作流。Android 签名 APK、macOS 和 Windows 压缩包都构建成功后，工作流才会创建 GitHub Release。

## 截图

## 相关链接

- [Alist 项目](https://github.com/alist-org/alist) — 一个支持多种存储的文件列表程序
- [Flutter 官方文档](https://flutter.dev/docs)

## 贡献

欢迎提交 Issue 和 Pull Request。如果您有好的建议或发现了 Bug，请通过 [GitHub Issues](https://github.com/mcxen/ListLinker/issues) 反馈。

---

**当前版本**: 1.1.1+13
