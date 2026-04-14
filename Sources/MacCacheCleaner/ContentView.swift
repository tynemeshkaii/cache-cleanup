import AppKit
import SwiftUI

private enum AppSection: String, CaseIterable, Identifiable {
    case overview
    case cleanup
    case states
    case settings

    var id: String { rawValue }

    var title: String {
        switch self {
        case .overview:
            return "Обзор"
        case .cleanup:
            return "Очистка"
        case .states:
            return "История"
        case .settings:
            return "Настройки"
        }
    }

    var symbol: String {
        switch self {
        case .overview:
            return "square.grid.2x2.fill"
        case .cleanup:
            return "trash.fill"
        case .states:
            return "clock.arrow.circlepath"
        case .settings:
            return "gearshape.fill"
        }
    }

    var headerTitle: String {
        switch self {
        case .overview:
            return "Обзор системы"
        case .cleanup:
            return "Анализ категорий"
        case .states:
            return "История"
        case .settings:
            return "Настройки"
        }
    }
}

struct ContentView: View {
    @StateObject private var viewModel = CleanerViewModel()

    @State private var section: AppSection = .overview
    @State private var showConfirmation = false
    @State private var createOperationReport = true

    var body: some View {
        ZStack {
            StitchTheme.background
                .ignoresSafeArea()

            HStack(spacing: 0) {
                sidebar
                Divider()
                    .background(StitchTheme.border)
                mainArea
            }

            if showConfirmation {
                confirmationOverlay
                    .transition(.scale(scale: 0.97).combined(with: .opacity))
                    .zIndex(1)
            }
        }
        .animation(.spring(response: 0.3, dampingFraction: 0.85), value: showConfirmation)
        .task {
            viewModel.scan()
        }
    }

    private var sidebar: some View {
        VStack(spacing: 0) {
            HStack(spacing: 10) {
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(StitchTheme.primary)
                    .frame(width: 40, height: 40)
                    .overlay {
                        Image(systemName: "sparkles")
                            .font(.system(size: 18, weight: .bold))
                            .foregroundStyle(.white)
                    }

                VStack(alignment: .leading, spacing: 1) {
                    Text("Cleaner")
                        .font(.system(size: 16, weight: .bold))
                    Text("Версия \(Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? AppMetadata.marketingVersion)")
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(StitchTheme.textSecondary)
                }

                Spacer()
            }
            .padding(.horizontal, 16)
            .padding(.top, 18)
            .padding(.bottom, 16)

            VStack(spacing: 6) {
                ForEach(AppSection.allCases) { item in
                    Button {
                        withAnimation(.easeInOut(duration: 0.18)) {
                            section = item
                        }
                    } label: {
                        HStack(spacing: 10) {
                            Image(systemName: item.symbol)
                                .font(.system(size: 14, weight: .semibold))
                                .frame(width: 16)
                            Text(item.title)
                                .font(.system(size: 14, weight: section == item ? .bold : .medium))
                            Spacer()
                        }
                        .padding(.horizontal, 12)
                        .padding(.vertical, 10)
                        .foregroundStyle(section == item ? .white : Color(hex: 0x475569))
                        .background {
                            RoundedRectangle(cornerRadius: 10, style: .continuous)
                                .fill(section == item ? StitchTheme.primary : .clear)
                                .shadow(color: StitchTheme.primary.opacity(section == item ? 0.25 : 0), radius: 6, x: 0, y: 2)
                        }
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 10)

            Spacer()

            HStack(spacing: 10) {
                Circle()
                    .fill(StitchTheme.primary.opacity(0.12))
                    .frame(width: 30, height: 30)
                    .overlay {
                        Text(String(ProcessInfo.processInfo.userName.prefix(1)).uppercased())
                            .font(.system(size: 13, weight: .bold))
                            .foregroundStyle(StitchTheme.primary)
                    }

                VStack(alignment: .leading, spacing: 1) {
                    Text(ProcessInfo.processInfo.userName)
                        .font(.system(size: 12, weight: .bold))
                        .foregroundStyle(StitchTheme.textPrimary)
                    if let date = viewModel.lastScanDate {
                        Text(date.formatted(.relative(presentation: .named)))
                            .font(.system(size: 11, weight: .medium))
                            .foregroundStyle(StitchTheme.textSecondary)
                    } else {
                        Text("Не сканировался")
                            .font(.system(size: 11, weight: .medium))
                            .foregroundStyle(StitchTheme.textSecondary)
                    }
                }

                Spacer()
            }
            .padding(12)
            .stitchCard(cornerRadius: 10)
            .padding(12)
        }
        .frame(width: 256)
        .background(.ultraThinMaterial)
    }

    private var mainArea: some View {
        VStack(spacing: 0) {
            HStack {
                Text(section.headerTitle)
                    .font(.system(size: 20, weight: .bold))
                    .foregroundStyle(StitchTheme.textPrimary)

                Spacer()

            }
            .padding(.horizontal, 24)
            .padding(.vertical, 12)

            Divider().background(StitchTheme.border)

            ScrollView {
                VStack(spacing: 24) {
                    switch section {
                    case .overview:
                        overviewContent
                            .frame(maxWidth: 1024)
                    case .cleanup:
                        cleanupContent
                            .frame(maxWidth: 800)
                    case .states:
                        historyContent
                            .frame(maxWidth: 960)
                    case .settings:
                        settingsContent
                            .frame(maxWidth: 800)
                    }
                }
                .frame(maxWidth: .infinity)
                .padding(.horizontal, 24)
                .padding(.vertical, 20)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var overviewContent: some View {
        VStack(spacing: 24) {
            HStack(spacing: 32) {
                DiskRingView(progress: viewModel.diskUsageRatio)
                    .frame(width: 192, height: 192)

                VStack(alignment: .leading, spacing: 12) {
                    Text(Host.current().localizedName ?? "Mac")
                        .font(.system(size: 24, weight: .bold))
                        .foregroundStyle(StitchTheme.textPrimary)

                    Text("\(ByteFormatter.string(viewModel.freeDiskBytes)) свободно из \(ByteFormatter.string(viewModel.totalDiskBytes)). Система работает стабильно, но есть файлы для очистки.")
                        .font(.system(size: 16, weight: .medium))
                        .foregroundStyle(StitchTheme.textSecondary)
                        .lineLimit(3)

                    HStack(spacing: 10) {
                        smallInfoChip(
                            title: "Ожидаемая очистка",
                            value: ByteFormatter.string(viewModel.selectedBytes),
                            foreground: StitchTheme.primary,
                            background: StitchTheme.primary.opacity(0.08)
                        )

                        smallInfoChip(
                            title: "Здоровье диска",
                            value: diskHealthLabel,
                            foreground: diskHealthColor,
                            background: diskHealthBackground
                        )
                    }

                    if viewModel.isScanning {
                        HStack(spacing: 8) {
                            ProgressView()
                                .scaleEffect(0.75)
                                .tint(StitchTheme.primary)
                            Text("Сканирование... \(Int(viewModel.scanProgress * 100))%")
                                .font(.system(size: 14, weight: .semibold))
                                .foregroundStyle(StitchTheme.primary)
                        }
                    } else {
                        Button {
                            viewModel.scan()
                        } label: {
                            Label("Начать сканирование", systemImage: "magnifyingglass")
                        }
                        .buttonStyle(StitchPrimaryButtonStyle())
                        .disabled(viewModel.isCleaning)
                        .keyboardShortcut("r", modifiers: .command)
                    }
                }

                Spacer(minLength: 0)
            }
            .padding(32)
            .stitchCard(cornerRadius: 16)

            HStack(spacing: 20) {
                overviewMetricCard(
                    title: "Приложения",
                    subtitle: "Кэш и временные файлы программ",
                    tint: .orange,
                    symbol: "square.grid.3x3.fill",
                    bytes: viewModel.bytes(for: [.userCaches, .containerCaches])
                )

                overviewMetricCard(
                    title: "Браузеры и пакеты",
                    subtitle: "Браузерные кэши и пакетные менеджеры",
                    tint: .purple,
                    symbol: "globe",
                    bytes: viewModel.bytes(for: [.browserCaches, .packageManagerCaches, .trash])
                )

                overviewMetricCard(
                    title: "Система",
                    subtitle: "Логи, артефакты разработчика",
                    tint: .blue,
                    symbol: "folder.badge.gearshape",
                    bytes: viewModel.bytes(for: [.developerArtifacts, .logFiles])
                )
            }

            recommendationsPanel
        }
    }

    private func smallInfoChip(title: String, value: String, foreground: Color, background: Color) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(title.uppercased())
                .font(.system(size: 10, weight: .bold))
                .foregroundStyle(StitchTheme.textSecondary)
            Text(value)
                .font(.system(size: 18, weight: .bold))
                .foregroundStyle(foreground)
                .contentTransition(.numericText())
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .background {
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(background)
                .overlay(
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .stroke(StitchTheme.border.opacity(0.8), lineWidth: 1)
                )
        }
    }

    private func overviewMetricCard(title: String, subtitle: String, tint: Color, symbol: String, bytes: Int64) -> some View {
        let ratio = viewModel.totalBytes == 0 ? 0 : min(max(Double(bytes) / Double(max(1, viewModel.totalBytes)), 0), 1)

        return VStack(alignment: .leading, spacing: 10) {
            HStack {
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(tint.opacity(0.16))
                    .frame(width: 40, height: 40)
                    .overlay {
                        Image(systemName: symbol)
                            .font(.system(size: 16, weight: .semibold))
                            .foregroundStyle(tint)
                    }

                Spacer()

                Text(ByteFormatter.string(bytes))
                    .font(.system(size: 12, weight: .bold))
                    .foregroundStyle(StitchTheme.textSecondary)
            }

            Text(title)
                .font(.system(size: 16, weight: .bold))
                .foregroundStyle(StitchTheme.textPrimary)

            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                        .fill(Color(hex: 0xE2E8F0))
                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                        .fill(tint)
                        .frame(width: max(6, CGFloat(ratio) * geo.size.width))
                }
            }
            .frame(height: 6)

            Text(subtitle)
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(StitchTheme.textSecondary)
                .lineLimit(2)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(20)
        .stitchCard(cornerRadius: 16)
    }

    private var recommendationsPanel: some View {
        VStack(spacing: 0) {
            HStack {
                Text("Последние рекомендации")
                    .font(.system(size: 16, weight: .bold))

                Spacer()

                Button("Все рекомендации") {
                    section = .cleanup
                }
                .buttonStyle(.plain)
                .font(.system(size: 12, weight: .bold))
                .foregroundStyle(StitchTheme.primary)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 12)
            .background(Color.white.opacity(0.55))

            Divider().background(StitchTheme.border)

            if viewModel.topRecommendations.isEmpty {
                Text("После сканирования здесь появятся рекомендации.")
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(StitchTheme.textSecondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(16)
            } else {
                ForEach(Array(viewModel.topRecommendations.enumerated()), id: \.offset) { index, item in
                    if index > 0 {
                        Divider().background(StitchTheme.border.opacity(0.8))
                    }

                    HStack(spacing: 10) {
                        RoundedRectangle(cornerRadius: 6, style: .continuous)
                            .fill(item.category.color.opacity(0.1))
                            .frame(width: 28, height: 28)
                            .overlay {
                                Image(systemName: item.category.symbolName)
                                    .font(.system(size: 12, weight: .semibold))
                                    .foregroundStyle(item.category.color)
                            }

                        Text(item.category.recommendationTitle)
                            .font(.system(size: 14, weight: .medium))
                            .foregroundStyle(StitchTheme.textPrimary)

                        Spacer()

                        Text(ByteFormatter.string(item.sizeBytes))
                            .font(.system(size: 14, weight: .bold))
                            .foregroundStyle(Color(hex: 0x475569))
                    }
                    .padding(.horizontal, 16)
                    .padding(.vertical, 12)
                }
            }
        }
        .stitchCard(cornerRadius: 16)
    }

    private var cleanupContent: some View {
        VStack(spacing: 16) {
            HStack {
                Text("СИСТЕМНЫЕ ОБЛАСТИ")
                    .font(.system(size: 12, weight: .bold))
                    .foregroundStyle(StitchTheme.textSecondary)
                Spacer()
                Button(viewModel.isAllSelected ? "Снять выбор" : "Выбрать всё") {
                    viewModel.selectAll(!viewModel.isAllSelected)
                }
                .buttonStyle(.plain)
                .font(.system(size: 14, weight: .medium))
                .foregroundStyle(StitchTheme.primary)
            }
            .padding(.horizontal, 4)

            VStack(spacing: 0) {
                ForEach($viewModel.categories) { $entry in
                    AnalysisRow(entry: $entry, isBusy: viewModel.isScanning || viewModel.isCleaning)
                    if entry.id != viewModel.categories.last?.id {
                        Divider().background(StitchTheme.border.opacity(0.75))
                    }
                }
            }
            .stitchCard(cornerRadius: 12)

            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Будет удалено:")
                        .font(.system(size: 14, weight: .medium))
                        .foregroundStyle(StitchTheme.textSecondary)
                    Text(ByteFormatter.string(viewModel.selectedBytes))
                        .font(.system(size: 24, weight: .black))
                        .foregroundStyle(StitchTheme.textPrimary)
                        .contentTransition(.numericText())
                }

                Spacer()

                HStack(spacing: 10) {
                    Button("Назад") {
                        withAnimation(.easeInOut(duration: 0.18)) {
                            section = .overview
                        }
                    }
                    .buttonStyle(StitchSecondaryButtonStyle())

                    Button {
                        showConfirmation = true
                    } label: {
                        Label("Очистить", systemImage: "wand.and.stars")
                    }
                    .buttonStyle(StitchPrimaryButtonStyle())
                    .disabled(viewModel.selectedBytes <= 0 || viewModel.isCleaning || viewModel.isScanning)
                }
            }
            .padding(16)
            .stitchCard(cornerRadius: 12)

            VStack(spacing: 8) {
                GeometryReader { geo in
                    ZStack(alignment: .leading) {
                        RoundedRectangle(cornerRadius: 6, style: .continuous)
                            .fill(Color(hex: 0xE2E8F0))
                        RoundedRectangle(cornerRadius: 6, style: .continuous)
                            .fill(StitchTheme.primary)
                            .frame(width: max(6, CGFloat(viewModel.diskUsageRatio) * geo.size.width))
                    }
                }
                .frame(height: 6)

                HStack {
                    Text("ЗАНЯТО: \(ByteFormatter.string(viewModel.usedDiskBytes))")
                    Spacer()
                    Text("СВОБОДНО: \(ByteFormatter.string(viewModel.freeDiskBytes))")
                }
                .font(.system(size: 11, weight: .bold))
                .foregroundStyle(StitchTheme.textSecondary)
            }

            if !viewModel.warnings.isEmpty {
                VStack(alignment: .leading, spacing: 6) {
                    HStack(spacing: 6) {
                        Image(systemName: "exclamationmark.triangle.fill")
                            .foregroundStyle(Color.red)
                            .font(.system(size: 13, weight: .bold))
                        Text(viewModel.warnings.count == 1
                             ? "Предупреждение"
                             : "Предупреждения (\(viewModel.warnings.count))")
                            .font(.system(size: 12, weight: .bold))
                            .foregroundStyle(Color(hex: 0x991B1B))
                    }
                    ForEach(viewModel.warnings, id: \.self) { warning in
                        Text("• \(warning)")
                            .font(.system(size: 12, weight: .medium))
                            .foregroundStyle(Color(hex: 0xB91C1C))
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                }
                .padding(12)
                .background(
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .fill(Color.red.opacity(0.08))
                        .overlay(
                            RoundedRectangle(cornerRadius: 10, style: .continuous)
                                .stroke(Color.red.opacity(0.18), lineWidth: 1)
                        )
                )
            }
        }
    }

    private var historyContent: some View {
        VStack(spacing: 20) {
            HStack(spacing: 16) {
                historyStatCard(
                    title: "Последнее сканирование",
                    icon: "magnifyingglass",
                    iconColor: StitchTheme.primary,
                    primary: viewModel.lastScanDate.map {
                        $0.formatted(date: .abbreviated, time: .shortened)
                    } ?? "—",
                    secondary: viewModel.lastScanDate != nil
                        ? "Найдено: \(ByteFormatter.string(viewModel.totalBytes))"
                        : "Запустите сканирование на главном экране"
                )

                historyStatCard(
                    title: "Освобождено за сессию",
                    icon: "checkmark.circle.fill",
                    iconColor: Color(hex: 0x10B981),
                    primary: viewModel.lastFreedBytes > 0
                        ? ByteFormatter.string(viewModel.lastFreedBytes)
                        : "—",
                    secondary: viewModel.lastFreedBytes > 0
                        ? "На последней сессии очистки"
                        : "Очистка ещё не выполнялась"
                )
            }

            VStack(spacing: 0) {
                HStack {
                    Text("Разбивка по категориям")
                        .font(.system(size: 15, weight: .bold))
                        .foregroundStyle(StitchTheme.textPrimary)
                    Spacer()
                    if viewModel.lastScanDate == nil {
                        Text("Требуется сканирование")
                            .font(.system(size: 12, weight: .medium))
                            .foregroundStyle(StitchTheme.textSecondary)
                    }
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 12)

                Divider().background(StitchTheme.border)

                let sorted = viewModel.categories.sorted { $0.sizeBytes > $1.sizeBytes }
                let maxBytes = sorted.first?.sizeBytes ?? 1

                ForEach(Array(sorted.enumerated()), id: \.element.category) { index, entry in
                    VStack(spacing: 6) {
                        HStack(spacing: 12) {
                            RoundedRectangle(cornerRadius: 6, style: .continuous)
                                .fill(entry.category.color.opacity(0.12))
                                .frame(width: 28, height: 28)
                                .overlay {
                                    Image(systemName: entry.category.symbolName)
                                        .font(.system(size: 12, weight: .semibold))
                                        .foregroundStyle(entry.category.color)
                                }

                            Text(entry.category.title)
                                .font(.system(size: 13, weight: .medium))
                                .foregroundStyle(StitchTheme.textPrimary)

                            Spacer()

                            Text(ByteFormatter.string(entry.sizeBytes))
                                .font(.system(size: 13, weight: .bold))
                                .foregroundStyle(entry.sizeBytes > 0
                                    ? StitchTheme.textPrimary
                                    : StitchTheme.textSecondary)
                                .frame(minWidth: 60, alignment: .trailing)
                        }

                        if entry.sizeBytes > 0 {
                            GeometryReader { geo in
                                ZStack(alignment: .leading) {
                                    RoundedRectangle(cornerRadius: 3, style: .continuous)
                                        .fill(Color(hex: 0xE2E8F0))
                                    RoundedRectangle(cornerRadius: 3, style: .continuous)
                                        .fill(entry.category.color.opacity(0.65))
                                        .frame(width: max(4, CGFloat(entry.sizeBytes) / CGFloat(max(1, maxBytes)) * geo.size.width))
                                }
                            }
                            .frame(height: 6)
                        }
                    }
                    .padding(.horizontal, 16)
                    .padding(.vertical, 10)

                    if index < sorted.count - 1 {
                        Divider().background(StitchTheme.border.opacity(0.6))
                    }
                }
            }
            .stitchCard(cornerRadius: 12)
        }
    }

    private func historyStatCard(title: String, icon: String, iconColor: Color, primary: String, secondary: String) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                Image(systemName: icon)
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(iconColor)
                Text(title)
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(StitchTheme.textSecondary)
            }

            Text(primary)
                .font(.system(size: 20, weight: .bold))
                .foregroundStyle(StitchTheme.textPrimary)

            Text(secondary)
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(StitchTheme.textSecondary)
                .lineLimit(2)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(16)
        .stitchCard(cornerRadius: 12)
    }

    private var settingsContent: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("Параметры")
                .font(.system(size: 24, weight: .bold))
                .foregroundStyle(StitchTheme.textPrimary)
            Text("Раздел подготовлен под дальнейшую интеграцию настроек расписания, исключений и уведомлений.")
                .font(.system(size: 14, weight: .medium))
                .foregroundStyle(StitchTheme.textSecondary)

            Divider().background(StitchTheme.border)

            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Полный доступ к диску")
                        .font(.system(size: 14, weight: .bold))
                        .foregroundStyle(StitchTheme.textPrimary)
                    Text("Требуется для очистки системных логов и кэша контейнеров.")
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(StitchTheme.textSecondary)
                }
                Spacer()
                Button("Открыть настройки") {
                    openFullDiskAccess()
                }
                .buttonStyle(StitchSecondaryButtonStyle())
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(20)
        .stitchCard(cornerRadius: 12)
    }

    private var confirmationOverlay: some View {
        ZStack {
            Color.black.opacity(0.45)
                .ignoresSafeArea()
                .onTapGesture {
                    if !viewModel.isCleaning {
                        showConfirmation = false
                    }
                }

            VStack(spacing: 0) {
                HStack {
                    HStack(spacing: 8) {
                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .fill(StitchTheme.primary.opacity(0.1))
                            .frame(width: 28, height: 28)
                            .overlay {
                                Image(systemName: "trash.fill")
                                    .font(.system(size: 13, weight: .bold))
                                    .foregroundStyle(StitchTheme.primary)
                            }
                        Text("Очистка кэша")
                            .font(.system(size: 15, weight: .semibold))
                            .foregroundStyle(StitchTheme.textPrimary)
                    }

                    Spacer()

                    Button {
                        if !viewModel.isCleaning {
                            showConfirmation = false
                        }
                    } label: {
                        Image(systemName: "xmark")
                            .font(.system(size: 13, weight: .bold))
                            .foregroundStyle(StitchTheme.textSecondary)
                    }
                    .buttonStyle(.plain)
                    .frame(width: 44, height: 44)
                    .contentShape(Rectangle())
                }
                .padding(.horizontal, 20)
                .padding(.vertical, 14)

                Divider().background(StitchTheme.border.opacity(0.8))

                VStack(spacing: 14) {
                    ZStack(alignment: .bottomTrailing) {
                        RoundedRectangle(cornerRadius: 14, style: .continuous)
                            .fill(LinearGradient(colors: [Color(hex: 0xF1F5F9), Color(hex: 0xF8FAFC)], startPoint: .topLeading, endPoint: .bottomTrailing))
                            .frame(width: 80, height: 80)
                            .overlay(
                                RoundedRectangle(cornerRadius: 14, style: .continuous)
                                    .stroke(StitchTheme.border, lineWidth: 1)
                            )
                            .overlay {
                                Image(systemName: "folder.fill.badge.minus")
                                    .font(.system(size: 32, weight: .semibold))
                                    .foregroundStyle(Color(hex: 0x94A3B8))
                            }

                        Circle()
                            .fill(StitchTheme.dangerBottom)
                            .frame(width: 22, height: 22)
                            .overlay {
                                Image(systemName: "exclamationmark")
                                    .font(.system(size: 12, weight: .black))
                                    .foregroundStyle(.white)
                            }
                            .offset(x: 3, y: 3)
                    }

                    Text("Вы уверены?")
                        .font(.system(size: 32, weight: .bold))
                        .foregroundStyle(StitchTheme.textPrimary)

                    Text("Вы собираетесь безвозвратно удалить файлы кэша системы. Это действие может ускорить работу, но некоторые данные будут загружаться дольше.")
                        .font(.system(size: 14, weight: .medium))
                        .foregroundStyle(StitchTheme.textSecondary)
                        .multilineTextAlignment(.center)
                        .frame(maxWidth: 340)

                    HStack(alignment: .top, spacing: 10) {
                        Image(systemName: "exclamationmark.triangle.fill")
                            .foregroundStyle(StitchTheme.dangerBottom)
                            .font(.system(size: 17, weight: .bold))
                            .padding(.top, 1)

                        VStack(alignment: .leading, spacing: 3) {
                            Text("Внимание: Риск потери данных")
                                .font(.system(size: 14, weight: .bold))
                                .foregroundStyle(Color(hex: 0x991B1B))
                            Text("Некоторые приложения могут сбросить временные настройки или потребовать повторной авторизации.")
                                .font(.system(size: 12, weight: .medium))
                                .foregroundStyle(Color(hex: 0xB91C1C).opacity(0.85))
                        }
                    }
                    .padding(12)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background {
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .fill(Color.red.opacity(0.08))
                            .overlay(
                                RoundedRectangle(cornerRadius: 10, style: .continuous)
                                    .stroke(Color.red.opacity(0.15), lineWidth: 1)
                            )
                    }

                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Создать отчёт операции")
                                .font(.system(size: 12, weight: .bold))
                            Text("Сохраняет JSON-сводку перед очисткой")
                                .font(.system(size: 10, weight: .medium))
                                .foregroundStyle(StitchTheme.textSecondary)
                        }

                        Spacer()

                        Toggle("", isOn: $createOperationReport)
                            .labelsHidden()
                            .toggleStyle(.switch)
                            .tint(StitchTheme.primary)
                    }
                    .padding(12)
                    .background {
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .fill(Color.white.opacity(0.6))
                            .overlay(
                                RoundedRectangle(cornerRadius: 10, style: .continuous)
                                    .stroke(StitchTheme.border, lineWidth: 1)
                            )
                    }

                    Button("Подтвердить и удалить") {
                        showConfirmation = false
                        viewModel.cleanSelected(createOperationReport: createOperationReport)
                    }
                    .buttonStyle(StitchDestructiveButtonStyle())
                    .disabled(viewModel.selectedBytes <= 0 || viewModel.isCleaning)

                    Button("Отмена") {
                        showConfirmation = false
                    }
                    .buttonStyle(.plain)
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(StitchTheme.textSecondary)
                    .keyboardShortcut(.escape, modifiers: [])
                }
                .padding(.horizontal, 20)
                .padding(.top, 20)
                .padding(.bottom, 18)
            }
            .frame(width: 480)
            .matteCard(cornerRadius: 12)
        }
    }

    private var diskHealthLabel: String {
        switch viewModel.diskUsageRatio {
        case ..<0.7:
            return "Хорошее"
        case ..<0.86:
            return "Нормальное"
        default:
            return "Требует очистки"
        }
    }

    private var diskHealthColor: Color {
        switch viewModel.diskUsageRatio {
        case ..<0.7:
            return Color(hex: 0x10B981)
        case ..<0.86:
            return Color(hex: 0xF59E0B)
        default:
            return StitchTheme.dangerBottom
        }
    }

    private var diskHealthBackground: Color {
        switch viewModel.diskUsageRatio {
        case ..<0.7:  return Color(hex: 0x10B981).opacity(0.08)
        case ..<0.86: return Color(hex: 0xF59E0B).opacity(0.08)
        default:      return StitchTheme.dangerBottom.opacity(0.08)
        }
    }

    private func openFullDiskAccess() {
        guard let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_AllFiles") else {
            return
        }
        NSWorkspace.shared.open(url)
    }
}

private struct DiskRingView: View {
    let progress: Double

    var body: some View {
        ZStack {
            Circle()
                .stroke(Color(hex: 0xE2E8F0), lineWidth: 12)

            Circle()
                .trim(from: 0, to: max(0.02, progress))
                .stroke(StitchTheme.primary, style: StrokeStyle(lineWidth: 12, lineCap: .round))
                .rotationEffect(.degrees(-90))

            VStack(spacing: 1) {
                Text("\(Int(progress * 100))%")
                    .font(.system(size: 30, weight: .bold))
                    .foregroundStyle(StitchTheme.textPrimary)
                    .contentTransition(.numericText())

                Text("занято")
                    .font(.system(size: 11, weight: .bold))
                    .foregroundStyle(StitchTheme.textSecondary)
                    .textCase(.uppercase)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Использование диска")
        .accessibilityValue("\(Int(progress * 100)) процентов занято")
    }
}

private struct AnalysisRow: View {
    @Binding var entry: CategoryState
    let isBusy: Bool

    var body: some View {
        HStack(spacing: 12) {
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(entry.category.color.opacity(0.1))
                .frame(width: 40, height: 40)
                .overlay {
                    Image(systemName: entry.category.symbolName)
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(entry.category.color)
                }

            VStack(alignment: .leading, spacing: 1) {
                Text(entry.category.title)
                    .font(.system(size: 14, weight: .bold))
                    .foregroundStyle(StitchTheme.textPrimary)
                Text(entry.category.subtitle)
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(StitchTheme.textSecondary)
            }

            Spacer()

            Text(ByteFormatter.string(entry.sizeBytes))
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(Color(hex: 0x1E293B))
                .frame(minWidth: 90, alignment: .trailing)

            Button {
                withAnimation(.spring(response: 0.25, dampingFraction: 0.7)) {
                    entry.selected.toggle()
                }
            } label: {
                ZStack(alignment: entry.selected ? .trailing : .leading) {
                    Capsule()
                        .fill(entry.selected ? StitchTheme.primary : Color(hex: 0xCBD5E1))
                        .frame(width: 44, height: 24)

                    Circle()
                        .fill(LinearGradient(colors: [.white, Color(hex: 0xF1F5F9)], startPoint: .top, endPoint: .bottom))
                        .frame(width: 20, height: 20)
                        .padding(.horizontal, 2)
                        .shadow(color: .black.opacity(0.2), radius: 1, x: 0, y: 1)
                }
            }
            .buttonStyle(.plain)
            .disabled(isBusy)
            .animation(.spring(response: 0.25, dampingFraction: 0.7), value: entry.selected)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 12)
    }
}
