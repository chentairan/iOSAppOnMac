import AppKit
import Foundation
import SwiftUI

@MainActor
final class AppViewModel: ObservableObject {
    // MARK: - Navigation & Global UI State
    @Published var selectedTab: SidebarTab = .guide
    @Published var isBusy: Bool = false
    @Published var statusText: String = "就绪"
    @Published var currentStepLabel: String = ""
    @Published var showConsole: Bool = true
    @Published var logs: [LogEntry] = []

    // MARK: - Tool & Path Settings (persisted via UserDefaults)
    @Published var ipatoolPath: String {
        didSet { UserDefaults.standard.set(ipatoolPath, forKey: "ipatoolPath") }
    }
    @Published var unfairplayPath: String {
        didSet { UserDefaults.standard.set(unfairplayPath, forKey: "unfairplayPath") }
    }
    @Published var modelDirPath: String {
        didSet { UserDefaults.standard.set(modelDirPath, forKey: "modelDirPath") }
    }
    @Published var workDirPath: String {
        didSet { UserDefaults.standard.set(workDirPath, forKey: "workDirPath") }
    }

    // MARK: - Environment Status
    @Published var ipatoolVersion: String?
    @Published var unfairplayVersion: String?
    @Published var playCoverInstalled: Bool = false
    @Published var modelCount: Int = 0
    @Published var modelPermissionsOK: Bool = false
    @Published var modelPermissionMessage: String = "未检测到模型目录"

    // MARK: - App Store / ipatool State
    @Published var accountInfo: IPAToolAccountInfo?
    @Published var searchQuery: String = ""
    @Published var searchPlatform: AppPlatform = .ipad
    @Published var searchLimit: Int = 10
    @Published var searchResults: [AppSearchResult] = []
    @Published var showLoginSheet: Bool = false
    @Published var loginEmail: String = ""
    @Published var loginPassword: String = ""
    @Published var loginAuthCode: String = ""
    @Published var loginNeeds2FA: Bool = false
    @Published var loginErrorMessage: String = ""

    // MARK: - Local IPA Options
    @Published var selectedIPAPath: String = ""
    @Published var stripAccountData: Bool = false
    @Published var autoConvertToMacApp: Bool = true
    @Published var installToApplications: Bool = true
    @Published var autoOpenAfterInstall: Bool = true
    @Published var overwriteExisting: Bool = true

    // MARK: - Outputs
    @Published var outputItems: [OutputItem] = []

    private let runner = ProcessRunner()

    static var defaultModelDir: String {
        "\(NSHomeDirectory())/Library/Application Support/unfairplay/models"
    }

    static var defaultWorkDir: String {
        "\(NSHomeDirectory())/Downloads/iOSAppOnMac"
    }

    init() {
        let savedIpatool = UserDefaults.standard.string(forKey: "ipatoolPath") ?? ""
        let savedUnfairplay = UserDefaults.standard.string(forKey: "unfairplayPath") ?? ""
        let savedModelDir = UserDefaults.standard.string(forKey: "modelDirPath") ?? Self.defaultModelDir
        let savedWorkDir = UserDefaults.standard.string(forKey: "workDirPath") ?? Self.defaultWorkDir

        self.ipatoolPath = savedIpatool.isEmpty ? Self.detectBinary(named: "ipatool") : savedIpatool
        self.unfairplayPath = savedUnfairplay.isEmpty ? Self.detectBinary(named: "unfairplay") : savedUnfairplay
        self.modelDirPath = savedModelDir
        self.workDirPath = savedWorkDir

        try? FileManager.default.createDirectory(atPath: workDirPath, withIntermediateDirectories: true)

        Task {
            await refreshEnvironment()
        }
    }

    // MARK: - Binary Detection
    static func detectBinary(named name: String) -> String {
        let home = NSHomeDirectory()
        let candidates = [
            "\(home)/.local/bin/\(name)",
            "/opt/homebrew/bin/\(name)",
            "/usr/local/bin/\(name)",
            "\(home)/Downloads/\(name)",
            "\(home)/Downloads/\(name)/\(name)",
            "\(home)/\(name)/\(name)",
            "\(home)/Desktop/\(name)"
        ]
        for path in candidates {
            if FileManager.default.isExecutableFile(atPath: path) {
                return path
            }
        }
        return ""
    }

    // MARK: - Logging
    func log(_ level: LogEntry.Level, _ message: String) {
        let trimmed = message.trimmingCharacters(in: .newlines)
        guard !trimmed.isEmpty else { return }
        for line in trimmed.components(separatedBy: .newlines) {
            logs.append(LogEntry(timestamp: Date(), level: level, message: line))
        }
        if logs.count > 1000 {
            logs.removeFirst(logs.count - 1000)
        }
    }

    func clearLogs() {
        logs.removeAll()
    }

    func cancelCurrentTask() {
        runner.cancelCurrent()
        log(.warning, "已请求中止当前任务")
        statusText = "已中止"
        isBusy = false
        currentStepLabel = ""
    }

    // MARK: - Environment Refresh
    func refreshEnvironment() async {
        // Re-detect if empty or missing
        if ipatoolPath.isEmpty || !FileManager.default.isExecutableFile(atPath: ipatoolPath) {
            let detected = Self.detectBinary(named: "ipatool")
            if !detected.isEmpty { ipatoolPath = detected }
        }
        if unfairplayPath.isEmpty || !FileManager.default.isExecutableFile(atPath: unfairplayPath) {
            let detected = Self.detectBinary(named: "unfairplay")
            if !detected.isEmpty { unfairplayPath = detected }
        }

        // Check PlayCover
        playCoverInstalled = FileManager.default.fileExists(atPath: "/Applications/PlayCover.app")

        // Check ipatool version
        if FileManager.default.isExecutableFile(atPath: ipatoolPath) {
            if let res = try? await runner.run(executable: ipatoolPath, arguments: ["--version"]), res.exitCode == 0 {
                ipatoolVersion = res.stdout.trimmingCharacters(in: .whitespacesAndNewlines)
            } else {
                ipatoolVersion = nil
            }
        } else {
            ipatoolVersion = nil
        }

        // Check unfairplay version
        if FileManager.default.isExecutableFile(atPath: unfairplayPath) {
            if let res = try? await runner.run(executable: unfairplayPath, arguments: ["--version"]), res.exitCode == 0 {
                unfairplayVersion = res.stdout.trimmingCharacters(in: .whitespacesAndNewlines)
            } else {
                unfairplayVersion = nil
            }
        } else {
            unfairplayVersion = nil
        }

        checkModelDirectory()
        await refreshAccountInfo()
        refreshOutputs()
    }

    func checkModelDirectory() {
        let fm = FileManager.default
        var isDir: ObjCBool = false
        guard fm.fileExists(atPath: modelDirPath, isDirectory: &isDir), isDir.boolValue else {
            modelCount = 0
            modelPermissionsOK = false
            modelPermissionMessage = "模型目录不存在，请先在本机提取或从 Mac B 导入"
            return
        }

        let files = (try? fm.contentsOfDirectory(atPath: modelDirPath))?.filter { !$0.hasPrefix(".") } ?? []
        modelCount = files.count

        // Check directory permission (no group/other access: mode & 0o077 == 0)
        var permIssues: [String] = []
        if let attrs = try? fm.attributesOfItem(atPath: modelDirPath),
           let posix = attrs[.posixPermissions] as? Int {
            if (posix & 0o077) != 0 {
                permIssues.append(String(format: "模型目录权限为 %03o（需 700）", posix & 0o777))
            }
        }
        for file in files {
            let fullPath = (modelDirPath as NSString).appendingPathComponent(file)
            if let attrs = try? fm.attributesOfItem(atPath: fullPath),
               let posix = attrs[.posixPermissions] as? Int {
                if (posix & 0o077) != 0 {
                    permIssues.append(String(format: "%@ 权限为 %03o（需 600）", file, posix & 0o777))
                }
            }
        }

        if modelCount == 0 {
            modelPermissionsOK = false
            modelPermissionMessage = "目录存在但未发现模型文件"
        } else if !permIssues.isEmpty {
            modelPermissionsOK = false
            modelPermissionMessage = permIssues.joined(separator: "；")
        } else {
            modelPermissionsOK = true
            modelPermissionMessage = "正常（已找到 \(modelCount) 个模型文件，权限符合要求）"
        }
    }

    func fixModelPermissions() {
        let fm = FileManager.default
        do {
            try fm.createDirectory(atPath: modelDirPath, withIntermediateDirectories: true)
            let parent = (modelDirPath as NSString).deletingLastPathComponent
            if (parent as NSString).lastPathComponent == "unfairplay" {
                try? fm.setAttributes([.posixPermissions: 0o700], ofItemAtPath: parent)
            }
            try fm.setAttributes([.posixPermissions: 0o700], ofItemAtPath: modelDirPath)
            let files = (try? fm.contentsOfDirectory(atPath: modelDirPath)) ?? []
            for file in files where !file.hasPrefix(".") {
                let fullPath = (modelDirPath as NSString).appendingPathComponent(file)
                var isDir: ObjCBool = false
                if fm.fileExists(atPath: fullPath, isDirectory: &isDir) {
                    try fm.setAttributes(
                        [.posixPermissions: isDir.boolValue ? 0o700 : 0o600],
                        ofItemAtPath: fullPath
                    )
                }
            }
            log(.success, "已修复模型目录权限（目录 700 / 文件 600）")
            checkModelDirectory()
        } catch {
            log(.error, "修复权限失败：\(error.localizedDescription)")
        }
    }

    // MARK: - ipatool Auth & Search
    func refreshAccountInfo() async {
        guard FileManager.default.isExecutableFile(atPath: ipatoolPath) else {
            accountInfo = nil
            return
        }
        do {
            let res = try await runner.run(
                executable: ipatoolPath,
                arguments: ["auth", "info", "--format", "json", "--non-interactive"]
            )
            if res.exitCode == 0, let data = res.stdout.data(using: .utf8),
               let info = try? JSONDecoder().decode(IPAToolAccountInfo.self, from: data),
               let email = info.email, !email.isEmpty {
                accountInfo = info
            } else {
                accountInfo = nil
            }
        } catch {
            accountInfo = nil
        }
    }

    func loginIPATool() async {
        guard FileManager.default.isExecutableFile(atPath: ipatoolPath) else {
            loginErrorMessage = "未找到 ipatool，请先在「模型与环境配置」中指定路径"
            return
        }
        guard !loginEmail.isEmpty, !loginPassword.isEmpty else {
            loginErrorMessage = "请输入 Apple ID 邮箱和密码"
            return
        }

        isBusy = true
        loginErrorMessage = ""
        statusText = "正在登录 Apple ID..."
        defer {
            isBusy = false
            statusText = "就绪"
        }

        var args = [
            "auth", "login",
            "--email", loginEmail,
            "--password", loginPassword,
            "--non-interactive",
            "--format", "json"
        ]
        if !loginAuthCode.trimmingCharacters(in: .whitespaces).isEmpty {
            args.append(contentsOf: ["--auth-code", loginAuthCode.trimmingCharacters(in: .whitespaces)])
        }

        log(.command, "ipatool auth login --email \(loginEmail) --password ****** --non-interactive")

        do {
            let res = try await runner.run(executable: ipatoolPath, arguments: args)
            let combined = (res.stdout + "\n" + res.stderr).trimmingCharacters(in: .whitespacesAndNewlines)
            let requires2FA =
                combined.localizedCaseInsensitiveContains("2fa") ||
                combined.localizedCaseInsensitiveContains("auth-code") ||
                combined.localizedCaseInsensitiveContains("auth code") ||
                combined.localizedCaseInsensitiveContains("two-factor") ||
                combined.localizedCaseInsensitiveContains("verification")

            if requires2FA {
                loginNeeds2FA = true
                loginErrorMessage = "需要双重认证（2FA）：请在受信任设备查看 6 位验证码，填入上方「验证码」框后再次点击登录。"
                log(.warning, "登录需要双重认证（2FA）验证码")
                return
            }

            if res.exitCode == 0 {
                await refreshAccountInfo()
                if let email = accountInfo?.email, !email.isEmpty {
                    log(.success, "Apple ID 登录成功（\(email)）")
                    loginPassword = ""
                    loginAuthCode = ""
                    loginNeeds2FA = false
                    showLoginSheet = false
                } else {
                    loginNeeds2FA = true
                    loginErrorMessage = combined.isEmpty
                        ? "登录命令已返回但未检测到有效账号，可能需要 2FA 验证码，请填入验证码后重试。"
                        : "登录未生效（未写入有效账号）：\(combined)"
                    log(.warning, "ipatool 返回退出码 0，但未读取到有效登录账号：\(combined)")
                }
            } else {
                loginErrorMessage = combined.isEmpty ? "登录失败（退出码 \(res.exitCode)）" : combined
                log(.error, "登录失败：\(loginErrorMessage)")
            }
        } catch {
            loginErrorMessage = error.localizedDescription
            log(.error, "执行 ipatool 登录失败：\(error.localizedDescription)")
        }
    }

    func revokeIPAToolAuth() async {
        guard FileManager.default.isExecutableFile(atPath: ipatoolPath) else { return }
        isBusy = true
        defer { isBusy = false }
        log(.command, "ipatool auth revoke")
        _ = try? await runner.run(executable: ipatoolPath, arguments: ["auth", "revoke", "--non-interactive"])
        accountInfo = nil
        log(.info, "已退出当前 Apple ID 登录")
    }

    func searchApps() async {
        let term = searchQuery.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !term.isEmpty else { return }
        guard FileManager.default.isExecutableFile(atPath: ipatoolPath) else {
            log(.error, "未找到 ipatool，请先在「模型与环境配置」中设置路径")
            return
        }

        isBusy = true
        statusText = "正在搜索 App Store..."
        currentStepLabel = "搜索「\(term)」"
        defer {
            isBusy = false
            statusText = "就绪"
            currentStepLabel = ""
        }

        let args = [
            "search", term,
            "--platform", searchPlatform.rawValue,
            "--limit", "\(searchLimit)",
            "--format", "json",
            "--non-interactive"
        ]
        log(.command, "ipatool \(args.joined(separator: " "))")

        do {
            let res = try await runner.run(executable: ipatoolPath, arguments: args)
            if res.exitCode == 0 {
                if let data = res.stdout.data(using: .utf8),
                   let decoded = try? JSONDecoder().decode(IPAToolSearchResponse.self, from: data),
                   let apps = decoded.apps {
                    searchResults = apps
                    log(.success, "找到 \(apps.count) 个结果")
                } else {
                    searchResults = []
                    log(.warning, "搜索完成但未能解析 JSON 结果：\(res.stdout)")
                }
            } else {
                let err = (res.stderr.isEmpty ? res.stdout : res.stderr).trimmingCharacters(in: .whitespacesAndNewlines)
                log(.error, "搜索失败：\(err)")
            }
        } catch {
            log(.error, "搜索执行异常：\(error.localizedDescription)")
        }
    }

    // MARK: - Store Download & Full Pipeline
    func downloadApp(_ app: AppSearchResult, runFullPipeline: Bool) async {
        guard FileManager.default.isExecutableFile(atPath: ipatoolPath) else {
            log(.error, "未找到 ipatool")
            return
        }
        if runFullPipeline {
            guard FileManager.default.isExecutableFile(atPath: unfairplayPath) else {
                log(.error, "未找到 unfairplay，请先在「模型与环境配置」中配置路径")
                selectedTab = .modelSetup
                return
            }
            checkModelDirectory()
            if !modelPermissionsOK {
                if modelCount > 0 {
                    fixModelPermissions()
                } else {
                    log(.error, "未检测到可用 FairPlay 模型，请先在「模型与环境配置」中提取或导入模型")
                    selectedTab = .modelSetup
                    return
                }
            }
        }

        isBusy = true
        defer {
            isBusy = false
            statusText = "就绪"
            currentStepLabel = ""
            refreshOutputs()
        }

        try? FileManager.default.createDirectory(atPath: workDirPath, withIntermediateDirectories: true)
        let safeName = sanitizeFilename("\(app.name)_\(app.version)")
        let ipaOutput = (workDirPath as NSString).appendingPathComponent("\(safeName).ipa")

        if FileManager.default.fileExists(atPath: ipaOutput) {
            try? FileManager.default.removeItem(atPath: ipaOutput)
        }

        statusText = "正在下载 \(app.name)..."
        currentStepLabel = "步骤 1/\(runFullPipeline ? 3 : 1)：下载加密 IPA"
        let dlArgs = [
            "download",
            "-b", app.bundleID,
            "--platform", searchPlatform.rawValue,
            "--purchase",
            "-o", ipaOutput,
            "--non-interactive"
        ]
        log(.command, "ipatool \(dlArgs.joined(separator: " "))")

        do {
            let res = try await runner.run(executable: ipatoolPath, arguments: dlArgs) { chunk in
                Task { @MainActor in
                    self.log(.output, chunk)
                }
            }
            guard res.exitCode == 0 else {
                log(.error, "下载失败（退出码 \(res.exitCode)）")
                return
            }
            log(.success, "IPA 下载完成：\(ipaOutput)")
            selectedIPAPath = ipaOutput

            if runFullPipeline {
                await performDecryptAndConvert(
                    ipaPath: ipaOutput,
                    preferredAppName: sanitizeFilename(app.name),
                    convertToApp: true
                )
            }
        } catch {
            log(.error, "下载异常：\(error.localizedDescription)")
        }
    }

    // MARK: - Local IPA Decrypt / Verify / Convert
    func decryptSelectedIPA(convertToApp: Bool) async {
        guard !selectedIPAPath.isEmpty, FileManager.default.fileExists(atPath: selectedIPAPath) else {
            log(.error, "请先选择或拖入一个 .ipa 文件")
            return
        }
        guard FileManager.default.isExecutableFile(atPath: unfairplayPath) else {
            log(.error, "未找到 unfairplay，请先在「模型与环境配置」中设置路径")
            selectedTab = .modelSetup
            return
        }

        checkModelDirectory()
        if !modelPermissionsOK {
            if modelCount > 0 {
                fixModelPermissions()
            } else {
                log(.error, "未检测到可用 FairPlay 模型，请先在「模型与环境配置」中提取或导入")
                selectedTab = .modelSetup
                return
            }
        }

        isBusy = true
        defer {
            isBusy = false
            statusText = "就绪"
            currentStepLabel = ""
            refreshOutputs()
        }

        let stem = ((selectedIPAPath as NSString).lastPathComponent as NSString).deletingPathExtension
        await performDecryptAndConvert(
            ipaPath: selectedIPAPath,
            preferredAppName: sanitizeFilename(stem),
            convertToApp: convertToApp
        )
    }

    private func performDecryptAndConvert(ipaPath: String, preferredAppName: String, convertToApp: Bool) async {
        try? FileManager.default.createDirectory(atPath: workDirPath, withIntermediateDirectories: true)
        let decryptedPath = (workDirPath as NSString).appendingPathComponent("\(preferredAppName).decrypted.ipa")

        statusText = "正在本机离线脱壳..."
        currentStepLabel = convertToApp ? "步骤 2/3：FairPlay 脱壳" : "FairPlay 脱壳"

        var args = [
            "decrypt",
            "--model", modelDirPath,
            "--input", ipaPath,
            "--output", decryptedPath
        ]
        if overwriteExisting { args.append("--force") }
        if stripAccountData { args.append("--strip-account-data") }

        log(.command, "unfairplay \(args.joined(separator: " "))")

        do {
            let res = try await runner.run(executable: unfairplayPath, arguments: args) { chunk in
                Task { @MainActor in
                    self.log(.output, chunk)
                }
            }
            guard res.exitCode == 0 else {
                log(.error, "脱壳失败（退出码 \(res.exitCode)）")
                return
            }
            log(.success, "脱壳成功：\(decryptedPath)")

            if convertToApp {
                await performConvertToMacApp(decryptedIPAPath: decryptedPath, preferredAppName: preferredAppName)
            }
        } catch {
            log(.error, "脱壳异常：\(error.localizedDescription)")
        }
    }

    func convertOnlySelectedIPA() async {
        guard !selectedIPAPath.isEmpty, FileManager.default.fileExists(atPath: selectedIPAPath) else {
            log(.error, "请先选择已脱壳的 .ipa 文件")
            return
        }
        guard FileManager.default.isExecutableFile(atPath: unfairplayPath) else {
            log(.error, "未找到 unfairplay")
            return
        }
        isBusy = true
        defer {
            isBusy = false
            statusText = "就绪"
            currentStepLabel = ""
            refreshOutputs()
        }
        var stem = ((selectedIPAPath as NSString).lastPathComponent as NSString).deletingPathExtension
        if stem.hasSuffix(".decrypted") {
            stem = String(stem.dropLast(".decrypted".count))
        }
        await performConvertToMacApp(decryptedIPAPath: selectedIPAPath, preferredAppName: sanitizeFilename(stem))
    }

    private func performConvertToMacApp(decryptedIPAPath: String, preferredAppName: String) async {
        let targetDir = installToApplications ? "/Applications" : workDirPath
        let appOutputPath = (targetDir as NSString).appendingPathComponent("\(preferredAppName).app")

        if FileManager.default.fileExists(atPath: appOutputPath) {
            if overwriteExisting {
                let confirmed = confirmOverwriteExistingApp(at: appOutputPath, appName: preferredAppName)
                guard confirmed else {
                    log(.warning, "已取消覆盖已有应用：\(appOutputPath)")
                    return
                }
                do {
                    try FileManager.default.trashItem(at: URL(fileURLWithPath: appOutputPath), resultingItemURL: nil)
                    log(.info, "已将原有应用移入废纸篓：\(appOutputPath)")
                } catch {
                    log(.error, "无法移除已有应用 \(appOutputPath)：\(error.localizedDescription)")
                    return
                }
            } else {
                log(.error, "目标应用已存在且未勾选覆盖：\(appOutputPath)")
                return
            }
        }

        statusText = "正在转换为 macOS 应用并签名..."
        currentStepLabel = "步骤 3/3：转换为 macOS .app"

        let args = [
            "convert-decrypted-ipa-macos",
            "--input", decryptedIPAPath,
            "--output", appOutputPath
        ]
        log(.command, "unfairplay \(args.joined(separator: " "))")

        do {
            let res = try await runner.run(executable: unfairplayPath, arguments: args) { chunk in
                Task { @MainActor in
                    self.log(.output, chunk)
                }
            }
            guard res.exitCode == 0 else {
                log(.error, "转换失败（退出码 \(res.exitCode)）")
                return
            }

            // Normalize .app bundle permissions from 0700 to standard 0755 (go+rX)
            let chmodRes = try? await runner.run(executable: "/bin/chmod", arguments: ["-R", "go+rX", appOutputPath])
            if chmodRes?.exitCode == 0 {
                log(.info, "已调整应用包目录权限（go+rX / 0755）")
            }

            log(.success, "macOS 应用已生成：\(appOutputPath)")

            if autoOpenAfterInstall {
                NSWorkspace.shared.open(URL(fileURLWithPath: appOutputPath))
                log(.info, "正在启动 \(preferredAppName).app ...")
            }
        } catch {
            log(.error, "转换异常：\(error.localizedDescription)")
        }
    }

    private func confirmOverwriteExistingApp(at path: String, appName: String) -> Bool {
        let alert = NSAlert()
        alert.alertStyle = .warning
        alert.messageText = "目标位置已存在「\(appName).app」"
        let isInApps = path.hasPrefix("/Applications/")
        let extraHint = isInApps
            ? "\n\n注意：该路径位于 /Applications，如果原有应用是 Mac App Store 安装的原版应用，继续操作会将其移入废纸篓并替换为当前转换版本。"
            : "\n\n继续操作会将原有应用移入废纸篓并替换为新版本。"
        alert.informativeText = "路径：\(path)\(extraHint)"
        alert.addButton(withTitle: "移入废纸篓并覆盖")
        alert.addButton(withTitle: "取消")
        return alert.runModal() == .alertFirstButtonReturn
    }

    func verifySelectedIPA() async {
        guard !selectedIPAPath.isEmpty, FileManager.default.fileExists(atPath: selectedIPAPath) else {
            log(.error, "请先选择 .ipa 文件")
            return
        }
        guard FileManager.default.isExecutableFile(atPath: unfairplayPath) else {
            log(.error, "未找到 unfairplay")
            return
        }
        isBusy = true
        statusText = "正在校验 IPA..."
        defer {
            isBusy = false
            statusText = "就绪"
        }

        let args = ["verify", "--model", modelDirPath, "--input", selectedIPAPath]
        log(.command, "unfairplay \(args.joined(separator: " "))")
        do {
            let res = try await runner.run(executable: unfairplayPath, arguments: args) { chunk in
                Task { @MainActor in
                    self.log(.output, chunk)
                }
            }
            if res.exitCode == 0 {
                log(.success, "校验通过：当前模型可完整解密此 IPA")
            } else {
                log(.error, "校验未通过（退出码 \(res.exitCode)）")
            }
        } catch {
            log(.error, "校验异常：\(error.localizedDescription)")
        }
    }

    func openInPlayCover(ipaPath: String) {
        guard playCoverInstalled else {
            log(.warning, "未在 /Applications 中检测到 PlayCover.app")
            return
        }
        let appURL = URL(fileURLWithPath: "/Applications/PlayCover.app")
        let fileURL = URL(fileURLWithPath: ipaPath)
        NSWorkspace.shared.open([fileURL], withApplicationAt: appURL, configuration: NSWorkspace.OpenConfiguration()) { _, error in
            Task { @MainActor in
                if let error = error {
                    self.log(.error, "使用 PlayCover 打开失败：\(error.localizedDescription)")
                } else {
                    self.log(.success, "已发送到 PlayCover 打开：\(fileURL.lastPathComponent)")
                }
            }
        }
    }

    // MARK: - Model Setup / Export / Import (Mac B <-> Mac A)
    func setupModelFromInstalledApp(appPath: String) async {
        guard FileManager.default.isExecutableFile(atPath: unfairplayPath) else {
            log(.error, "请先配置 unfairplay 可执行文件路径")
            return
        }
        isBusy = true
        statusText = "正在请求管理员权限并提取模型..."
        currentStepLabel = "提取 FairPlay 模型"
        defer {
            isBusy = false
            statusText = "就绪"
            currentStepLabel = ""
            checkModelDirectory()
        }

        try? FileManager.default.createDirectory(atPath: modelDirPath, withIntermediateDirectories: true)
        let cmd = "\(shellQuote(unfairplayPath)) setup --app \(shellQuote(appPath)) --model-dir \(shellQuote(modelDirPath))"
        log(.command, "sudo \(cmd)")

        do {
            let res = try await runner.runWithAdminPrivileges(shellCommand: cmd)
            if !res.stdout.isEmpty { log(.output, res.stdout) }
            if !res.stderr.isEmpty { log(.output, res.stderr) }
            if res.exitCode == 0 {
                fixModelPermissions()
                log(.success, "本机 FairPlay 模型提取完成！")
            } else {
                log(.error, "模型提取失败（退出码 \(res.exitCode)）。请确认该应用已从 Mac App Store 安装并至少打开运行过一次。")
            }
        } catch {
            log(.error, "管理员授权执行失败：\(error.localizedDescription)")
        }
    }

    func exportEnrollmentSnapshot(to outputFile: String) async {
        guard FileManager.default.isExecutableFile(atPath: unfairplayPath) else {
            log(.error, "请先配置 unfairplay 路径")
            return
        }
        isBusy = true
        statusText = "正在导出本机注册快照..."
        defer {
            isBusy = false
            statusText = "就绪"
        }
        let cmd = "\(shellQuote(unfairplayPath)) export-enrollment --output \(shellQuote(outputFile))"
        log(.command, "sudo \(cmd)")
        do {
            let res = try await runner.runWithAdminPrivileges(shellCommand: cmd)
            if !res.stdout.isEmpty { log(.output, res.stdout) }
            if !res.stderr.isEmpty { log(.output, res.stderr) }
            if res.exitCode == 0 {
                log(.success, "注册快照已导出到：\(outputFile)")
            } else {
                log(.error, "导出失败（退出码 \(res.exitCode)）")
            }
        } catch {
            log(.error, "导出异常：\(error.localizedDescription)")
        }
    }

    func importModelFolder(from sourceFolder: URL) {
        let fm = FileManager.default
        do {
            try fm.createDirectory(atPath: modelDirPath, withIntermediateDirectories: true)
            let items = try fm.contentsOfDirectory(at: sourceFolder, includingPropertiesForKeys: nil)
                .filter { !$0.lastPathComponent.hasPrefix(".") }
            guard !items.isEmpty else {
                log(.warning, "所选文件夹为空")
                return
            }
            var copied = 0
            for item in items {
                let dest = URL(fileURLWithPath: modelDirPath).appendingPathComponent(item.lastPathComponent)
                if fm.fileExists(atPath: dest.path) {
                    try fm.removeItem(at: dest)
                }
                try fm.copyItem(at: item, to: dest)
                copied += 1
            }
            fixModelPermissions()
            log(.success, "已导入 \(copied) 个模型文件，并自动设置安全权限（700 / 600）")
        } catch {
            log(.error, "导入模型失败：\(error.localizedDescription)")
        }
    }

    func exportModelFolder(to destFolder: URL) {
        let fm = FileManager.default
        let exportDir = destFolder.appendingPathComponent("unfairplay-models")
        do {
            if fm.fileExists(atPath: exportDir.path) {
                try fm.removeItem(at: exportDir)
            }
            try fm.copyItem(at: URL(fileURLWithPath: modelDirPath), to: exportDir)
            log(.success, "模型文件夹已导出到：\(exportDir.path)（可安全拷贝至其他 Mac）")
            NSWorkspace.shared.activateFileViewerSelecting([exportDir])
        } catch {
            log(.error, "导出模型失败：\(error.localizedDescription)")
        }
    }

    // MARK: - Outputs Management
    func refreshOutputs() {
        let fm = FileManager.default
        guard let urls = try? fm.contentsOfDirectory(
            at: URL(fileURLWithPath: workDirPath),
            includingPropertiesForKeys: [.fileSizeKey, .contentModificationDateKey, .isDirectoryKey],
            options: [.skipsHiddenFiles]
        ) else {
            outputItems = []
            return
        }

        let items: [OutputItem] = urls.compactMap { url in
            let ext = url.pathExtension.lowercased()
            guard ext == "ipa" || ext == "app" else { return nil }
            let values = try? url.resourceValues(forKeys: [.fileSizeKey, .contentModificationDateKey])
            let size = Int64(values?.fileSize ?? 0)
            let date = values?.contentModificationDate ?? Date.distantPast
            return OutputItem(
                url: url,
                name: url.lastPathComponent,
                isAppBundle: ext == "app",
                sizeBytes: size,
                modifiedDate: date
            )
        }.sorted { $0.modifiedDate > $1.modifiedDate }

        outputItems = items
    }

    func deleteOutputItem(_ item: OutputItem) {
        do {
            try FileManager.default.trashItem(at: item.url, resultingItemURL: nil)
            log(.info, "已移到废纸篓：\(item.name)")
            refreshOutputs()
        } catch {
            log(.error, "删除失败：\(error.localizedDescription)")
        }
    }

    private func sanitizeFilename(_ name: String) -> String {
        let invalid = CharacterSet(charactersIn: "/:\\?%*|\"<>")
        let cleaned = name.components(separatedBy: invalid).joined(separator: "_")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        return cleaned.isEmpty ? "App" : cleaned
    }
}
