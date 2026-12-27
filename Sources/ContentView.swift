import AppKit
import SwiftUI

struct ContentView: View {
    @EnvironmentObject var vm: AppViewModel

    var body: some View {
        NavigationSplitView {
            List(SidebarTab.allCases, selection: $vm.selectedTab) { tab in
                Label(tab.rawValue, systemImage: tab.icon)
                    .tag(tab)
            }
            .listStyle(.sidebar)
            .navigationSplitViewColumnWidth(min: 190, ideal: 210, max: 240)
            .safeAreaInset(edge: .bottom) {
                sidebarFooter
            }
        } detail: {
            VStack(spacing: 0) {
                Group {
                    switch vm.selectedTab {
                    case .guide:
                        GuideView()
                    case .store:
                        StoreView()
                    case .localIPA:
                        LocalIPAView()
                    case .modelSetup:
                        ModelSetupView()
                    case .outputs:
                        OutputsView()
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)

                if vm.showConsole {
                    Divider()
                    ConsolePanel()
                        .frame(height: 190)
                }

                Divider()
                statusBar
            }
        }
        .sheet(isPresented: $vm.showLoginSheet) {
            LoginSheet()
                .environmentObject(vm)
        }
    }

    private var sidebarFooter: some View {
        VStack(alignment: .leading, spacing: 6) {
            Divider()
            HStack(spacing: 6) {
                Circle()
                    .fill(vm.ipatoolVersion != nil ? Color.green : Color.orange)
                    .frame(width: 7, height: 7)
                Text("ipatool")
                    .font(.caption)
                Spacer()
                Text(vm.ipatoolVersion != nil ? "就绪" : "未配置")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }
            HStack(spacing: 6) {
                Circle()
                    .fill(vm.unfairplayVersion != nil ? Color.green : Color.orange)
                    .frame(width: 7, height: 7)
                Text("unfairplay")
                    .font(.caption)
                Spacer()
                Text(vm.unfairplayVersion != nil ? "就绪" : "未配置")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }
            HStack(spacing: 6) {
                Circle()
                    .fill(vm.modelPermissionsOK ? Color.green : Color.orange)
                    .frame(width: 7, height: 7)
                Text("FairPlay 模型")
                    .font(.caption)
                Spacer()
                Text(vm.modelPermissionsOK ? "\(vm.modelCount) 个" : "待配置")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
    }

    private var statusBar: some View {
        HStack(spacing: 10) {
            if vm.isBusy {
                ProgressView()
                    .controlSize(.small)
                Text(vm.currentStepLabel.isEmpty ? vm.statusText : vm.currentStepLabel)
                    .font(.caption)
                    .foregroundStyle(.primary)
                Button("中止") {
                    vm.cancelCurrentTask()
                }
                .controlSize(.small)
                .buttonStyle(.bordered)
            } else {
                Image(systemName: "checkmark.circle.fill")
                    .foregroundStyle(.green)
                    .font(.caption)
                Text(vm.statusText)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Spacer()

            Button {
                withAnimation(.easeInOut(duration: 0.15)) {
                    vm.showConsole.toggle()
                }
            } label: {
                Label(vm.showConsole ? "隐藏日志" : "显示日志", systemImage: "terminal")
                    .font(.caption)
            }
            .buttonStyle(.borderless)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 6)
        .background(.bar)
    }
}

struct ConsolePanel: View {
    @EnvironmentObject var vm: AppViewModel

    private static let timeFormatter: DateFormatter = {
        let f = DateFormatter()
        f.dateFormat = "HH:mm:ss"
        return f
    }()

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Label("运行日志", systemImage: "terminal.fill")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
                Spacer()
                Button("复制") {
                    let all = vm.logs.map { "\(Self.timeFormatter.string(from: $0.timestamp)) \($0.level.prefix) \($0.message)" }.joined(separator: "\n")
                    NSPasteboard.general.clearContents()
                    NSPasteboard.general.setString(all, forType: .string)
                }
                .controlSize(.mini)
                .buttonStyle(.borderless)

                Button("清空") {
                    vm.clearLogs()
                }
                .controlSize(.mini)
                .buttonStyle(.borderless)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 5)
            .background(Color(nsColor: .controlBackgroundColor))

            Divider()

            ScrollViewReader { proxy in
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 2) {
                        if vm.logs.isEmpty {
                            Text("暂无日志输出…")
                                .font(.system(.caption, design: .monospaced))
                                .foregroundStyle(.tertiary)
                                .padding(8)
                        } else {
                            ForEach(vm.logs) { entry in
                                HStack(alignment: .top, spacing: 6) {
                                    Text(Self.timeFormatter.string(from: entry.timestamp))
                                        .foregroundStyle(.tertiary)
                                    Text(entry.level.prefix)
                                        .foregroundStyle(entry.level.color)
                                    Text(entry.message)
                                        .foregroundStyle(entry.level == .output ? .primary : entry.level.color)
                                        .textSelection(.enabled)
                                }
                                .font(.system(size: 11, design: .monospaced))
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .id(entry.id)
                            }
                        }
                    }
                    .padding(8)
                }
                .background(Color(nsColor: .textBackgroundColor))
                .onChange(of: vm.logs.count) { _ in
                    if let last = vm.logs.last {
                        proxy.scrollTo(last.id, anchor: .bottom)
                    }
                }
            }
        }
    }
}
