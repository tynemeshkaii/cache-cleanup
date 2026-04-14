import Foundation
import SwiftUI

enum CleanupMode: Sendable {
    case clearDirectoryContents
    case removeItem
}

struct CleanupTarget: Sendable {
    let url: URL
    let mode: CleanupMode
}

enum CleanupOperation: String, Sendable {
    case scan
    case clean
}

enum CleanupIssueKind: String, Sendable {
    case missing
    case inaccessible
    case unsafe
    case cleanupFailed
}

struct CleanupIssue: Sendable, Equatable {
    let kind: CleanupIssueKind
    let operation: CleanupOperation
    let url: URL
    let message: String
}

enum CleanupCategory: String, CaseIterable, Identifiable, Sendable {
    case userCaches
    case containerCaches
    case developerArtifacts
    case browserCaches
    case packageManagerCaches
    case logFiles
    case trash

    var id: String { rawValue }

    var title: String {
        switch self {
        case .userCaches:
            return "Кэш пользователя"
        case .containerCaches:
            return "Кэш контейнеров"
        case .developerArtifacts:
            return "Артефакты разработчика"
        case .browserCaches:
            return "Кэш браузеров"
        case .packageManagerCaches:
            return "Кэш пакетных менеджеров"
        case .logFiles:
            return "Логи системы"
        case .trash:
            return "Корзина"
        }
    }

    var subtitle: String {
        switch self {
        case .userCaches:
            return "~/Library/Caches (прочие приложения)"
        case .containerCaches:
            return "Application Support, Sandboxes"
        case .developerArtifacts:
            return "DerivedData, Node и временные логи"
        case .browserCaches:
            return "Safari, Chrome, Edge, Firefox, Brave caches"
        case .packageManagerCaches:
            return "pip, npm, yarn, Homebrew"
        case .logFiles:
            return "Diagnostic reports и системные события"
        case .trash:
            return "~/.Trash и внешние тома"
        }
    }

    var symbolName: String {
        switch self {
        case .userCaches:       return "folder.fill"
        case .containerCaches:  return "shippingbox.fill"
        case .developerArtifacts: return "terminal.fill"
        case .browserCaches:    return "safari.fill"
        case .packageManagerCaches: return "cube.box.fill"
        case .logFiles:         return "doc.text.fill"
        case .trash:            return "trash.fill"
        }
    }

    var color: Color {
        switch self {
        case .userCaches:       return .orange
        case .containerCaches:  return Color(red: 0.38, green: 0.40, blue: 0.95)  // indigo
        case .developerArtifacts: return .purple
        case .browserCaches:    return .blue
        case .packageManagerCaches: return Color(red: 0.05, green: 0.60, blue: 0.55)  // teal
        case .logFiles:         return Color(red: 0.39, green: 0.45, blue: 0.55)  // slate
        case .trash:            return .red
        }
    }

    var recommendationTitle: String {
        switch self {
        case .userCaches:
            return "Очистить кэш пользователя"
        case .containerCaches:
            return "Очистить кэш контейнеров"
        case .developerArtifacts:
            return "Удалить артефакты разработчика"
        case .browserCaches:
            return "Очистить кэш браузеров"
        case .packageManagerCaches:
            return "Очистить кэш пакетных менеджеров"
        case .logFiles:
            return "Удалить старые логи системы"
        case .trash:
            return "Очистить корзину"
        }
    }
}

struct CategoryState: Identifiable, Sendable {
    let category: CleanupCategory
    var sizeBytes: Int64
    var selected: Bool

    var id: CleanupCategory { category }
}

struct CategoryReport: Sendable {
    let category: CleanupCategory
    let sizeBytes: Int64
    let issues: [CleanupIssue]
}

struct CleanupRunResult: Sendable {
    let freedBytes: Int64
    let issues: [CleanupIssue]
    let operationReportPath: URL?
}

@MainActor
enum ByteFormatter {
    private static let formatter: ByteCountFormatter = {
        let f = ByteCountFormatter()
        f.allowedUnits = [.useGB, .useMB, .useKB, .useBytes]
        f.countStyle = .file
        f.includesUnit = true
        f.isAdaptive = true
        return f
    }()

    static func string(_ bytes: Int64) -> String {
        formatter.string(fromByteCount: max(0, bytes))
    }
}
