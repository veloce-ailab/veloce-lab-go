# Veloce Lab Go

**Veloce Lab Go** 是 [Veloce Lab (`veloce-ailab/veloce-lab`)](https://github.com/veloce-ailab/veloce-lab) 的 Flutter Android 移动端客户端。

与普通的远程套壳不同，Veloce Lab Go 在 Android 本机内置 **PRoot Linux (Ubuntu 24.04) 工作环境**，将完整的 Veloce Lab 服务端（Node.js 24 LTS + Yarn 4 + YumeriJS + Git/Python/构建工具）直接运行在手机本地的 PRoot 容器内，并通过内置 WebView 呈现完整的 Web 工作台，同时提供独立的「实例主页」随时监控和管理运行状态。

## 致谢

感谢 **DSH GO** 项目提供的 UI 设计参考，本项目的聊天主页、侧边栏、终端等界面风格深受其启发。

## 主题色

在「设置 → 外观 → 主题色」中可自定义应用主题色，默认为绿色，支持一键恢复默认。

## 许可证

本项目基于 [GNU General Public License v3.0](LICENSE)（GPLv3）开源。

## 核心架构

1. **Android 原生 PRoot 运行时 (`android/app/src/main/kotlin/com/velocelab/go/`)**
   - **`ProotEnvironment.kt`**：
     - 采用 `jniLibs` + `extractNativeLibs="true"` 方案，将 `libproot.so` 与 `libproot-loader.so` 释放到 Android `nativeLibraryDir`，兼容 Android 10–15 的 W^X（应用数据目录不可执行）限制。
     - 自动下载并解压官方 **Ubuntu 26.04 Base Rootfs**（支持 `arm64-v8a` / `x86_64`，内置 TUNA 国内镜像源加速）。
     - 自动挂载 `/dev`、`/proc`、`/sys` 及兼容 Android SELinux 的伪 `/proc` 文件（`stat`、`loadavg`、`uptime`、`version`、`vmstat`），并启用 `--link2symlink`。
     - 在 PRoot 容器内自动安装 **Node.js 24 LTS**（满足 Veloce Lab 内置 `node:sqlite` 依赖）、Git、Python3、make/g++、Corepack 与 Yarn 4.14.1。
     - **按 `yumeri.json` 安装，而不是克隆仓库**（`YumeriManifest.kt`）：`yumeri.json` 里的插件清单是部署的唯一事实来源，安装时据此生成 `package.json` 依赖并执行 `yarn install`，因此安装内容就是清单声明的内容，升级也只受发布版本影响，不必和上游仓库的改动合并。
     - 内置插件模板 `assets/yumeri.template.json`：首次安装用它初始化 `yumeri.json`，之后永远以用户自己的配置为准。尚未发布到 npm 的插件会被跳过并在日志中列出，而不是让整次安装失败。
     - `.yarnrc.yml` 使用 `nodeLinker: node-modules` 且 `enableScripts: true`，保证 `node-pty` 等原生模块被真正编译出来。
   - **`ProotForegroundService.kt`**：
     - 通过 Android 前台服务（Foreground Service）与部分唤醒锁（`WakeLock`）保活 PRoot 内的 Veloce Lab 后端进程，通知栏常驻显示运行状态并支持一键停止。
   - **`MainActivity.kt`**：
     - 通过 `MethodChannel` 与 `EventChannel` 向 Flutter 暴露环境状态查询、首次初始化、启停服务、实时日志流、任意 PRoot 命令执行、`yumeri.json` 读写等能力。

2. **Flutter 客户端界面 (`lib/`)**
   - **首次启动引导 (`SetupScreen`)**：可视化展示 Rootfs 下载/解压 -> Node 24 安装 -> Veloce Lab 依赖安装三步进度与实时终端输出，支持国内镜像源、端口、Dev/Prod 模式配置。
   - **实例主页 (`HomeScreen`)**：随时返回查看实例运行状态（运行中/启动中/已停止/异常）、HTTP 健康检查、运行时长、PID、端口、容器磁盘占用、一键进入工作台/启停/重启/更新 Veloce Lab。
   - **WebView 工作台 (`WorkspaceWebViewScreen`)**：使用 `IndexedStack` 保活 WebView 会话，顶部精简状态栏（或全屏悬浮胶囊）带实时状态指示灯，可随时一键返回主页检查实例状态而不会丢失当前网页会话。
   - **PRoot 控制台 (`TerminalScreen`)**：实时查看 `stdout`/`stderr`/系统日志，并支持直接输入 Linux 命令在 PRoot Ubuntu 环境中执行调试。
   - **设置与配置 (`SettingsScreen`)**：与 Web 控制台的「设置」保持一致的五大分组——

     > 插件清单改动后，可在「容器环境与构建 → 重装 Veloce Lab 本体」按最新清单重建；该操作默认保留 `data` 目录（SQLite 数据库、上传文件与记忆）。「插件更新」页面会从 npm registry 检查已声明插件的发布版本，并支持一键更新——由于插件之间共享依赖，更新方式同样是整体重装。

     - *账户*：账户资料编辑、登录/退出、修改密码（服务端未开放该接口时会明确提示）。
     - *外观与通知*：可自定义主题色（带实时预览）、通知类型开关与消息中心（已读/删除/清空/测试消息）。
     - *模型与对话*：渠道与模型（搜索、上游测活、模型同步）、助理管理（技能/MCP/知识库挂载与预设对话）、助手偏好（标题生成模型与审批助理）。
     - *连接与运行环境*：本地 PRoot / 远程实例切换（切换前自动连通性校验）、容器引擎与运行模式、开机自启、就绪自动进入工作台、挂载 `/sdcard`、国内镜像源、内置 `yumeri.json` 编辑器、一键重置 PRoot 环境。
     - *管理与统计*：插件管理（启用/禁用/重载、按 schema 自动生成配置表单、npm 安装）、已注册工具列表、用量统计、关于页（版本与运行环境）。

## 本地构建步骤

### 前置要求
- Flutter SDK >= 3.22 (Dart >= 3.4)
- Android SDK (API 35) & JDK 17
- Linux / macOS shell（用于运行 PRoot 二进制拉取脚本：`curl`、`ar`、`tar`）

### 1. 拉取 PRoot 原生库
Android 10+ 要求可执行二进制位于 APK 的 `jniLibs` 中。构建前先运行脚本从 Termux 官方源拉取 `proot`、`loader` 和 `libtalloc`：

```bash
chmod +x scripts/fetch_proot_libs.sh
./scripts/fetch_proot_libs.sh
```

脚本会自动生成：
- `android/app/src/main/jniLibs/arm64-v8a/{libproot.so,libproot-loader.so,libtalloc.so.2}`
- `android/app/src/main/jniLibs/x86_64/{libproot.so,libproot-loader.so,libtalloc.so.2}`

### 2. 安装依赖并构建 APK

```bash
flutter pub get
flutter build apk --release --split-per-abi
```

生成的 APK 位于 `build/app/outputs/flutter-apk/`（真机一般安装 `app-arm64-v8a-release.apk`）。

> 也可以直接推送到 GitHub，仓库已内置 `.github/workflows/build-android.yml` 自动拉取 PRoot 库并构建 Release APK。
