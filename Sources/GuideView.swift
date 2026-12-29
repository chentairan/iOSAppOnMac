import SwiftUI

struct GuideView: View {
    @EnvironmentObject var vm: AppViewModel
    @State private var selectedMode: Int = 0 // 0: 单台 Mac, 1: 跨 Mac (Mac B -> Mac A)

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                // Header
                VStack(alignment: .leading, spacing: 4) {
                    Text("欢迎使用 iOSAppOnMac")
                        .font(.title2.bold())
                    Text("在 Apple Silicon Mac 本机完成 iPhone / iPad 应用的下载、FairPlay 离线脱壳与 macOS 应用转换（无需越狱、无需实体 iPhone/iPad、无需 Xcode）。")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }

                // Live Readiness Checklist
                GroupBox("当前环境就绪检查") {
                    VStack(spacing: 8) {
                        checkRow(
                            title: "ipatool（用于登录 Apple ID、搜索并下载 IPA）",
                            ok: vm.ipatoolVersion != nil,
                            detail: vm.ipatoolVersion ?? "未配置，请安装并在「模型与环境配置」中指定路径",
                            actionTitle: vm.ipatoolVersion == nil ? "去配置" : nil
                        ) {
                            vm.selectedTab = .modelSetup
                        }
                        Divider()
                        checkRow(
                            title: "unfairplay（用于提取模型、离线脱壳并转换为 .app）",
                            ok: vm.unfairplayVersion != nil,
                            detail: vm.unfairplayVersion ?? "未配置，请在「模型与环境配置」中指定路径",
                            actionTitle: vm.unfairplayVersion == nil ? "去配置" : nil
                        ) {
                            vm.selectedTab = .modelSetup
                        }
                        Divider()
                        checkRow(
                            title: "FairPlay 本机模型与目录权限（700 / 600）",
                            ok: vm.modelPermissionsOK,
                            detail: vm.modelPermissionMessage,
                            actionTitle: vm.modelPermissionsOK ? nil : (vm.modelCount > 0 ? "一键修复权限" : "去提取/导入")
                        ) {
                            if vm.modelCount > 0 {
                                vm.fixModelPermissions()
                            } else {
                                vm.selectedTab = .modelSetup
                            }
                        }
                        Divider()
                        checkRow(
                            title: "Apple ID 登录状态（需与提取模型时同一账号）",
                            ok: vm.accountInfo?.email != nil,
                            detail: vm.accountInfo?.email ?? "未登录，登录后即可直接搜索并下载商店应用",
                            actionTitle: vm.accountInfo?.email == nil ? "立即登录" : nil
                        ) {
                            vm.showLoginSheet = true
                        }
                    }
                    .padding(6)
                }

                // Mode Picker
                VStack(alignment: .leading, spacing: 10) {
                    HStack {
                        Text("操作流程指引")
                            .font(.headline)
                        Spacer()
                        Picker("使用场景", selection: $selectedMode) {
                            Text("单台 Mac 本机模式").tag(0)
                            Text("跨 Mac 模式（Mac B 提取 → Mac A 安装）").tag(1)
                        }
                        .pickerStyle(.segmented)
                        .frame(width: 360)
                    }

                    if selectedMode == 0 {
                        singleMacSteps
                    } else {
                        crossMacSteps
                    }
                }

                // FAQ
                GroupBox("常见问题（FAQ）") {
                    VStack(alignment: .leading, spacing: 10) {
                        faqItem(
                            q: "为什么提取模型前必须把商店里的 iOS/iPadOS 应用「打开运行一次」？",
                            a: "仅登录 Mac App Store 不会自动初始化 iOS 应用所需的 FairPlay 本地密钥数据库（SIDB）。只有首次启动商店里的加密 iPhone/iPad 应用时，macOS 才会调用 fairplayd 同步并落盘当前账号的授权密钥；提取完成后该临时应用可以卸载。"
                        )
                        Divider()
                        faqItem(
                            q: "脱壳报错：model directory must not be accessible by group or other users？",
                            a: "unfairplay 要求模型目录权限必须为 700、内部模型文件权限为 600。点击上方或「模型与环境配置」中的「一键修复安全权限 (700/600)」即可自动解决。"
                        )
                        Divider()
                        faqItem(
                            q: "哪些类型的应用不支持通过本流程转换运行？（如代理 / VPN 类应用）",
                            a: "依赖受限系统权限的应用——例如 VPN / NetworkExtension（Packet Tunnel）、App Groups（group.*）、iCloud、Push 等（典型如 Egern 等网络代理工具）——暂不支持通过本流程转换运行。原因在于 unfairplay convert-decrypted-ipa-macos 会剥离原有签名与描述文件，仅保留基础沙盒与网络客户端权限做 ad-hoc 重签；在 SIP 开启且无 Apple 开发者描述文件的情况下，这类应用启动后会因缺失权限/容器而闪退或无法开启隧道。"
                        )
                        Divider()
                        faqItem(
                            q: "转换后的 .app 打开闪退怎么办？",
                            a: "请先确认该应用不属于上述强依赖 VPN/NetworkExtension/App Groups 的应用。对于普通应用或游戏，若原生转换后闪退，建议在「本地 IPA 处理」中选择「仅脱壳生成 IPA」，再用 PlayCover 导入脱壳后的 .ipa 并调整模拟机型（如 iPad Pro）运行。"
                        )
                        Divider()
                        faqItem(
                            q: "隐私与合规提示",
                            a: "FairPlay 模型、注册快照（.snapshot）及默认脱壳产物包含与你 Apple ID 绑定的授权数据，请仅用于本人合法获取的应用备份与互通，切勿分享给他人或上传公开仓库。"
                        )
                    }
                    .padding(6)
                }
            }
            .padding(18)
        }
    }

    private var singleMacSteps: some View {
        VStack(spacing: 10) {
            stepCard(
                number: "1",
                title: "初始化本机 FairPlay 模型（仅首次需要）",
                description: "登录 Mac App Store（使用你的 Apple ID），随便安装任意一个支持在 Mac 运行的免费 iPhone/iPad 应用并【打开运行一次】。随后进入「模型与环境配置」，点击「选择商店 App 提取模型」即可生成可复用的本机模型。",
                buttonTitle: "前往模型配置"
            ) {
                vm.selectedTab = .modelSetup
            }

            stepCard(
                number: "2",
                title: "登录同一个 Apple ID 并搜索应用",
                description: "进入「商店搜索与安装」，使用与第一步相同的 Apple ID 登录 ipatool，切换 iPadOS / iOS 平台搜索目标应用。",
                buttonTitle: "前往商店搜索"
            ) {
                vm.selectedTab = .store
            }

            stepCard(
                number: "3",
                title: "一键下载、离线脱壳并安装到 /Applications",
                description: "在搜索结果中点击「一键安装到 Mac」，工具会自动完成 IPA 下载、FairPlay 脱壳、Mac Catalyst 重定位与本地签名，并自动启动安装好的应用。",
                buttonTitle: nil,
                action: nil
            )
        }
    }

    private var crossMacSteps: some View {
        VStack(spacing: 10) {
            stepCard(
                number: "1",
                title: "在 Mac B（Apple Silicon）上打开一次商店 App 并提取模型",
                description: "在已登录 Mac App Store 的 Mac B 上安装任意支持 Mac 的免费 iPhone/iPad 应用并【打开运行一次】；运行 iOSAppOnMac 进入「模型与环境配置」→ 点击「选择商店 App 提取模型」，再点击「导出模型文件夹」（或导出 .snapshot 快照）。",
                buttonTitle: "打开模型配置"
            ) {
                vm.selectedTab = .modelSetup
            }

            stepCard(
                number: "2",
                title: "将模型文件夹传回 Mac A 并导入",
                description: "通过 AirDrop / 加密 U 盘 / scp 将 Mac B 导出的 unfairplay-models 文件夹传到 Mac A；在 Mac A 的「模型与环境配置」中点击「导入模型文件夹（来自 Mac B）」，软件会自动复制并设置 700/600 安全权限。",
                buttonTitle: "去导入模型"
            ) {
                vm.selectedTab = .modelSetup
            }

            stepCard(
                number: "3",
                title: "在 Mac A 上下载、脱壳并安装",
                description: "模型导入后即可脱离 Mac B 离线工作：在「商店搜索与安装」用同一 Apple ID 搜索并一键安装，或在「本地 IPA 处理」直接拖入已下载的 .ipa 完成脱壳与转换。",
                buttonTitle: "前往本地 IPA 处理"
            ) {
                vm.selectedTab = .localIPA
            }
        }
    }

    private func checkRow(
        title: String,
        ok: Bool,
        detail: String,
        actionTitle: String?,
        action: @escaping () -> Void
    ) -> some View {
        HStack(spacing: 10) {
            Image(systemName: ok ? "checkmark.circle.fill" : "exclamationmark.triangle.fill")
                .foregroundStyle(ok ? Color.green : Color.orange)
                .font(.title3)
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.subheadline.weight(.medium))
                Text(detail)
                    .font(.caption)
                    .foregroundStyle(ok ? Color.secondary : Color.orange)
            }
            Spacer()
            if let actionTitle = actionTitle {
                Button(actionTitle, action: action)
                    .controlSize(.small)
                    .buttonStyle(.borderedProminent)
                    .tint(ok ? .accentColor : .orange)
            }
        }
    }

    private func stepCard(
        number: String,
        title: String,
        description: String,
        buttonTitle: String?,
        action: (() -> Void)?
    ) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Text(number)
                .font(.headline)
                .foregroundStyle(.white)
                .frame(width: 26, height: 26)
                .background(Color.accentColor, in: Circle())

            VStack(alignment: .leading, spacing: 4) {
                Text(title)
                    .font(.subheadline.bold())
                Text(description)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            Spacer()

            if let buttonTitle = buttonTitle, let action = action {
                Button(buttonTitle, action: action)
                    .controlSize(.small)
            }
        }
        .padding(12)
        .background(Color(nsColor: .controlBackgroundColor), in: RoundedRectangle(cornerRadius: 10))
    }

    private func faqItem(q: String, a: String) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text("Q：\(q)")
                .font(.subheadline.weight(.semibold))
            Text(a)
                .font(.caption)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}
