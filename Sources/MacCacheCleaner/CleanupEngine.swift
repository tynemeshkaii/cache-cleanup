import Darwin
import Foundation

enum CleanupEngineError: LocalizedError {
    case unsafePath(String)

    var errorDescription: String? {
        switch self {
        case .unsafePath(let path):
            return "Путь вне разрешенного списка: \(path)"
        }
    }
}

actor CleanupEngine {
    private let fileManager = FileManager.default

    private var homeURL: URL {
        fileManager.homeDirectoryForCurrentUser
    }

    func report(for category: CleanupCategory) -> CategoryReport {
        let targets = resolveTargets(for: category)
        let warnings = targets.compactMap { target -> String? in
            isSafePath(target.url) ? nil : "Пропущен небезопасный путь: \(target.url.path)"
        }

        let total = targets
            .filter { isSafePath($0.url) }
            .reduce(Int64(0)) { partial, target in
                partial + size(of: target)
            }

        return CategoryReport(category: category, sizeBytes: total, warnings: warnings)
    }

    func clean(categories: [CleanupCategory]) -> CleanupRunResult {
        var freedBytes: Int64 = 0
        var warnings: [String] = []

        for category in categories {
            for target in resolveTargets(for: category) {
                if !isSafePath(target.url) {
                    warnings.append("Пропущен небезопасный путь: \(target.url.path)")
                    continue
                }

                guard exists(target.url) else {
                    continue
                }

                let before = size(of: target)
                guard before > 0 else {
                    continue
                }

                do {
                    switch target.mode {
                    case .clearDirectoryContents:
                        try clearDirectoryContents(target.url)
                    case .removeItem:
                        try removeItem(target.url)
                    }
                } catch {
                    warnings.append("Не удалось очистить \(target.url.path): \(error.localizedDescription)")
                    continue
                }

                let after = size(of: target)
                freedBytes += max(0, before - after)
            }
        }

        return CleanupRunResult(freedBytes: freedBytes, warnings: warnings, backupPath: nil)
    }

    private func resolveTargets(for category: CleanupCategory) -> [CleanupTarget] {
        switch category {
        case .userCaches:
            // Cleans all of ~/Library/Caches except subdirs owned by
            // browserCaches and packageManagerCaches, so categories are non-overlapping.
            let ownedByOtherCategories: Set<String> = [
                "com.apple.Safari", "Google", "com.google.Chrome",
                "BraveSoftware", "com.microsoft.edgemac", "Firefox", "org.mozilla.firefox",
                "pip", "Homebrew", "npm", "node-gyp"
            ]
            return subcacheTargets(excluding: ownedByOtherCategories)

        case .containerCaches:
            return containerDirectories(
                rootRelativePath: "Library/Containers",
                suffixPath: "Data/Library/Caches"
            )
            .map { CleanupTarget(url: $0, mode: .clearDirectoryContents) }

        case .developerArtifacts:
            return [
                cleanupDirectory("Library/Developer/Xcode/DerivedData"),
                cleanupDirectory("Library/Developer/Xcode/Archives"),
                cleanupDirectory("Library/Developer/CoreSimulator/Caches"),
                cleanupDirectory("Library/Application Support/Cursor/CachedData"),
                cleanupDirectory("Library/Application Support/Cursor/logs"),
                cleanupDirectory(".cursor-server/data/Machine/logs")
            ]

        case .browserCaches:
            return [
                cleanupDirectory("Library/Caches/com.apple.Safari"),
                cleanupDirectory("Library/Caches/Google/Chrome"),
                cleanupDirectory("Library/Caches/com.google.Chrome"),
                cleanupDirectory("Library/Caches/BraveSoftware/Brave-Browser"),
                cleanupDirectory("Library/Caches/com.microsoft.edgemac"),
                cleanupDirectory("Library/Caches/Firefox"),
                cleanupDirectory("Library/Caches/org.mozilla.firefox")
            ]

        case .packageManagerCaches:
            // Library/Caches/{pip,Homebrew,npm,node-gyp} are owned here
            // (excluded from userCaches above), so no overlap.
            return [
                cleanupDirectory(".cache/pip"),
                cleanupDirectory("Library/Caches/pip"),
                cleanupDirectory("Library/Caches/Homebrew"),
                cleanupDirectory("Library/Caches/npm"),
                cleanupDirectory(".npm/_cacache"),
                cleanupDirectory(".yarn/berry/cache"),
                cleanupDirectory("Library/Caches/node-gyp")
            ]

        case .logFiles:
            var targets = [
                cleanupDirectory("Library/Logs"),
                cleanupDirectory("Library/Application Support/CrashReporter")
            ]
            targets += containerDirectories(
                rootRelativePath: "Library/Containers",
                suffixPath: "Data/Library/Logs"
            )
            .map { CleanupTarget(url: $0, mode: .clearDirectoryContents) }
            return targets

        case .trash:
            var targets = [cleanupDirectory(".Trash")]
            targets += externalVolumeTrashTargets()
            return targets
        }
    }

    private func cleanupDirectory(_ relativePath: String) -> CleanupTarget {
        CleanupTarget(
            url: homeURL.appendingPathComponent(relativePath, isDirectory: true),
            mode: .clearDirectoryContents
        )
    }

    /// Returns a target per top-level entry in ~/Library/Caches,
    /// skipping names listed in `excluding`. Used by userCaches to avoid
    /// overlapping with browserCaches and packageManagerCaches.
    private func subcacheTargets(excluding: Set<String>) -> [CleanupTarget] {
        let cachesURL = homeURL.appendingPathComponent("Library/Caches", isDirectory: true)
        guard let children = try? fileManager.contentsOfDirectory(
            at: cachesURL,
            includingPropertiesForKeys: nil,
            options: []
        ) else {
            return []
        }
        return children
            .filter { !excluding.contains($0.lastPathComponent) }
            .map { CleanupTarget(url: $0, mode: .removeItem) }
    }

    private func exists(_ url: URL) -> Bool {
        fileManager.fileExists(atPath: url.path)
    }

    private func containerDirectories(rootRelativePath: String, suffixPath: String) -> [URL] {
        let root = homeURL.appendingPathComponent(rootRelativePath, isDirectory: true)
        guard let directories = try? fileManager.contentsOfDirectory(
            at: root,
            includingPropertiesForKeys: [.isDirectoryKey],
            options: [.skipsHiddenFiles]
        ) else {
            return []
        }

        return directories.compactMap { directory in
            var isDirectory: ObjCBool = false
            guard fileManager.fileExists(atPath: directory.path, isDirectory: &isDirectory), isDirectory.boolValue else {
                return nil
            }

            let candidate = directory.appendingPathComponent(suffixPath, isDirectory: true)
            var candidateIsDirectory: ObjCBool = false
            guard fileManager.fileExists(atPath: candidate.path, isDirectory: &candidateIsDirectory), candidateIsDirectory.boolValue else {
                return nil
            }

            return candidate
        }
    }

    private func externalVolumeTrashTargets() -> [CleanupTarget] {
        let uid = String(getuid())
        let volumesURL = URL(fileURLWithPath: "/Volumes", isDirectory: true)

        guard let volumes = try? fileManager.contentsOfDirectory(
            at: volumesURL,
            includingPropertiesForKeys: [.isDirectoryKey],
            options: [.skipsHiddenFiles]
        ) else {
            return []
        }

        return volumes.compactMap { volume in
            let userTrash = volume
                .appendingPathComponent(".Trashes", isDirectory: true)
                .appendingPathComponent(uid, isDirectory: true)

            var isDirectory: ObjCBool = false
            guard fileManager.fileExists(atPath: userTrash.path, isDirectory: &isDirectory), isDirectory.boolValue else {
                return nil
            }

            return CleanupTarget(url: userTrash, mode: .clearDirectoryContents)
        }
    }

    private func isSafePath(_ url: URL) -> Bool {
        let path = url.standardizedFileURL.path
        let homePath = homeURL.standardizedFileURL.path
        let allowedPrefixes = [
            "\(homePath)/Library/Caches",
            "\(homePath)/Library/Containers",
            "\(homePath)/Library/Developer",
            "\(homePath)/Library/Logs",
            "\(homePath)/Library/Application Support",
            "\(homePath)/.cache",
            "\(homePath)/.npm",
            "\(homePath)/.yarn",
            "\(homePath)/.Trash",
            "\(homePath)/.cursor-server"
        ]

        if path.hasPrefix("/Volumes/") && path.contains("/.Trashes/") {
            return true
        }

        return allowedPrefixes.contains(where: { prefix in
            path == prefix || path.hasPrefix(prefix + "/")
        })
    }

    private func size(of target: CleanupTarget) -> Int64 {
        switch target.mode {
        case .removeItem:
            return recursiveSize(of: target.url)
        case .clearDirectoryContents:
            guard let children = try? fileManager.contentsOfDirectory(
                at: target.url,
                includingPropertiesForKeys: nil,
                options: []
            ) else {
                return 0
            }

            return children.reduce(Int64(0)) { sum, child in
                sum + recursiveSize(of: child)
            }
        }
    }

    private func recursiveSize(of url: URL) -> Int64 {
        var isDirectory: ObjCBool = false
        guard fileManager.fileExists(atPath: url.path, isDirectory: &isDirectory) else {
            return 0
        }

        if !isDirectory.boolValue {
            return fileSize(of: url)
        }

        let resourceKeys: Set<URLResourceKey> = [
            .isRegularFileKey,
            .isDirectoryKey,
            .isSymbolicLinkKey,
            .totalFileAllocatedSizeKey,
            .fileAllocatedSizeKey,
            .fileSizeKey
        ]

        guard let enumerator = fileManager.enumerator(
            at: url,
            includingPropertiesForKeys: Array(resourceKeys),
            options: [],
            errorHandler: { _, _ in true }
        ) else {
            return 0
        }

        var total: Int64 = 0

        for case let fileURL as URL in enumerator {
            guard let values = try? fileURL.resourceValues(forKeys: resourceKeys) else {
                continue
            }

            if values.isSymbolicLink == true {
                continue
            }

            if values.isRegularFile == true {
                let fileBytes = Int64(
                    values.totalFileAllocatedSize ?? values.fileAllocatedSize ?? values.fileSize ?? 0
                )
                total += fileBytes
            }
        }

        return total
    }

    private func fileSize(of url: URL) -> Int64 {
        let keys: Set<URLResourceKey> = [
            .totalFileAllocatedSizeKey,
            .fileAllocatedSizeKey,
            .fileSizeKey
        ]
        guard let values = try? url.resourceValues(forKeys: keys) else {
            return 0
        }
        return Int64(values.totalFileAllocatedSize ?? values.fileAllocatedSize ?? values.fileSize ?? 0)
    }

    private func clearDirectoryContents(_ directory: URL) throws {
        guard isSafePath(directory) else {
            throw CleanupEngineError.unsafePath(directory.path)
        }

        guard exists(directory) else {
            return
        }

        let children = try fileManager.contentsOfDirectory(
            at: directory,
            includingPropertiesForKeys: nil,
            options: []
        )

        for child in children {
            try removeItem(child)
        }
    }

    private func removeItem(_ url: URL) throws {
        guard isSafePath(url) else {
            throw CleanupEngineError.unsafePath(url.path)
        }
        guard exists(url) else {
            return
        }
        try fileManager.removeItem(at: url)
    }
}
