import AppKit
import SwiftUI
import UniformTypeIdentifiers

struct LocalIPAView: View {
    @EnvironmentObject var vm: AppViewModel
    @State private var isDropTargeted = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("本地 IPA 脱壳与转换")
                        .font(.title2.bold())
                    Text("拖入或选择加密/已脱壳的 .ipa 文件，一键完成本机 FairPlay 脱壳与 macOS .app 转换")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }

                // Dropzone
                ZStack {
                    RoundedRectangle(cornerRadius: 12)
                        .strokeBorder(
                            isDropTargeted ? Color.accentColor : Color.secondary.opacity(0.35),
                            style: StrokeStyle(lineWidth: 2, dash: [6])
                        )
                        .background(
                            RoundedRectangle(cornerRadius: 12)
                                .fill(isDropTargeted ? Color.accentColor.opacity(0.08) : Color(nsColor: .controlBackgroundColor))
                        )

                    VStack(spacing: 10) {
                        Image(systemName: vm.selectedIPAPath.isEmpty ? "arrow.down.doc.fill" : "doc.zipper")
                            .font(.system(size: 36))
                            .foregroundStyle(vm.selectedIPAPath.isEmpty ? Color.secondary : Color.accentColor)

                        if vm.selectedIPAPath.isEmpty {
                            Text("将 .ipa 文件拖放到此处，或点击下方按钮选择")
                                .font(.headline)
                        } else {
                            Text((vm.selectedIPAPath as NSString).lastPathComponent)
                                .font(.headline)
                            Text(vm.selectedIPAPath)
                                .font(.caption)
                                .foregroundStyle(.secondary)
                                .lineLimit(2)
                                .multilineTextAlignment(.center)
                        }

                        HStack(spacing: 10) {
                            Button("选择 IPA 文件…") {
                                pickIPAFile()
                            }
                            if !vm.selectedIPAPath.isEmpty {
                                Button("清除") {
                                    vm.selectedIPAPath = ""
                                }
                            }
                        }
                    }
                    .padding(24)
                }
                .frame(minHeight: 165)
                .onDrop(of: [.fileURL], isTargeted: $isDropTargeted) { providers in
                    handleDrop(providers: providers)
                }

                // Options
                GroupBox("处理选项") {
                    VStack(alignment: .leading, spacing: 8) {
                        Toggle("安装生成的 .app 到 /Applications（否则保存到工作目录）", isOn: $vm.installToApplications)
                        Toggle("转换完成后自动打开应用", isOn: $vm.autoOpenAfterInstall)
                        Toggle("覆盖已存在的同名输出文件（--force）", isOn: $vm.overwriteExisting)
                        Toggle("脱壳时移除 Apple ID 账号隐私信息（--strip-account-data）", isOn: $vm.stripAccountData)
                    }
                    .toggleStyle(.checkbox)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(6)
                }

                // Actions
                GroupBox("执行操作") {
                    VStack(alignment: .leading, spacing: 10) {
                        HStack(spacing: 10) {
                            Button {
                                Task { await vm.decryptSelectedIPA(convertToApp: true) }
                            } label: {
                                Label("一键脱壳并安装到 Mac", systemImage: "wand.and.stars")
                                    .frame(maxWidth: .infinity)
                            }
                            .buttonStyle(.borderedProminent)
                            .controlSize(.large)
                            .disabled(vm.isBusy || vm.selectedIPAPath.isEmpty)

                            Button {
                                Task { await vm.decryptSelectedIPA(convertToApp: false) }
                            } label: {
                                Label("仅脱壳生成 IPA", systemImage: "lock.open.fill")
                            }
                            .controlSize(.large)
                            .disabled(vm.isBusy || vm.selectedIPAPath.isEmpty)
                        }

                        HStack(spacing: 10) {
                            Button {
                                Task { await vm.convertOnlySelectedIPA() }
                            } label: {
                                Label("将已脱壳 IPA 转为 .app", systemImage: "macwindow.badge.plus")
                            }
                            .disabled(vm.isBusy || vm.selectedIPAPath.isEmpty)

                            Button {
                                Task { await vm.verifySelectedIPA() }
                            } label: {
                                Label("校验可解密性 (verify)", systemImage: "checkmark.shield")
                            }
                            .disabled(vm.isBusy || vm.selectedIPAPath.isEmpty)

                            if vm.playCoverInstalled {
                                Button {
                                    vm.openInPlayCover(ipaPath: vm.selectedIPAPath)
                                } label: {
                                    Label("用 PlayCover 打开", systemImage: "gamecontroller.fill")
                                }
                                .disabled(vm.selectedIPAPath.isEmpty)
                            }
                        }
                    }
                    .padding(6)
                }
            }
            .padding(18)
        }
    }

    private func pickIPAFile() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [UTType(filenameExtension: "ipa") ?? .data]
        panel.allowsMultipleSelection = false
        panel.canChooseDirectories = false
        if panel.runModal() == .OK, let url = panel.url {
            vm.selectedIPAPath = url.path
        }
    }

    private func handleDrop(providers: [NSItemProvider]) -> Bool {
        guard let provider = providers.first else { return false }
        provider.loadItem(forTypeIdentifier: UTType.fileURL.identifier, options: nil) { item, _ in
            guard let data = item as? Data,
                  let url = URL(dataRepresentation: data, relativeTo: nil),
                  url.pathExtension.lowercased() == "ipa" else { return }
            Task { @MainActor in
                vm.selectedIPAPath = url.path
            }
        }
        return true
    }
}
