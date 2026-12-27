import SwiftUI

struct StoreView: View {
    @EnvironmentObject var vm: AppViewModel

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            // Header & Account Banner
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text("App Store 搜索与一键安装")
                        .font(.title2.bold())
                    Text("搜索 iPad/iOS 应用，一键完成下载、本机 FairPlay 脱壳并转换为 macOS 应用")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Spacer()
                accountBadge
            }

            // Search Bar
            HStack(spacing: 10) {
                TextField("输入应用名称，例如：微信、Goodnotes、哔哩哔哩…", text: $vm.searchQuery)
                    .textFieldStyle(.roundedBorder)
                    .onSubmit {
                        Task { await vm.searchApps() }
                    }

                Picker("平台", selection: $vm.searchPlatform) {
                    ForEach(AppPlatform.allCases) { p in
                        Text(p.label).tag(p)
                    }
                }
                .pickerStyle(.segmented)
                .frame(width: 210)

                Button {
                    Task { await vm.searchApps() }
                } label: {
                    Label("搜索", systemImage: "magnifyingglass")
                }
                .buttonStyle(.borderedProminent)
                .disabled(vm.isBusy || vm.searchQuery.trimmingCharacters(in: .whitespaces).isEmpty)
            }

            // Pipeline options bar
            HStack(spacing: 16) {
                Toggle("安装到 /Applications", isOn: $vm.installToApplications)
                Toggle("完成后自动打开", isOn: $vm.autoOpenAfterInstall)
                Toggle("去除账号信息", isOn: $vm.stripAccountData)
                Spacer()
                if !vm.modelPermissionsOK {
                    Button {
                        vm.selectedTab = .modelSetup
                    } label: {
                        Label("模型未就绪，去配置", systemImage: "exclamationmark.triangle.fill")
                            .font(.caption)
                    }
                    .buttonStyle(.bordered)
                    .tint(.orange)
                }
            }
            .toggleStyle(.checkbox)
            .font(.caption)

            Divider()

            // Search Results
            if vm.searchResults.isEmpty {
                VStack(spacing: 10) {
                    Image(systemName: "ipad.and.iphone")
                        .font(.system(size: 40))
                        .foregroundStyle(.tertiary)
                    Text("输入关键词搜索 App Store 应用")
                        .font(.headline)
                        .foregroundStyle(.secondary)
                    Text("提示：请先登录与提取 FairPlay 模型时相同的 Apple ID，然后点击「一键安装到 Mac」。")
                        .font(.caption)
                        .foregroundStyle(.tertiary)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ScrollView {
                    LazyVStack(spacing: 10) {
                        ForEach(vm.searchResults) { app in
                            AppResultRow(app: app)
                        }
                    }
                    .padding(.vertical, 4)
                }
            }
        }
        .padding(18)
    }

    private var accountBadge: some View {
        HStack(spacing: 8) {
            if let info = vm.accountInfo, let email = info.email {
                Image(systemName: "person.crop.circle.badge.checkmark")
                    .foregroundStyle(.green)
                VStack(alignment: .trailing, spacing: 1) {
                    Text(info.name ?? "已登录")
                        .font(.caption.weight(.medium))
                    Text(email)
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
                Button("切换") {
                    vm.loginEmail = email
                    vm.showLoginSheet = true
                }
                .controlSize(.small)
                Button("退出") {
                    Task { await vm.revokeIPAToolAuth() }
                }
                .controlSize(.small)
            } else {
                Image(systemName: "person.crop.circle.badge.exclamationmark")
                    .foregroundStyle(.orange)
                Text("未登录 Apple ID")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Button("登录 Apple ID") {
                    vm.showLoginSheet = true
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.small)
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .background(Color(nsColor: .controlBackgroundColor), in: RoundedRectangle(cornerRadius: 8))
    }
}

struct AppResultRow: View {
    @EnvironmentObject var vm: AppViewModel
    let app: AppSearchResult

    var body: some View {
        HStack(spacing: 12) {
            ZStack {
                RoundedRectangle(cornerRadius: 10)
                    .fill(Color.accentColor.opacity(0.12))
                    .frame(width: 44, height: 44)
                Image(systemName: "app.dashed")
                    .font(.title2)
                    .foregroundStyle(Color.accentColor)
            }

            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 8) {
                    Text(app.name)
                        .font(.headline)
                        .lineLimit(1)
                    Text("v\(app.version)")
                        .font(.caption2)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(Color.secondary.opacity(0.15), in: Capsule())
                    Text(app.formattedPrice)
                        .font(.caption2)
                        .foregroundStyle(app.formattedPrice == "免费" ? .green : .orange)
                }
                Text("\(app.bundleID)  ·  App ID: \(app.id)")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .textSelection(.enabled)
            }

            Spacer()

            Button("仅下载 IPA") {
                Task { await vm.downloadApp(app, runFullPipeline: false) }
            }
            .disabled(vm.isBusy)

            Button {
                Task { await vm.downloadApp(app, runFullPipeline: true) }
            } label: {
                Label("一键安装到 Mac", systemImage: "arrow.down.app.fill")
            }
            .buttonStyle(.borderedProminent)
            .disabled(vm.isBusy)
        }
        .padding(12)
        .background(Color(nsColor: .controlBackgroundColor), in: RoundedRectangle(cornerRadius: 10))
    }
}

struct LoginSheet: View {
    @EnvironmentObject var vm: AppViewModel

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("登录 Apple ID (ipatool)")
                .font(.title3.bold())
            Text("请使用与提取 FairPlay 模型时相同的 Apple ID。凭据仅传递给本机 ipatool 并保存在系统钥匙串中。")
                .font(.caption)
                .foregroundStyle(.secondary)

            Form {
                TextField("Apple ID 邮箱", text: $vm.loginEmail)
                SecureField("密码", text: $vm.loginPassword)
                if vm.loginNeeds2FA || !vm.loginAuthCode.isEmpty {
                    TextField("6 位双重认证验证码", text: $vm.loginAuthCode)
                }
            }
            .formStyle(.grouped)

            if !vm.loginErrorMessage.isEmpty {
                Text(vm.loginErrorMessage)
                    .font(.caption)
                    .foregroundStyle(vm.loginNeeds2FA ? .orange : .red)
                    .fixedSize(horizontal: false, vertical: true)
            }

            HStack {
                Button("取消") {
                    vm.showLoginSheet = false
                }
                .keyboardShortcut(.cancelAction)

                Spacer()

                Button {
                    Task { await vm.loginIPATool() }
                } label: {
                    if vm.isBusy {
                        ProgressView().controlSize(.small)
                    } else {
                        Text(vm.loginNeeds2FA ? "提交验证码并登录" : "登录")
                    }
                }
                .buttonStyle(.borderedProminent)
                .keyboardShortcut(.defaultAction)
                .disabled(vm.isBusy || vm.loginEmail.isEmpty || vm.loginPassword.isEmpty)
            }
        }
        .padding(20)
        .frame(width: 440)
    }
}
