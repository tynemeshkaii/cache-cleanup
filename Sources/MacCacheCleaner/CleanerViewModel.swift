import Combine
import Foundation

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
            let snapshot = categories
            if snapshot.isEmpty {
                scanProgress = 1
            }

            let total = Double(snapshot.count)
            var completedCount = 0
            var collectedWarnings: [String] = []

            await withTaskGroup(of: CategoryReport.self) { group in
                for entry in snapshot {
                    group.addTask {
                        await self.cleanupEngine.report(for: entry.category)
                    }
                }

                for await report in group {
                    // Update only sizeBytes — preserves selection changes made mid-scan
                    if let idx = categories.firstIndex(where: { $0.category == report.category }) {
                        categories[idx].sizeBytes = report.sizeBytes
                    }
                    collectedWarnings.append(contentsOf: report.warnings)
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

    func cleanSelected(createSnapshot: Bool) {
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
            let backupPath = createSnapshot ? createCleanupSnapshot(categories: selected) : nil
            let result = await cleanupEngine.clean(categories: selected)
            lastFreedBytes = result.freedBytes

            var mergedWarnings = result.warnings
            if createSnapshot, backupPath == nil {
                mergedWarnings.append("Не удалось создать snapshot перед очисткой.")
            }

            warnings = unique(mergedWarnings)
            if let backupPath {
                statusText = "Очистка завершена. Освобождено \(ByteFormatter.string(result.freedBytes)). Snapshot: \(backupPath.lastPathComponent)."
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

    private func createCleanupSnapshot(categories selected: [CleanupCategory]) -> URL? {
        struct Snapshot: Codable {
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
                Snapshot.CategoryEntry(
                    category: state.category.rawValue,
                    bytes: state.sizeBytes,
                    selected: selected.contains(state.category)
                )
            }

            let snapshot = Snapshot(
                createdAt: Date(),
                selectedTotalBytes: selectedBytes,
                entries: entries
            )

            let formatter = DateFormatter()
            formatter.dateFormat = "yyyyMMdd_HHmmss"
            let filename = "cleanup_snapshot_\(formatter.string(from: Date())).json"
            let fileURL = directory.appendingPathComponent(filename)

            let data = try JSONEncoder().encode(snapshot)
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
