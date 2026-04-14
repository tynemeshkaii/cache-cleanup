import Testing
@testable import MacCacheCleaner

struct CleanerViewModelTests {
    private let testHomePath = "/Users/tester"

    @Test
    func warningsIgnoreMissingIssues() {
        #expect(
            CleanupWarningFormatter.warningText(
                kind: .missing,
                path: "/Users/tester/Library/Caches/com.example",
                message: "Путь не найден.",
                homePath: testHomePath
            ) == nil
        )
    }

    @Test
    func warningsFormatInaccessibleIssueWithFullDiskAccessHint() {
        #expect(
            CleanupWarningFormatter.warningText(
                kind: .inaccessible,
                path: "/Users/tester/Library/Containers/com.example/Data/Library/Caches",
                message: "Operation not permitted",
                homePath: testHomePath
            )
                == "Нет доступа к ~/Library/Containers/com.example/Data/Library/Caches. Проверьте Full Disk Access."
        )
    }

    @Test
    func warningsKeepUnsafeAndCleanupFailedIssues() {
        #expect(
            CleanupWarningFormatter.warningText(
                kind: .unsafe,
                path: "/tmp/not-allowed",
                message: "Путь вне разрешенного списка: /tmp/not-allowed",
                homePath: testHomePath
            ) == "Путь вне разрешённого списка: /tmp/not-allowed"
        )

        #expect(
            CleanupWarningFormatter.warningText(
                kind: .cleanupFailed,
                path: "/Users/tester/Library/Logs/App",
                message: "Operation not permitted",
                homePath: testHomePath
            ) == "Не удалось очистить ~/Library/Logs/App: Operation not permitted"
        )
    }

    @Test
    func displayPathMapsHomePrefixToTilde() {
        #expect(
            CleanupWarningFormatter.displayPath(
                path: "/Users/tester/Library/Logs",
                homePath: testHomePath
            ) == "~/Library/Logs"
        )
    }
}
