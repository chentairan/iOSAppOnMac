import AppKit
import SwiftUI
import UniformTypeIdentifiers

struct ModelSetupView: View {
    @EnvironmentObject var vm: AppViewModel

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("模型与环境配置")
                            .font(.title2.bold())
                        Text("配置工具路径、提取本机 FairPlay 模型，或在 Mac B 与 Mac A 之间迁移模型")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                    Button {
                        Task { await vm.refreshEnvironment() }
                    } label: {
                        Label("刷新检测", systemImage: "arrow.clockwise")
                    }
                    .disabled(vm.isBusy)
                }

                // Tool Paths
                GroupBox("命令行工具路径") {
                    VStack(spacing: 10) {
                        pathRow(
                            title: "ipatool",
                            path: $vm.ipatoolPath,
                            statusOK: vm.ipatoolVersion != nil,
                            subtitle: vm.ipatoolVersion ?? "未检测到可执行文件",
                            isDirectory: false
                        )
                        Divider()
                        pathRow(
                            title: "unfairplay",
                            path: $vm.unfairplayPath,
                            statusOK: vm.unfairplayVersion != nil,
                            subtitle: vm.unfairplayVersion ?? "未检测到可执行文件（请点击浏览选择编译/下载好的 unfairplay）",
                            isDirectory: false
                        )
                        Divider()
                        pathRow(
                            title: "工作输出目录",
                            path: $vm.workDirPath,
                            statusOK: true,
                            subtitle: "用于存放下载的 IPA 和脱壳产物",
                            isDirectory: true
                        )
                    }
                    .padding(6)
                }

                // Model Health & Permissions
                GroupBox("FairPlay 模型状态与权限") {
                    VStack(alignment: .leading, spacing: 10) {
                        pathRow(
                            title: "模型目录",
                            path: $vm.modelDirPath,
                            statusOK: vm.modelPermissionsOK,
                            subtitle: vm.modelPermissionMessage,
                            isDirectory: true
                        )

                        HStack(spacing: 10) {
                            Button {
                                vm.fixModelPermissions()
                            } label: {
                                Label("一键修复安全权限 (700/600)", systemImage: "lock.shield.fill")
                            }
                            .buttonStyle(.borderedProminent)
                            .tint(vm.modelPermissionsOK ? .secondary : .orange)

                            Button {
                                NSWorkspace.shared.activateFileViewerSelecting([URL(fileURLWithPath: vm.modelDirPath)])
                            } label: {
                                Label("在 Finder 中打开", systemImage: "folder")
                            }
                        }
                    }
                    .padding(6)
                }

                // Single-Mac / Mac B Extraction & Migration
                GroupBox("模型提取与跨 Mac 迁移（支持 Mac B → Mac A）") {
                    VStack(alignment: .leading, spacing: 12) {
                        Text("步骤提示：先在本机（或 Mac B）登录 Mac App Store，下载任意一个支持 Mac 的免费 iOS/iPadOS 应用并【打开运行一次】，然后点击下方按钮提取模型。")
                            .font(.caption)
                            .foregroundStyle(.secondary)

                        HStack(spacing: 10) {
                            Button {
                                pickAppForSetup()
                            } label: {
                                Label("选择商店 App 提取模型 (需管理员密码)", systemImage: "key.viewfinder")
                            }
                            .buttonStyle(.borderedProminent)
                            .disabled(vm.isBusy || vm.unfairplayVersion == nil)

                            Button {
                                pickSnapshotExportDestination()
                            } label: {
                                Label("导出注册快照 (.snapshot)", systemImage: "doc.badge.arrow.up")
                            }
                            .disabled(vm.isBusy || vm.unfairplayVersion == nil)
                        }

                        Divider()

                        HStack(spacing: 10) {
                            Button {
                                pickImportModelFolder()
                            } label: {
                                Label("导入模型文件夹（来自 Mac B）", systemImage: "square.and.arrow.down")
                            }
                            .disabled(vm.isBusy)

                            Button {
                                pickExportModelDestination()
                            } label: {
                                Label("导出模型文件夹（迁移到其他 Mac）", systemImage: "square.and.arrow.up")
                            }
                            .disabled(vm.isBusy || vm.modelCount == 0)
                        }
                    }
                    .padding(6)
                }
            }
            .padding(18)
        }
    }

    private func pathRow(title: String, path: Binding<String>, statusOK: Bool, subtitle: String, isDirectory: Bool) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 8) {
                Image(systemName: statusOK ? "checkmark.circle.fill" : "exclamationmark.triangle.fill")
                    .foregroundStyle(statusOK ? .green : .orange)
                Text(title)
                    .font(.subheadline.weight(.medium))
                    .frame(width: 90, alignment: .leading)
                TextField("未设置路径", text: path)
                    .textFieldStyle(.roundedBorder)
                    .onSubmit {
                        Task { await vm.refreshEnvironment() }
                    }
                Button("浏览…") {
                    let panel = NSOpenPanel()
                    panel.canChooseFiles = !isDirectory
                    panel.canChooseDirectories = isDirectory
                    panel.allowsMultipleSelection = false
                    if panel.runModal() == .OK, let url = panel.url {
                        path.wrappedValue = url.path
                        Task { await vm.refreshEnvironment() }
                    }
                }
            }
            Text(subtitle)
                .font(.caption2)
                .foregroundStyle(statusOK ? Color.secondary : Color.orange)
                .padding(.leading, 122)
        }
    }

    private func pickAppForSetup() {
        let panel = NSOpenPanel()
        panel.directoryURL = URL(fileURLWithPath: "/Applications")
        panel.allowedContentTypes = [.applicationBundle]
        panel.canChooseFiles = true
        panel.canChooseDirectories = false
        panel.message = "请选择一个从 Mac App Store 安装且已打开运行过一次的 iPhone/iPad 应用"
        if panel.runModal() == .OK, let url = panel.url {
            Task { await vm.setupModelFromInstalledApp(appPath: url.path) }
        }
    }

    private func pickImportModelFolder() {
        let panel = NSOpenPanel()
        panel.canChooseFiles = false
        panel.canChooseDirectories = true
        panel.message = "请选择从 Mac B 拷贝过来的 unfairplay-models 文件夹"
        if panel.runModal() == .OK, let url = panel.url {
            vm.importModelFolder(from: url)
        }
    }

    private func pickExportModelDestination() {
        let panel = NSOpenPanel()
        panel.canChooseFiles = false
        panel.canChooseDirectories = true
        panel.message = "选择导出模型文件夹的目标目录"
        if panel.runModal() == .OK, let url = panel.url {
            vm.exportModelFolder(to: url)
        }
    }

    private func pickSnapshotExportDestination() {
        let panel = NSSavePanel()
        panel.nameFieldStringValue = "enrollment.snapshot"
        panel.message = "选择注册快照的保存位置"
        if panel.runModal() == .OK, let url = panel.url {
            Task { await vm.exportEnrollmentSnapshot(to: url.path) }
        }
    }
}
