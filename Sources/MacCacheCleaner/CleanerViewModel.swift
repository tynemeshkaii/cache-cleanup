import Combine
import Foundation

enum CleanupWarningFormatter {
    static func warnings(
        from issues: [CleanupIssue],
        homeDirectoryURL: URL = FileManager.default.homeDirectoryForCurrentUser
    ) -> [String] {
        var seen = Set<String>()

        return issues.compactMap { issue in
            guard let warning = warning(for: issue, homeDirectoryURL: homeDirectoryURL) else {
                return nil
            }
            return seen.insert(warning).inserted ? warning : nil
        }
    }

    static func warningText(
        kind: CleanupIssueKind,
        path: String,
        message: String,
        homePath: String
    ) -> String? {
        let displayPath = displayPath(path: path, homePath: homePath)

        switch kind {
        case .missing:
            return nil
        case .inaccessible:
            return "Нет доступа к \(displayPath). Проверьте Full Disk Access."
        case .unsafe:
            return "Путь вне разрешённого списка: \(displayPath)"
        case .cleanupFailed:
            return "Не удалось очистить \(displayPath): \(message)"
        }
    }

    static func displayPath(path: String, homePath: String) -> String {
        guard path == homePath || path.hasPrefix(homePath + "/") else {
            return path
        }

        return "~" + path.dropFirst(homePath.count)
    }

    private static func warning(for issue: CleanupIssue, homeDirectoryURL: URL) -> String? {
        warningText(
            kind: issue.kind,
            path: issue.url.standardizedFileURL.path,
            message: issue.message,
            homePath: homeDirectoryURL.standardizedFileURL.path
        )
    }
}

@MainActor
final class CleanerViewModel: ObservableObject {
    @Published var categories: [CategoryState] = CleanupCategory.allCases.map {
        CategoryState(category: $0, sizeBytes: 0, selected: true)
    }

    @Published var isScanning = false
    @Published var isCleaning = false
    @Published var scanProgress: Double = 0
    @Published var statusText = "Нажмите \"Сканировать\", чтобы оценить объем ненужных файлов."
    @Published var warnings: [String] = []
    @Published var lastScanDate: Date?
    @Published var lastFreedBytes: Int64 = 0

    @Published var totalDiskBytes: Int64 = 0
    @Published var freeDiskBytes: Int64 = 0

    private let cleanupEngine = CleanupEngine()

    init() {
        refreshDiskStats()
    }

    var totalBytes: Int64 {
        categories.reduce(0) { sum, entry in
            sum + entry.sizeBytes
        }
    }

    var selectedBytes: Int64 {
        categories
            .filter(\.selected)
            .reduce(0) { sum, entry in
                sum + entry.sizeBytes
            }
    }

    var usedDiskBytes: Int64 {
        max(0, totalDiskBytes - freeDiskBytes)
    }

    var diskUsageRatio: Double {
        guard totalDiskBytes > 0 else {
            return 0
        }
        return min(max(Double(usedDiskBytes) / Double(totalDiskBytes), 0), 1)
    }

    var isAllSelected: Bool {
        categories.allSatisfy(\.selected)
    }

    var topRecommendations: [CategoryState] {
        categories
            .filter { $0.sizeBytes > 0 }
            .sorted { lhs, rhs in
                lhs.sizeBytes > rhs.sizeBytes
            }
            .prefix(3)
            .map { $0 }
    }

    func bytes(for categoriesToSum: [CleanupCategory]) -> Int64 {
        categories
            .filter { categoriesToSum.contains($0.category) }
            .reduce(0) { partial, entry in
                partial + entry.sizeBytes
            }
    }

    func refreshDiskStats() {
        let homeURL = FileManager.default.homeDirectoryForCurrentUser
        let keys: Set<URLResourceKey> = [
            .volumeTotalCapacityKey,
            .volumeAvailableCapacityForImportantUsageKey,
            .volumeAvailableCapacityKey
        ]

        guard let values = try? homeURL.resourceValues(forKeys: keys) else {
            return
        }

        totalDiskBytes = Int64(values.volumeTotalCapacity ?? 0)
        let free = values.volumeAvailableCapacityForImportantUsage ?? Int64(values.volumeAvailableCapacity ?? 0)
        freeDiskBytes = max(0, free)
    }

    func selectAll(_ selected: Bool) {
        for index in categories.indices {
            categories[index].selected = selected
        }
    }

    func scan() {
        guard !isScanning, !isCleaning else {
            return
        }

        isScanning = true
        scanProgress = 0
        statusText = "Сканирование файлов..."
        warnings = []

        Task {
            let categorySnapshot = categories
            if categorySnapshot.isEmpty {
                scanProgress = 1
            }

            let total = Double(categorySnapshot.count)
            var completedCount = 0
            var collectedWarnings: [String] = []

            await withTaskGroup(of: CategoryReport.self) { group in
                for entry in categorySnapshot {
                    group.addTask {
                        await self.cleanupEngine.report(for: entry.category)
                    }
                }

                for await report in group {
                    if let idx = categories.firstIndex(where: { $0.category == report.category }) {
                        categories[idx].sizeBytes = report.sizeBytes
                    }
                    collectedWarnings.append(contentsOf: CleanupWarningFormatter.warnings(from: report.issues))
                    completedCount += 1
                    scanProgress = Double(completedCount) / total
                }
            }

            lastScanDate = Date()
            warnings = unique(collectedWarnings)
            statusText = totalBytes == 0
                ? "Ненужные файлы не найдены."
                : "Найдено \(ByteFormatter.string(totalBytes)) временных данных."
            isScanning = false
            refreshDiskStats()
        }
    }

    func cleanSelected(createOperationReport: Bool) {
        guard !isCleaning else {
            return
        }

        let selected = selectedCategories
        guard !selected.isEmpty else {
            statusText = "Выберите хотя бы одну категорию."
            return
        }

        isCleaning = true
        statusText = "Очистка выбранных категорий..."
        warnings = []

        Task {
            let operationReportPath = createOperationReport ? makeOperationReport(categories: selected) : nil
            let result = await cleanupEngine.clean(categories: selected)
            lastFreedBytes = result.freedBytes

            var mergedWarnings = CleanupWarningFormatter.warnings(from: result.issues)
            if createOperationReport, operationReportPath == nil {
                mergedWarnings.append("Не удалось создать отчёт операции перед очисткой.")
            }

            warnings = unique(mergedWarnings)
            if let operationReportPath {
                statusText = "Очистка завершена. Освобождено \(ByteFormatter.string(result.freedBytes)). Отчёт: \(operationReportPath.lastPathComponent)."
            } else {
                statusText = "Очистка завершена. Освобождено \(ByteFormatter.string(result.freedBytes))."
            }
            isCleaning = false
            refreshDiskStats()
            scan()
        }
    }

    private var selectedCategories: [CleanupCategory] {
        categories.filter(\.selected).map(\.category)
    }

    private func makeOperationReport(categories selected: [CleanupCategory]) -> URL? {
        struct OperationReport: Codable {
            struct CategoryEntry: Codable {
                let category: String
                let bytes: Int64
                let selected: Bool
            }

            let createdAt: Date
            let selectedTotalBytes: Int64
            let entries: [CategoryEntry]
        }

        let fileManager = FileManager.default
        let directory = fileManager.homeDirectoryForCurrentUser
            .appendingPathComponent("Documents", isDirectory: true)
            .appendingPathComponent("MacCacheCleaner", isDirectory: true)

        do {
            try fileManager.createDirectory(at: directory, withIntermediateDirectories: true)

            let entries = categories.map { state in
                OperationReport.CategoryEntry(
                    category: state.category.rawValue,
                    bytes: state.sizeBytes,
                    selected: selected.contains(state.category)
                )
            }

            let operationReport = OperationReport(
                createdAt: Date(),
                selectedTotalBytes: selectedBytes,
                entries: entries
            )

            let formatter = DateFormatter()
            formatter.dateFormat = "yyyyMMdd_HHmmss"
            let filename = "\(AppMetadata.operationReportFilePrefix)_\(formatter.string(from: Date())).json"
            let fileURL = directory.appendingPathComponent(filename)

            let data = try JSONEncoder().encode(operationReport)
            try data.write(to: fileURL, options: [.atomic])

            return fileURL
        } catch {
            return nil
        }
    }

    private func unique(_ values: [String]) -> [String] {
        var seen = Set<String>()
        return values.filter { seen.insert($0).inserted }
    }
}
