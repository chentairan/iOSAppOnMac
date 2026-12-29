# iOSAppOnMac

一款原生 SwiftUI 编写的 macOS 图形化工具，用于在 **Apple Silicon（M1/M2/M3/M4）Mac** 上一键完成 iPhone / iPad 应用的 **App Store 搜索下载 → 本机 FairPlay 离线脱壳 → 转换为 macOS `.app` 安装运行**。

底层驱动基于 [`ipatool`](https://github.com/majd/ipatool) 与 [`unfairplay`](https://github.com/DrWhax/unfairplay)，全程**无需越狱、无需实体 iPhone/iPad、无需 Apple 开发者账号**。

> **合规与隐私声明**：本工具仅限用于你本人合法获取/购买的应用（个人备份、设备互通及授权研究）。FairPlay 模型文件、注册快照及默认脱壳产物包含与你 Apple ID 绑定的授权数据，请妥善保管，切勿分发或上传至公开仓库。

---

## 核心特性

- **内置「使用指引」与环境就绪检查**：自动检测 `ipatool`、`unfairplay`、FairPlay 模型目录权限与 Apple ID 登录状态，一步直达对应操作。
- **App Store 搜索与一键安装**：内置 Apple ID 登录（支持 2FA 双重认证）、按 iPadOS / iOS / macOS 平台搜索、一键串联下载 → 脱壳 → 转换安装到 `/Applications`。
- **本地 IPA 拖放处理**：支持拖放任意 `.ipa` 文件进行脱壳、校验（`verify`）、直接转换为原生 `.app`（Mac Catalyst 重定位 + 本地签名），或一键发送到 PlayCover 打开。
- **本机模型提取 & 跨 Mac 迁移（Mac B → Mac A）**：
  - 图形化调用系统管理员弹窗提取本机 FairPlay 模型；
  - 支持导出/导入模型文件夹及 `.snapshot` 注册快照；
  - 内置**「一键修复安全权限 (700/600)」**，自动满足 `unfairplay` 对模型目录的严格权限校验。
- **实时终端日志与产物管理**：底部可折叠日志控制台支持复制、清空和随时中止任务；统一管理工作目录（默认 `~/Downloads/iOSAppOnMac`）的 `.ipa` 和 `.app`。

---

## 环境要求

- **硬件与系统**：Apple Silicon（`arm64`）Mac，macOS 13.0 及以上。
- **依赖工具**：
  1. [`ipatool`](https://github.com/majd/ipatool/releases)：推荐安装到 `~/.local/bin/ipatool` 或通过 `brew install ipatool` 安装。
  2. [`unfairplay`](https://github.com/DrWhax/unfairplay/releases)：下载 `darwin/arm64` 预编译二进制或通过 `go build -o unfairplay ./cmd/unfairplay` 编译。
  3. *(可选)* [`PlayCover`](https://github.com/PlayCover/PlayCover)：如需键鼠映射、自定义窗口分辨率或伪装 iPad 机型运行游戏类应用时可选安装。

---

## 从源码编译

本仓库无任何第三方 SwiftPM 依赖，只需系统已安装 Xcode（含 Command Line Tools）：

```bash
git clone https://github.com/chentairan/iOSAppOnMac.git
cd iOSAppOnMac
chmod +x build.sh
./build.sh
```

编译完成后会生成经过本地 ad-hoc 签名的独立应用：`build/iOSAppOnMac.app`。可直接双击运行，或拖入 `/Applications` 文件夹。

---

## 快速上手

### 方式一：单台 Apple Silicon Mac 本机模式

1. **初始化 FairPlay 模型（仅首次需要）**
   - 登录 **Mac App Store**（使用拥有目标应用授权的 Apple ID）。
   - 从 Mac App Store 安装**任意一个**支持在 Mac 上运行的免费 iPhone/iPad 应用，并**打开运行一次**（用于触发系统初始化本地 FairPlay 授权数据库）。
   - 打开 `iOSAppOnMac.app` → 左侧 **「模型与环境配置」** → 确认 `ipatool` 和 `unfairplay` 路径均已就绪 → 点击 **「选择商店 App 提取模型」**，选中刚刚打开过的应用并输入管理员密码。
2. **登录 Apple ID 并搜索安装**
   - 进入 **「商店搜索与安装」**，使用**同一个 Apple ID** 登录 `ipatool`。
   - 选择 `iPadOS` 或 `iOS` 平台搜索目标应用，点击 **「一键安装到 Mac」** 即可自动完成下载、脱壳并安装到 `/Applications`。

### 方式二：跨 Mac 模式（Mac B 提取模型 → Mac A 安装运行）

如果你希望在另一台 Apple Silicon Mac（**Mac B**）上完成商店登录和提取，然后在主力机（**Mac A**）上离线脱壳和安装：

1. **在 Mac B 上**：
   - 登录 Mac App Store，安装任意支持 Mac 的免费 iPhone/iPad 应用并**打开运行一次**。
   - 打开 `iOSAppOnMac.app` → **「模型与环境配置」** → 点击 **「选择商店 App 提取模型」**。
   - 点击 **「导出模型文件夹」**，将生成的 `unfairplay-models` 文件夹通过安全方式（AirDrop / 加密 U 盘 / `scp`）拷贝到 Mac A。
2. **在 Mac A 上**：
   - 打开 `iOSAppOnMac.app` → **「模型与环境配置」** → 点击 **「导入模型文件夹（来自 Mac B）」**（软件会自动复制到 `~/Library/Application Support/unfairplay/models` 并设置 `700`/`600` 安全权限）。
   - 此后在 Mac A 上即可完全脱离 Mac B，直接搜索下载或拖入本地 IPA 离线脱壳与安装。

---

## 已知限制

- **不支持依赖受限权限（VPN / NetworkExtension / App Groups 等）的应用**：  
  `unfairplay convert-decrypted-ipa-macos` 会剥离原有签名与描述文件，仅保留基础的 `app-sandbox`、`files.user-selected.read-write`、`network.client` 三项权限做本地 ad-hoc 重签。因此，强依赖 `com.apple.developer.networking.networkextension`（Packet Tunnel）、`com.apple.developer.networking.vpn.api`、`com.apple.security.application-groups`、`iCloud` 等受限权限的代理 / VPN 类应用（如 Egern 等），在 SIP 开启且无 Apple 开发者描述文件的情况下，转换后通常会启动闪退或无法启用隧道能力。
- **覆盖保护与目录权限**：  
  当目标位置（如 `/Applications`）已存在同名 `.app` 时，应用会在覆盖前弹出显式确认提示，并将原有应用移入废纸篓（而非直接永久删除）；转换完成后会自动将 `.app` 目录权限从 `0700` 调整为标准的 `0755`（`go+rX`）。

---

## 常见问题

- **为什么提取模型前必须把商店 App「打开运行一次」？**  
  仅登录 Mac App Store 不会自动生成 iOS 应用所需的本地 FairPlay 密钥数据库（SIDB）。只有首次启动从商店安装的加密 iPhone/iPad 应用时，macOS 才会唤醒 `fairplayd` 完成本机硬件与当前 Apple ID 的授权同步落盘。提取完成后该临时 App 可以卸载。
- **报错 `FairPlay enrollment model directory must not be accessible by group or other users`？**  
  在「模型与环境配置」页面点击 **「一键修复安全权限 (700/600)」** 即可自动将模型目录设为 `700`、内部文件设为 `600`。
- **转换后的 `.app` 启动闪退怎么办？**  
  请先确认该应用不属于上述依赖 VPN / NetworkExtension / App Groups 的应用。对于普通应用或游戏，建议在「本地 IPA 处理」中选择 **「仅脱壳生成 IPA」**，然后通过 **PlayCover** 导入脱壳后的 `.ipa` 运行。

---

## 目录结构

```text
iOSAppOnMac/
├── Sources/
│   ├── iOSAppOnMacApp.swift   # 应用入口
│   ├── Models.swift           # 数据模型与导航定义
│   ├── ProcessRunner.swift    # 异步子进程与管理员授权执行封装
│   ├── AppViewModel.swift     # 核心状态与 ipatool/unfairplay 流程编排
│   ├── ContentView.swift      # 主窗口框架、侧边栏与实时日志控制台
│   ├── GuideView.swift        # 内置使用指引、环境检查清单与 FAQ
│   ├── StoreView.swift        # App Store 搜索、登录与一键安装
│   ├── LocalIPAView.swift     # 本地 IPA 拖放脱壳、校验与转换
│   ├── ModelSetupView.swift   # 工具路径、权限修复、模型提取与跨机迁移
│   └── OutputsView.swift      # 工作目录产物管理
├── Info.plist                 # macOS 应用元数据
├── build.sh                   # 纯命令行图标生成、编译与签名脚本
├── LICENSE                    # MIT License
└── README.md
```

## License

MIT License. 详见 [LICENSE](LICENSE)。
