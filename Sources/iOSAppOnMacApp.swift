import AppKit
import SwiftUI

@main
struct iOSAppOnMacApp: App {
    @StateObject private var vm = AppViewModel()

    var body: some Scene {
        WindowGroup("iOSAppOnMac") {
            ContentView()
                .environmentObject(vm)
                .frame(minWidth: 920, minHeight: 640)
        }
        .windowStyle(.titleBar)
        .commands {
            CommandGroup(replacing: .newItem) {}
        }
    }
}
