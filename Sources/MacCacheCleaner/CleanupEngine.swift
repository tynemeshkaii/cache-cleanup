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
    private let userCacheEntriesOwnedByOtherCategories: Set<String> = [
        "com.apple.Safari", "Google", "com.google.Chrome",
        "BraveSoftware", "com.microsoft.edgemac", "Firefox", "org.mozilla.firefox",
        "pip", "Homebrew", "npm", "node-gyp"
    ]

    private let staticSafeRelativeRoots: [String] = [
        "Library/Developer/Xcode/DerivedData",
        "Library/Developer/Xcode/Archives",
        "Library/Developer/CoreSimulator/Caches",
        "Library/Application Support/Cursor/CachedData",
        "Library/Application Support/Cursor/logs",
        ".cursor-server/data/Machine/logs",
        "Library/Caches/com.apple.Safari",
        "Library/Caches/Google/Chrome",
        "Library/Caches/com.google.Chrome",
        "Library/Caches/BraveSoftware/Brave-Browser",
        "Library/Caches/com.microsoft.edgemac",
        "Library/Caches/Firefox",
        "Library/Caches/org.mozilla.firefox",
        ".cache/pip",
        "Library/Caches/pip",
        "Library/Caches/Homebrew",
        "Library/Caches/npm",
        ".npm/_cacache",
        ".yarn/berry/cache",
        "Library/Caches/node-gyp",
        "Library/Logs",
        "Library/Application Support/CrashReporter",
        ".Trash"
    ]

    private let allowedContainerSuffixes: [String] = [
        "Data/Library/Caches",
        "Data/Library/Logs"
    ]

    private struct TargetResolution {
        var targets: [CleanupTarget]
        var issues: [CleanupIssue]
    }

    private struct SizeOutcome {
        var bytes: Int64
        var issues: [CleanupIssue]
    }

    private enum PathStatus {
        case missing
        case existing(isDirectory: Bool)
        case inaccessible(String)
    }

    private enum DirectoryReadResult {
        case entries([URL])
        case missing
        case issue(CleanupIssue)
    }

    private let fileManager = FileManager.default

    private var homeURL: URL {
        fileManager.homeDirectoryForCurrentUser
    }

    func report(for category: CleanupCategory) -> CategoryReport {
        let resolution = resolveTargets(for: category, operation: .scan)
        var total: Int64 = 0
        var issues = resolution.issues

        for target in resolution.targets {
            guard isSafePath(target.url) else {
                issues.append(Self.issue(.unsafe, operation: .scan, url: target.url))
                continue
            }

            let sizeOutcome = size(of: target, operation: .scan)
            total += sizeOutcome.bytes
            issues.append(contentsOf: sizeOutcome.issues)
        }

        return CategoryReport(category: category, sizeBytes: total, issues: Self.uniqueIssues(issues))
    }

    func clean(categories: [CleanupCategory]) -> CleanupRunResult {
        var freedBytes: Int64 = 0
        var issues: [CleanupIssue] = []

        for category in categories {
            let resolution = resolveTargets(for: category, operation: .clean)
            issues.append(contentsOf: resolution.issues)

            for target in resolution.targets {
                guard isSafePath(target.url) else {
                    issues.append(Self.issue(.unsafe, operation: .clean, url: target.url))
                    continue
                }

                let before = size(of: target, operation: .clean)
                issues.append(contentsOf: before.issues)
                guard before.bytes > 0 else {
                    continue
                }

                issues.append(contentsOf: clean(target: target))

                let after = size(of: target, operation: .clean)
                issues.append(contentsOf: after.issues)
                guard after.bytes < before.bytes else {
                    continue
                }

                freedBytes += max(0, before.bytes - after.bytes)
            }
        }

        return CleanupRunResult(freedBytes: freedBytes, issues: Self.uniqueIssues(issues), operationReportPath: nil)
    }

    private func resolveTargets(for category: CleanupCategory, operation: CleanupOperation) -> TargetResolution {
        switch category {
        case .userCaches:
            return subcacheTargets(excluding: userCacheEntriesOwnedByOtherCategories, operation: operation)

        case .containerCaches:
            let resolution = containerDirectories(
                rootRelativePath: "Library/Containers",
                suffixPath: "Data/Library/Caches",
                operation: operation
            )
            return TargetResolution(
                targets: resolution.targets.map { CleanupTarget(url: $0, mode: .clearDirectoryContents) },
                issues: resolution.issues
            )

        case .developerArtifacts:
            return TargetResolution(
                targets: [
                    cleanupDirectory("Library/Developer/Xcode/DerivedData"),
                    cleanupDirectory("Library/Developer/Xcode/Archives"),
                    cleanupDirectory("Library/Developer/CoreSimulator/Caches"),
                    cleanupDirectory("Library/Application Support/Cursor/CachedData"),
                    cleanupDirectory("Library/Application Support/Cursor/logs"),
                    cleanupDirectory(".cursor-server/data/Machine/logs")
                ],
                issues: []
            )

        case .browserCaches:
            return TargetResolution(
                targets: [
                    cleanupDirectory("Library/Caches/com.apple.Safari"),
                    cleanupDirectory("Library/Caches/Google/Chrome"),
                    cleanupDirectory("Library/Caches/com.google.Chrome"),
                    cleanupDirectory("Library/Caches/BraveSoftware/Brave-Browser"),
                    cleanupDirectory("Library/Caches/com.microsoft.edgemac"),
                    cleanupDirectory("Library/Caches/Firefox"),
                    cleanupDirectory("Library/Caches/org.mozilla.firefox")
                ],
                issues: []
            )

        case .packageManagerCaches:
            return TargetResolution(
                targets: [
                    cleanupDirectory(".cache/pip"),
                    cleanupDirectory("Library/Caches/pip"),
                    cleanupDirectory("Library/Caches/Homebrew"),
                    cleanupDirectory("Library/Caches/npm"),
                    cleanupDirectory(".npm/_cacache"),
                    cleanupDirectory(".yarn/berry/cache"),
                    cleanupDirectory("Library/Caches/node-gyp")
                ],
                issues: []
            )

        case .logFiles:
            var targets: [CleanupTarget] = [
                cleanupDirectory("Library/Logs"),
                cleanupDirectory("Library/Application Support/CrashReporter")
            ]
            let resolution = containerDirectories(
                rootRelativePath: "Library/Containers",
                suffixPath: "Data/Library/Logs",
                operation: operation
            )
            targets += resolution.targets.map { CleanupTarget(url: $0, mode: .clearDirectoryContents) }
            return TargetResolution(targets: targets, issues: resolution.issues)

        case .trash:
            var targets = [cleanupDirectory(".Trash")]
            let resolution = externalVolumeTrashTargets(operation: operation)
            targets += resolution.targets
            return TargetResolution(targets: targets, issues: resolution.issues)
        }
    }

    private func cleanupDirectory(_ relativePath: String) -> CleanupTarget {
        CleanupTarget(
            url: homeURL.appendingPathComponent(relativePath, isDirectory: true),
            mode: .clearDirectoryContents
        )
    }

    private func subcacheTargets(excluding: Set<String>, operation: CleanupOperation) -> TargetResolution {
        let cachesURL = homeURL.appendingPathComponent("Library/Caches", isDirectory: true)

        switch directoryContents(of: cachesURL, operation: operation) {
        case .entries(let children):
            return TargetResolution(
                targets: children
                    .filter { !excluding.contains($0.lastPathComponent) }
                    .map { CleanupTarget(url: $0, mode: .removeItem) },
                issues: []
            )
        case .missing:
            return TargetResolution(targets: [], issues: [])
        case .issue(let issue):
            return TargetResolution(targets: [], issues: [issue])
        }
    }

    private func containerDirectories(
        rootRelativePath: String,
        suffixPath: String,
        operation: CleanupOperation
    ) -> (targets: [URL], issues: [CleanupIssue]) {
        let root = homeURL.appendingPathComponent(rootRelativePath, isDirectory: true)
        let rootContents = directoryContents(
            of: root,
            operation: operation,
            includingPropertiesForKeys: [.isDirectoryKey],
            options: [.skipsHiddenFiles]
        )

        let directories: [URL]
        switch rootContents {
        case .entries(let value):
            directories = value
        case .missing:
            return ([], [])
        case .issue(let issue):
            return ([], [issue])
        }

        var issues: [CleanupIssue] = []
        let targets = directories.compactMap { directory -> URL? in
            switch pathStatus(of: directory) {
            case .missing:
                return nil
            case .existing(let isDirectory):
                guard isDirectory else {
                    return nil
                }
            case .inaccessible(let message):
                issues.append(Self.issue(.inaccessible, operation: operation, url: directory, message: message))
                return nil
            }

            let candidate = directory.appendingPathComponent(suffixPath, isDirectory: true)
            switch pathStatus(of: candidate) {
            case .missing:
                return nil
            case .existing(let isDirectory):
                return isDirectory ? candidate : nil
            case .inaccessible(let message):
                issues.append(Self.issue(.inaccessible, operation: operation, url: candidate, message: message))
                return nil
            }
        }

        return (targets, issues)
    }

    private func externalVolumeTrashTargets(operation: CleanupOperation) -> TargetResolution {
        let uid = String(getuid())
        let volumesURL = URL(fileURLWithPath: "/Volumes", isDirectory: true)
        let rootContents = directoryContents(
            of: volumesURL,
            operation: operation,
            includingPropertiesForKeys: [.isDirectoryKey],
            options: [.skipsHiddenFiles]
        )

        let volumes: [URL]
        switch rootContents {
        case .entries(let value):
            volumes = value
        case .missing:
            return TargetResolution(targets: [], issues: [])
        case .issue(let issue):
            return TargetResolution(targets: [], issues: [issue])
        }

        var issues: [CleanupIssue] = []
        let targets = volumes.compactMap { volume -> CleanupTarget? in
            let userTrash = volume
                .appendingPathComponent(".Trashes", isDirectory: true)
                .appendingPathComponent(uid, isDirectory: true)

            switch pathStatus(of: userTrash) {
            case .missing:
                return nil
            case .existing(let isDirectory):
                guard isDirectory else {
                    return nil
                }
            case .inaccessible(let message):
                issues.append(Self.issue(.inaccessible, operation: operation, url: userTrash, message: message))
                return nil
            }

            return CleanupTarget(url: userTrash, mode: .clearDirectoryContents)
        }

        return TargetResolution(targets: targets, issues: issues)
    }

    private func isSafePath(_ url: URL) -> Bool {
        let path = url.standardizedFileURL.path
        return isSafeStaticRoot(path)
            || isSafeUserCacheEntry(path)
            || isSafeContainerPath(path)
            || isSafeExternalTrashPath(path)
    }

    private func isSafeStaticRoot(_ path: String) -> Bool {
        staticSafeRelativeRoots.contains { relativeRoot in
            isPath(path, insideOrEqualTo: homeURL.appendingPathComponent(relativeRoot).standardizedFileURL.path)
        }
    }

    private func isSafeUserCacheEntry(_ path: String) -> Bool {
        let cachesRootPath = homeURL
            .appendingPathComponent("Library/Caches", isDirectory: true)
            .standardizedFileURL.path

        guard path.hasPrefix(cachesRootPath + "/") else {
            return false
        }

        let remainder = path.dropFirst(cachesRootPath.count + 1)
        guard !remainder.isEmpty, !remainder.contains("/") else {
            return false
        }

        return !userCacheEntriesOwnedByOtherCategories.contains(String(remainder))
    }

    private func isSafeContainerPath(_ path: String) -> Bool {
        let containersRootPath = homeURL
            .appendingPathComponent("Library/Containers", isDirectory: true)
            .standardizedFileURL.path

        guard path.hasPrefix(containersRootPath + "/") else {
            return false
        }

        let relativePath = String(path.dropFirst(containersRootPath.count + 1))

        return allowedContainerSuffixes.contains { suffix in
            relativePath.hasSuffix("/" + suffix) || relativePath.contains("/" + suffix + "/")
        }
    }

    private func isSafeExternalTrashPath(_ path: String) -> Bool {
        let uid = String(getuid())
        let marker = "/.Trashes/\(uid)"

        guard path.hasPrefix("/Volumes/"), let markerRange = path.range(of: marker) else {
            return false
        }

        let suffix = path[markerRange.upperBound...]
        return suffix.isEmpty || suffix.first == "/"
    }

    private func isPath(_ path: String, insideOrEqualTo root: String) -> Bool {
        path == root || path.hasPrefix(root + "/")
    }

    private func size(of target: CleanupTarget, operation: CleanupOperation) -> SizeOutcome {
        switch target.mode {
        case .removeItem:
            return recursiveSize(of: target.url, operation: operation)
        case .clearDirectoryContents:
            switch directoryContents(of: target.url, operation: operation) {
            case .entries(let children):
                return children.reduce(into: SizeOutcome(bytes: 0, issues: [])) { partial, child in
                    let childOutcome = recursiveSize(of: child, operation: operation)
                    partial.bytes += childOutcome.bytes
                    partial.issues.append(contentsOf: childOutcome.issues)
                }
            case .missing:
                return SizeOutcome(bytes: 0, issues: [])
            case .issue(let issue):
                return SizeOutcome(bytes: 0, issues: [issue])
            }
        }
    }

    private func recursiveSize(of url: URL, operation: CleanupOperation) -> SizeOutcome {
        switch pathStatus(of: url) {
        case .missing:
            return SizeOutcome(bytes: 0, issues: [])
        case .existing(let isDirectory):
            if !isDirectory {
                return fileSize(of: url, operation: operation)
            }
        case .inaccessible(let message):
            return SizeOutcome(
                bytes: 0,
                issues: [Self.issue(.inaccessible, operation: operation, url: url, message: message)]
            )
        }

        let resourceKeys: Set<URLResourceKey> = [
            .isRegularFileKey,
            .isDirectoryKey,
            .isSymbolicLinkKey,
            .totalFileAllocatedSizeKey,
            .fileAllocatedSizeKey,
            .fileSizeKey
        ]

        var issues: [CleanupIssue] = []
        var reportedChildAccessFailure = false

        guard let enumerator = fileManager.enumerator(
            at: url,
            includingPropertiesForKeys: Array(resourceKeys),
            options: [],
            errorHandler: { _, error in
                guard !reportedChildAccessFailure else {
                    return true
                }
                reportedChildAccessFailure = true
                issues.append(
                    Self.issue(
                        .inaccessible,
                        operation: operation,
                        url: url,
                        message: "Часть содержимого директории недоступна: \(error.localizedDescription)"
                    )
                )
                return true
            }
        ) else {
            return SizeOutcome(
                bytes: 0,
                issues: [Self.issue(.inaccessible, operation: operation, url: url, message: "Не удалось перечислить содержимое директории.")]
            )
        }

        var total: Int64 = 0
        var reportedMetadataFailure = false

        for case let fileURL as URL in enumerator {
            guard let values = try? fileURL.resourceValues(forKeys: resourceKeys) else {
                if !reportedMetadataFailure {
                    reportedMetadataFailure = true
                    issues.append(
                        Self.issue(
                            .inaccessible,
                            operation: operation,
                            url: url,
                            message: "Часть содержимого директории недоступна."
                        )
                    )
                }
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

        return SizeOutcome(bytes: total, issues: issues)
    }

    private func fileSize(of url: URL, operation: CleanupOperation) -> SizeOutcome {
        let keys: Set<URLResourceKey> = [
            .totalFileAllocatedSizeKey,
            .fileAllocatedSizeKey,
            .fileSizeKey
        ]

        do {
            let values = try url.resourceValues(forKeys: keys)
            return SizeOutcome(
                bytes: Int64(values.totalFileAllocatedSize ?? values.fileAllocatedSize ?? values.fileSize ?? 0),
                issues: []
            )
        } catch {
            if Self.isMissingError(error) {
                return SizeOutcome(bytes: 0, issues: [])
            }

            return SizeOutcome(
                bytes: 0,
                issues: [Self.issue(.inaccessible, operation: operation, url: url, message: error.localizedDescription)]
            )
        }
    }

    private func clean(target: CleanupTarget) -> [CleanupIssue] {
        switch target.mode {
        case .clearDirectoryContents:
            return clearDirectoryContents(target.url)
        case .removeItem:
            return removeItem(target.url)
        }
    }

    private func clearDirectoryContents(_ directory: URL) -> [CleanupIssue] {
        guard isSafePath(directory) else {
            return [Self.issue(.unsafe, operation: .clean, url: directory)]
        }

        switch directoryContents(of: directory, operation: .clean) {
        case .entries(let children):
            return children.flatMap(removeItem)
        case .missing:
            return []
        case .issue(let issue):
            return [issue]
        }
    }

    private func removeItem(_ url: URL) -> [CleanupIssue] {
        guard isSafePath(url) else {
            return [Self.issue(.unsafe, operation: .clean, url: url)]
        }

        switch pathStatus(of: url) {
        case .missing:
            return []
        case .existing:
            break
        case .inaccessible(let message):
            return [Self.issue(.inaccessible, operation: .clean, url: url, message: message)]
        }

        do {
            try fileManager.removeItem(at: url)
            return []
        } catch {
            if Self.isMissingError(error) {
                return []
            }

            return [Self.issue(.cleanupFailed, operation: .clean, url: url, message: error.localizedDescription)]
        }
    }

    private func pathStatus(of url: URL) -> PathStatus {
        do {
            let attributes = try fileManager.attributesOfItem(atPath: url.path)
            let type = attributes[.type] as? FileAttributeType
            return .existing(isDirectory: type == .typeDirectory)
        } catch {
            if Self.isMissingError(error) {
                return .missing
            }
            return .inaccessible(error.localizedDescription)
        }
    }

    private func directoryContents(
        of directory: URL,
        operation: CleanupOperation,
        includingPropertiesForKeys keys: [URLResourceKey]? = nil,
        options: FileManager.DirectoryEnumerationOptions = []
    ) -> DirectoryReadResult {
        switch pathStatus(of: directory) {
        case .missing:
            return .missing
        case .existing(let isDirectory):
            guard isDirectory else {
                return .issue(
                    Self.issue(
                        .inaccessible,
                        operation: operation,
                        url: directory,
                        message: "Ожидалась директория."
                    )
                )
            }
        case .inaccessible(let message):
            return .issue(Self.issue(.inaccessible, operation: operation, url: directory, message: message))
        }

        do {
            return .entries(
                try fileManager.contentsOfDirectory(
                    at: directory,
                    includingPropertiesForKeys: keys,
                    options: options
                )
            )
        } catch {
            if Self.isMissingError(error) {
                return .missing
            }
            return .issue(Self.issue(.inaccessible, operation: operation, url: directory, message: error.localizedDescription))
        }
    }

    private static func issue(
        _ kind: CleanupIssueKind,
        operation: CleanupOperation,
        url: URL,
        message: String? = nil
    ) -> CleanupIssue {
        let defaultMessage: String
        switch kind {
        case .missing:
            defaultMessage = "Путь не найден."
        case .inaccessible:
            defaultMessage = "Нет доступа к пути."
        case .unsafe:
            defaultMessage = CleanupEngineError.unsafePath(url.path).localizedDescription
        case .cleanupFailed:
            defaultMessage = "Не удалось выполнить очистку."
        }

        return CleanupIssue(
            kind: kind,
            operation: operation,
            url: url,
            message: message ?? defaultMessage
        )
    }

    private static func isMissingError(_ error: Error) -> Bool {
        let nsError = error as NSError
        return nsError.domain == NSCocoaErrorDomain && nsError.code == NSFileReadNoSuchFileError
    }

    private static func uniqueIssues(_ issues: [CleanupIssue]) -> [CleanupIssue] {
        var seen = Set<String>()

        return issues.filter { issue in
            let key = [
                issue.kind.rawValue,
                issue.operation.rawValue,
                issue.url.standardizedFileURL.path,
                issue.message
            ].joined(separator: "|")
            return seen.insert(key).inserted
        }
    }
}
