import AppKit
import SwiftUI

struct OutputsView: View {
    @EnvironmentObject var vm: AppViewModel

    private static let dateFormatter: DateFormatter = {
        let f = DateFormatter()
        f.dateFormat = "yyyy-MM-dd HH:mm"
        return f
    }()

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text("产物与文件管理")
                        .font(.title2.bold())
                    Text("工作目录：\(vm.workDirPath)")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Spacer()
                Button {
                    NSWorkspace.shared.open(URL(fileURLWithPath: vm.workDirPath))
                } label: {
                    Label("打开工作目录", systemImage: "folder")
                }
                Button {
                    vm.refreshOutputs()
                } label: {
                    Label("刷新", systemImage: "arrow.clockwise")
                }
            }

            Divider()

            if vm.outputItems.isEmpty {
                VStack(spacing: 10) {
                    Image(systemName: "tray")
                        .font(.system(size: 38))
                        .foregroundStyle(.tertiary)
                    Text("工作目录暂无 IPA 或 App 产物")
                        .font(.headline)
                        .foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ScrollView {
                    LazyVStack(spacing: 8) {
                        ForEach(vm.outputItems) { item in
                            HStack(spacing: 12) {
                                Image(systemName: item.isAppBundle ? "app.fill" : "doc.zipper")
                                    .font(.title2)
                                    .foregroundStyle(item.isAppBundle ? Color.green : Color.accentColor)
                                    .frame(width: 32)

                                VStack(alignment: .leading, spacing: 2) {
                                    Text(item.name)
                                        .font(.headline)
                                        .lineLimit(1)
                                    Text("\(item.formattedSize)  ·  \(Self.dateFormatter.string(from: item.modifiedDate))")
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                }

                                Spacer()

                                if item.isAppBundle {
                                    Button("启动应用") {
                                        NSWorkspace.shared.open(item.url)
                                    }
                                    .buttonStyle(.borderedProminent)
                                    .controlSize(.small)
                                } else {
                                    Button("去处理") {
                                        vm.selectedIPAPath = item.url.path
                                        vm.selectedTab = .localIPA
                                    }
                                    .controlSize(.small)

                                    if vm.playCoverInstalled {
                                        Button("PlayCover") {
                                            vm.openInPlayCover(ipaPath: item.url.path)
                                        }
                                        .controlSize(.small)
                                    }
                                }

                                Button {
                                    NSWorkspace.shared.activateFileViewerSelecting([item.url])
                                } label: {
                                    Image(systemName: "magnifyingglass")
                                }
                                .help("在 Finder 中显示")
                                .controlSize(.small)

                                Button(role: .destructive) {
                                    vm.deleteOutputItem(item)
                                } label: {
                                    Image(systemName: "trash")
                                }
                                .help("移到废纸篓")
                                .controlSize(.small)
                            }
                            .padding(10)
                            .background(Color(nsColor: .controlBackgroundColor), in: RoundedRectangle(cornerRadius: 8))
                        }
                    }
                }
            }
        }
        .padding(18)
        .onAppear {
            vm.refreshOutputs()
        }
    }
}
