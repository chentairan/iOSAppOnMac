import Foundation
import SwiftUI

struct AppSearchResult: Identifiable, Codable, Hashable {
    let id: Int
    let bundleID: String
    let name: String
    let version: String
    let price: Double?

    var formattedPrice: String {
        guard let price = price, price > 0 else { return "免费" }
        return String(format: "%.2f", price)
    }
}

struct IPAToolSearchResponse: Codable {
    let count: Int?
    let apps: [AppSearchResult]?
}

struct IPAToolAccountInfo: Codable {
    let name: String?
    let email: String?
}

struct LogEntry: Identifiable {
    let id = UUID()
    let timestamp: Date
    let level: Level
    let message: String

    enum Level {
        case info, command, output, success, warning, error

        var color: Color {
            switch self {
            case .info: return .secondary
            case .command: return .cyan
            case .output: return .primary
            case .success: return .green
            case .warning: return .orange
            case .error: return .red
            }
        }

        var prefix: String {
            switch self {
            case .info: return "[信息]"
            case .command: return "[$]"
            case .output: return "   "
            case .success: return "[成功]"
            case .warning: return "[警告]"
            case .error: return "[错误]"
            }
        }
    }
}

enum SidebarTab: String, CaseIterable, Identifiable {
    case guide = "使用指引"
    case store = "商店搜索与安装"
    case localIPA = "本地 IPA 处理"
    case modelSetup = "模型与环境配置"
    case outputs = "产物与管理"

    var id: String { rawValue }

    var icon: String {
        switch self {
        case .guide: return "book.closed.fill"
        case .store: return "magnifyingglass.circle.fill"
        case .localIPA: return "shippingbox.fill"
        case .modelSetup: return "key.fill"
        case .outputs: return "folder.fill"
        }
    }
}

enum AppPlatform: String, CaseIterable, Identifiable {
    case ipad = "ipad"
    case iphone = "iphone"
    case macos = "macos"

    var id: String { rawValue }

    var label: String {
        switch self {
        case .ipad: return "iPadOS"
        case .iphone: return "iOS"
        case .macos: return "macOS"
        }
    }
}

struct OutputItem: Identifiable, Hashable {
    let id = UUID()
    let url: URL
    let name: String
    let isAppBundle: Bool
    let sizeBytes: Int64
    let modifiedDate: Date

    var formattedSize: String {
        ByteCountFormatter.string(fromByteCount: sizeBytes, countStyle: .file)
    }
}
