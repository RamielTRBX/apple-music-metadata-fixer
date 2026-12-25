import AppKit
import SwiftUI

// MARK: - Navigation & Filter Models

private enum MD3Destination: String, CaseIterable, Identifiable {
    case overview
    case review
    case attention
    case kept
    case history

    var id: String { rawValue }

    var title: String {
        switch self {
        case .overview: return "总览"
        case .review: return "核对"
        case .attention: return "待处理"
        case .kept: return "已正确"
        case .history: return "历史"
        }
    }

    var icon: String {
        switch self {
        case .overview: return "square.grid.2x2"
        case .review: return "checkmark.circle"
        case .attention: return "exclamationmark.circle"
        case .kept: return "music.note.list"
        case .history: return "clock.arrow.circlepath"
        }
    }

    var selectedIcon: String {
        switch self {
        case .overview: return "square.grid.2x2.fill"
        case .review: return "checkmark.circle.fill"
        case .attention: return "exclamationmark.circle.fill"
        case .kept: return "music.note.list"
        case .history: return "clock.arrow.circlepath"
        }
    }
}

private enum ReviewFilter: String, CaseIterable, Identifiable {
    case all = "全部"
    case staged = "待确认"
    case applied = "已写入"

    var id: String { rawValue }
}

private enum HistoryFilter: String, CaseIterable, Identifiable {
    case all = "全部"
    case modified = "已修订"
    case ignored = "已忽略"

    var id: String { rawValue }
}

private enum AppearancePreference: String, CaseIterable {
    case system = "跟随系统"
    case light = "浅色"
    case dark = "深色"

    var colorScheme: ColorScheme? {
        switch self {
        case .system: return nil
        case .light: return .light
        case .dark: return .dark
        }
    }

    var icon: String {
        switch self {
        case .system: return "circle.lefthalf.filled"
        case .light: return "sun.max"
        case .dark: return "moon"
        }
    }

    var next: AppearancePreference {
        switch self {
        case .system: return .light
        case .light: return .dark
        case .dark: return .system
        }
    }
}

private struct EditingTarget: Identifiable {
    let track: TrackSnapshot
    let initialTitle: String
    let initialAlbum: String
    let initialArtist: String
    let initialAlbumArtist: String
    let isStagedPreview: Bool

    var id: String { "\(track.persistentID)-\(isStagedPreview)" }

    init(track: TrackSnapshot) {
        self.track = track
        self.initialTitle = track.name
        self.initialAlbum = track.album
        self.initialArtist = track.artist
        self.initialAlbumArtist = track.albumArtist
        self.isStagedPreview = false
    }

    init(staged: StagedChange) {
        self.track = staged.track
        self.initialTitle = staged.display.newTitle
        self.initialAlbum = staged.display.newAlbum
        self.initialArtist = staged.display.newArtist
        self.initialAlbumArtist = staged.update.albumArtist ?? staged.track.albumArtist
        self.isStagedPreview = true
    }
}

private func formatTrackDuration(_ seconds: Double) -> String {
    guard seconds.isFinite, seconds > 0 else { return "--:--" }
    let total = Int(seconds.rounded())
    return String(format: "%d:%02d", total / 60, total % 60)
}

// MARK: - Main ContentView

struct ContentView: View {
    @Environment(\.colorScheme) private var systemColorScheme
    @StateObject private var model = AppModel()

    @State private var destination: MD3Destination = .overview
    @State private var isRailExpanded = true
    @State private var appearance: AppearancePreference = .system

    @State private var filterText = ""
    @State private var reviewFilter: ReviewFilter = .all
    @State private var historyFilter: HistoryFilter = .all

    @State private var editingTarget: EditingTarget?
    @State private var showAlbumPicker = false
    @State private var isDropTargeted = false
    @State private var selectedTrackIDs: Set<String> = []
    @State private var snackbarMessage: String? = nil

    @Namespace private var railIndicatorNamespace

    private var colors: MD3ColorScheme {
        MD3ColorScheme.resolve(for: appearance.colorScheme ?? systemColorScheme)
    }

    private var filteredStagedChanges: [StagedChange] {
        let q = filterText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !q.isEmpty else { return model.stagedChanges }
        return model.stagedChanges.filter {
            matchesQuery(q, fields: [
                $0.display.oldTitle, $0.display.newTitle,
                $0.display.oldAlbum, $0.display.newAlbum,
                $0.display.oldArtist, $0.display.newArtist,
                $0.storefrontLabel
            ])
        }
    }

    private var filteredAppliedChanges: [DisplayChange] {
        let q = filterText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !q.isEmpty else { return model.changes }
        return model.changes.filter {
            matchesQuery(q, fields: [
                $0.oldTitle, $0.newTitle,
                $0.oldAlbum, $0.newAlbum,
                $0.oldArtist, $0.newArtist,
                $0.storefrontLabel ?? ""
            ])
        }
    }

    private var filteredHistory: [ManualResolutionRecord] {
        let base: [ManualResolutionRecord] = switch historyFilter {
        case .all: model.history
        case .modified: model.history.filter(\.hasMetadataChange)
        case .ignored: model.history.filter { !$0.hasMetadataChange }
        }
        let q = filterText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !q.isEmpty else { return base }
        return base.filter {
            matchesQuery(q, fields: [
                $0.oldTitle, $0.newTitle,
                $0.oldAlbum, $0.newAlbum,
                $0.oldArtist, $0.newArtist,
                $0.action
            ])
        }
    }

    var body: some View {
        ZStack {
            // Native macOS Gaussian blur window backdrop + M3 tonal glass tint
            ZStack {
                MD3WindowBlurConfigurator()
                MD3VisualEffectBlur(material: .hudWindow, blendingMode: .behindWindow)
                colors.surfaceContainer.opacity(colors.isDark ? 0.44 : 0.48)
            }
            .ignoresSafeArea()

            HStack(spacing: 0) {
                navigationRail
                    .frame(width: isRailExpanded ? 206 : 82)

                mainContentPane
                    .padding(.top, 10)
                    .padding(.trailing, 10)
                    .padding(.bottom, 10)
            }
            .animation(MD3Motion.expressiveDefaultSpatial, value: isRailExpanded)

            if isDropTargeted {
                dropTargetScrim
                    .transition(.opacity)
            }
        }
        .preferredColorScheme(appearance.colorScheme)
        .animation(MD3Motion.defaultEffects, value: isDropTargeted)
        .dropDestination(for: URL.self) { urls, _ in
            guard !urls.isEmpty, !model.isRunning else { return false }
            model.handleDroppedURLs(urls)
            return true
        } isTargeted: { targeted in
            isDropTargeted = targeted && !model.isRunning
        }
        .task {
            DispatchQueue.main.async {
                NSApp.keyWindow?.makeFirstResponder(nil)
            }
            await model.startIfNeeded()
        }
        .onChange(of: model.isRunning) { oldRunning, newRunning in
            guard oldRunning && !newRunning else { return }
            withAnimation(MD3Motion.expressiveDefaultSpatial) {
                if !model.stagedChanges.isEmpty || !model.changes.isEmpty {
                    destination = .review
                } else if !model.attentionTracks.isEmpty {
                    destination = .attention
                }
            }
        }
        .onChange(of: destination) { _, _ in
            selectedTrackIDs.removeAll()
        }
        .onChange(of: model.stagedChanges.count) { oldCount, newCount in
            if oldCount == 0 && newCount > 0 {
                withAnimation(MD3Motion.expressiveDefaultSpatial) {
                    destination = .review
                }
            }
        }
        .onChange(of: model.status) { _, newStatus in
            if !model.isRunning && (newStatus.contains("已撤销") || newStatus.contains("已将") || newStatus.contains("已还原") || newStatus.contains("已忽略") || newStatus.contains("已批量")) {
                showSnackbar(newStatus)
            }
        }
        .sheet(item: $editingTarget) { target in
            TrackResolutionSheet(model: model, target: target, colors: colors)
                .preferredColorScheme(appearance.colorScheme)
        }
        .sheet(isPresented: $showAlbumPicker) {
            AlbumPickerSheet(model: model, colors: colors)
                .preferredColorScheme(appearance.colorScheme)
        }
        .background { keyboardShortcutBindings }
    }

    // MARK: - Keyboard Shortcuts

    private var keyboardShortcutBindings: some View {
        Group {
            Button("") { showAlbumPicker = true }.keyboardShortcut("k", modifiers: .command)
            Button("") {
                if model.isRunning { model.cancelScan() } else { model.startScan(scope: .incremental) }
            }.keyboardShortcut("r", modifiers: .command)
            Button("") {
                if model.canUndo && !model.isRunning { Task { await model.undoLastRun() } }
            }.keyboardShortcut("z", modifiers: [.command, .shift])
            Button("") { destination = .overview }.keyboardShortcut("1", modifiers: .command)
            Button("") { destination = .review }.keyboardShortcut("2", modifiers: .command)
            Button("") { destination = .attention }.keyboardShortcut("3", modifiers: .command)
            Button("") { destination = .kept }.keyboardShortcut("4", modifiers: .command)
            Button("") { destination = .history }.keyboardShortcut("5", modifiers: .command)
            Button("") {
                if !selectedTrackIDs.isEmpty { selectedTrackIDs.removeAll() }
                else if !filterText.isEmpty { filterText = "" }
                else if snackbarMessage != nil { snackbarMessage = nil }
            }.keyboardShortcut(.escape, modifiers: [])
        }
        .opacity(0)
        .frame(width: 0, height: 0)
    }

    // MARK: - 1. Expandable Navigation Rail

    private var navigationRail: some View {
        VStack(alignment: isRailExpanded ? .leading : .center, spacing: 0) {
            HStack(spacing: 8) {
                MD3IconButton(
                    systemName: isRailExpanded ? "sidebar.left" : "line.3.horizontal",
                    variant: .standard,
                    colors: colors,
                    helpText: isRailExpanded ? "收起导航栏" : "展开导航栏"
                ) {
                    withAnimation(MD3Motion.expressiveDefaultSpatial) { isRailExpanded.toggle() }
                }

                if isRailExpanded {
                    Text("音乐订正")
                        .font(MD3Type.titleSmall)
                        .foregroundStyle(colors.onSurface)
                        .lineLimit(1)
                        .transition(.opacity)
                    Spacer(minLength: 0)
                }
            }
            .padding(.top, 36)
            .padding(.horizontal, isRailExpanded ? 14 : 0)
            .padding(.bottom, 12)

            VStack(spacing: 5) {
                ForEach(MD3Destination.allCases) { item in
                    railDestinationItem(item)
                }
            }
            .padding(.horizontal, isRailExpanded ? 12 : 8)

            Spacer(minLength: 16)

            // Bottom Rail Control: Appearance Switcher Only
            Group {
                if isRailExpanded {
                    Button {
                        withAnimation(MD3Motion.defaultEffects) { appearance = appearance.next }
                    } label: {
                        HStack(spacing: 9) {
                            Image(systemName: appearance.icon)
                                .font(.system(size: 13.5, weight: .medium))
                                .frame(width: 18)
                            Text(appearance.rawValue)
                                .font(MD3Type.labelMedium)
                            Spacer()
                        }
                        .foregroundStyle(colors.onSurfaceVariant)
                        .padding(.horizontal, 12)
                        .frame(height: 36)
                        .background(colors.surfaceContainerHigh.opacity(colors.isDark ? 0.42 : 0.52), in: Capsule())
                        .overlay {
                            Capsule().strokeBorder(
                                colors.isDark ? Color.white.opacity(0.08) : Color.white.opacity(0.6),
                                lineWidth: 0.6
                            )
                        }
                        .contentShape(Capsule())
                    }
                    .buttonStyle(.plain)
                    .help("切换浅色 / 深色 / 跟随系统")
                } else {
                    MD3IconButton(
                        systemName: appearance.icon,
                        variant: .standard,
                        colors: colors,
                        helpText: "外观：\(appearance.rawValue)"
                    ) {
                        withAnimation(MD3Motion.defaultEffects) { appearance = appearance.next }
                    }
                }
            }
            .padding(.horizontal, isRailExpanded ? 14 : 0)
            .padding(.bottom, 16)
        }
    }

    private func destinationBadgeCount(_ item: MD3Destination) -> Int {
        switch item {
        case .overview: return 0
        case .review: return model.stagedChanges.isEmpty ? model.changes.count : model.stagedChanges.count
        case .attention: return model.attentionTracks.count
        case .kept: return model.likelyCorrectTracks.count
        case .history: return model.history.count
        }
    }

    private func railDestinationItem(_ item: MD3Destination) -> some View {
        let isSelected = destination == item
        let count = destinationBadgeCount(item)
        let emphasized = (item == .review && !model.stagedChanges.isEmpty) || (item == .attention && count > 0)

        return Button {
            withAnimation(MD3Motion.expressiveDefaultSpatial) { destination = item }
        } label: {
            if isRailExpanded {
                HStack(spacing: 12) {
                    Image(systemName: isSelected ? item.selectedIcon : item.icon)
                        .font(.system(size: 15, weight: isSelected ? .semibold : .regular))
                        .frame(width: 22)
                    Text(item.title)
                        .font(isSelected ? MD3Type.labelLarge : MD3Type.bodyMedium)
                        .lineLimit(1)
                    Spacer(minLength: 4)
                    if count > 0 {
                        MD3Badge(count: count, emphasized: emphasized, colors: colors)
                    }
                }
                .foregroundStyle(isSelected ? colors.onPrimaryContainer : colors.onSurfaceVariant)
                .padding(.horizontal, 16)
                .frame(height: 46)
                .background {
                    if isSelected {
                        RoundedRectangle(cornerRadius: MD3Shape.large, style: .continuous)
                            .fill(colors.primaryContainer)
                            .shadow(color: colors.shadow.opacity(0.45), radius: 8, y: 3)
                            .matchedGeometryEffect(id: "md3RailPill", in: railIndicatorNamespace)
                    }
                }
                .contentShape(RoundedRectangle(cornerRadius: MD3Shape.large, style: .continuous))
            } else {
                VStack(spacing: 4) {
                    ZStack(alignment: .topTrailing) {
                        ZStack {
                            if isSelected {
                                RoundedRectangle(cornerRadius: MD3Shape.large, style: .continuous)
                                    .fill(colors.primaryContainer)
                                    .frame(width: 56, height: 34)
                                    .shadow(color: colors.shadow.opacity(0.45), radius: 6, y: 2)
                                    .matchedGeometryEffect(id: "md3RailPill", in: railIndicatorNamespace)
                            }
                            Image(systemName: isSelected ? item.selectedIcon : item.icon)
                                .font(.system(size: 16, weight: isSelected ? .semibold : .regular))
                                .foregroundStyle(isSelected ? colors.onPrimaryContainer : colors.onSurfaceVariant)
                        }
                        .frame(width: 56, height: 34)

                        if count > 0 {
                            MD3Badge(count: count, emphasized: emphasized, colors: colors)
                                .offset(x: 4, y: -4)
                        }
                    }

                    Text(item.title)
                        .font(MD3Type.labelSmall)
                        .foregroundStyle(isSelected ? colors.onSurface : colors.onSurfaceVariant)
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 4)
                .contentShape(Rectangle())
            }
        }
        .buttonStyle(.plain)
    }

    // MARK: - 2. Main Content Pane

    private var mainContentPane: some View {
        let paneShape = RoundedRectangle(cornerRadius: MD3Shape.largeIncreased, style: .continuous)

        return ZStack(alignment: .bottom) {
            // Soft Gaussian-diffused M3 ambient light behind the frosted glass surface
            GeometryReader { geo in
                ZStack {
                    Circle()
                        .fill(colors.primary.opacity(colors.isDark ? 0.13 : 0.10))
                        .frame(width: 420, height: 420)
                        .blur(radius: 95)
                        .offset(x: geo.size.width - 240, y: -150)

                    Circle()
                        .fill(colors.tertiaryContainer.opacity(colors.isDark ? 0.18 : 0.20))
                        .frame(width: 340, height: 340)
                        .blur(radius: 95)
                        .offset(x: -110, y: geo.size.height - 170)
                }
            }
            .allowsHitTesting(false)

            VStack(spacing: 0) {
                topAppBar

                if model.isRunning && destination != .overview {
                    activeScanStrip
                        .transition(.move(edge: .top).combined(with: .opacity))
                }

                if let errorMessage = model.errorMessage {
                    errorBanner(errorMessage)
                        .padding(.horizontal, 24)
                        .padding(.top, 6)
                        .transition(.move(edge: .top).combined(with: .opacity))
                }

                Group {
                    switch destination {
                    case .overview:
                        overviewView
                    case .review:
                        reviewView
                    case .attention:
                        tracksCollectionView(
                            tracks: filterTracks(model.attentionTracks),
                            allCount: model.attentionTracks.count,
                            emptyIcon: "checkmark.seal",
                            emptyTitle: "暂无待处理曲目",
                            emptySubtitle: "未能自动确认的曲目会汇总于此"
                        )
                    case .kept:
                        tracksCollectionView(
                            tracks: filterTracks(model.likelyCorrectTracks),
                            allCount: model.likelyCorrectTracks.count,
                            emptyIcon: "music.note",
                            emptyTitle: "暂无已正确曲目",
                            emptySubtitle: "本次判定无需修改的曲目会列于此"
                        )
                    case .history:
                        historyView
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            .animation(MD3Motion.expressiveDefaultSpatial, value: model.isRunning)
            .animation(MD3Motion.expressiveFastSpatial, value: model.errorMessage != nil)

            VStack(spacing: 10) {
                if let message = snackbarMessage {
                    MD3Snackbar(
                        message: message,
                        actionLabel: model.canUndo && !model.isRunning ? "撤销" : nil,
                        action: {
                            snackbarMessage = nil
                            Task { await model.undoLastRun() }
                        },
                        onDismiss: {
                            withAnimation(MD3Motion.fastEffects) { snackbarMessage = nil }
                        },
                        colors: colors
                    )
                    .frame(maxWidth: 480)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
                }

                floatingSelectionToolbar
            }
            .padding(.horizontal, 24)
            .padding(.bottom, 18)
            .animation(MD3Motion.expressiveDefaultSpatial, value: snackbarMessage)
        }
        .background {
            MD3FrostedSurface(
                shape: paneShape,
                tint: colors.isDark ? colors.surface : colors.surfaceContainerLowest,
                tintOpacity: colors.isDark ? 0.64 : 0.72,
                material: .underWindowBackground,
                blendingMode: .behindWindow,
                borderColor: colors.isDark ? Color.white.opacity(0.11) : Color.white.opacity(0.75)
            )
        }
        .clipShape(paneShape)
    }

    // MARK: - Top App Bar

    private var topAppBar: some View {
        HStack(spacing: 14) {
            VStack(alignment: .leading, spacing: 2) {
                Text(destination.title)
                    .font(MD3Type.headlineSmall)
                    .foregroundStyle(colors.onSurface)
                if let subtitle = topBarSubtitle {
                    Text(subtitle)
                        .font(MD3Type.bodySmall)
                        .foregroundStyle(colors.onSurfaceVariant)
                        .lineLimit(1)
                }
            }

            Spacer(minLength: 8)

            MD3SearchBar(
                placeholder: destination == .overview ? "搜索专辑" : "筛选曲目、专辑或艺人",
                text: $filterText,
                trailingHint: destination == .overview ? "⌘K" : nil,
                colors: colors,
                onSubmit: {
                    if destination == .overview { showAlbumPicker = true }
                }
            )
            .frame(maxWidth: 280)

            if model.canUndo && !model.isRunning {
                Button {
                    Task { await model.undoLastRun() }
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: "arrow.uturn.backward")
                            .font(.system(size: 12, weight: .semibold))
                        Text("撤销上次")
                    }
                }
                .buttonStyle(MD3ButtonStyle(variant: .tonal, colors: colors, compact: false))
                .transition(.scale(scale: 0.9).combined(with: .opacity))
                .help("恢复上一次写入的原始信息 (⇧⌘Z)")
            }

            MD3SplitButton(
                title: model.isRunning ? "停止" : "检查新增",
                systemImage: model.isRunning ? "stop.fill" : "sparkles",
                isRunning: model.isRunning,
                colors: colors,
                menuItems: [
                    .action("选择专辑核对… (⌘K)", systemImage: "opticaldisc") {
                        showAlbumPicker = true
                    },
                    .action("核对“音乐”选中项", systemImage: "cursorarrow.click.2") {
                        model.startScan(scope: .musicSelection)
                    },
                    .divider,
                    .action("全库扫描", systemImage: "square.stack.3d.up") {
                        model.startScan(scope: .fullLibrary(includeIgnored: false))
                    },
                    .action("全库深度扫描（含已忽略）", systemImage: "magnifyingglass.circle") {
                        model.startScan(scope: .fullLibrary(includeIgnored: true))
                    },
                    .divider,
                    .action("先核对再修改", isChecked: model.requireConfirmation) {
                        model.setRequireConfirmation(!model.requireConfirmation)
                    }
                ],
                primaryAction: {
                    if model.isRunning { model.cancelScan() } else { model.startScan(scope: .incremental) }
                }
            )
        }
        .padding(.horizontal, 24)
        .padding(.top, 18)
        .padding(.bottom, 14)
    }

    private var topBarSubtitle: String? {
        if model.isRunning { return model.activeScope.metricTitle }
        switch destination {
        case .overview:
            return model.checkedCount > 0 ? "\(model.activeScope.metricTitle) · 已检查 \(model.checkedCount) 首" : nil
        case .review:
            if !model.stagedChanges.isEmpty && !model.changes.isEmpty {
                return "待确认 \(model.stagedChanges.count) 首 · 已写入 \(model.changes.count) 首"
            }
            if !model.stagedChanges.isEmpty { return "待确认 \(model.stagedChanges.count) 首" }
            if !model.changes.isEmpty { return "已写入 \(model.changes.count) 首" }
            return nil
        case .attention:
            return model.attentionTracks.isEmpty ? nil : "\(model.attentionTracks.count) 首"
        case .kept:
            return model.likelyCorrectTracks.isEmpty ? nil : "\(model.likelyCorrectTracks.count) 首"
        case .history:
            return model.history.isEmpty ? nil : "\(model.history.count) 条记录"
        }
    }

    private var activeScanStrip: some View {
        VStack(spacing: 8) {
            HStack(spacing: 10) {
                MD3LoadingIndicator(colors: colors, size: 20, contained: false)
                Text(model.status)
                    .font(MD3Type.bodyMedium)
                    .foregroundStyle(colors.onSurface)
                    .lineLimit(1)
                Spacer()
                Text("\(Int((model.progress * 100).rounded()))%")
                    .font(MD3Type.labelMedium.monospacedDigit())
                    .foregroundStyle(colors.primary)
            }
            MD3LinearProgressIndicator(progress: model.progress, isActive: model.isRunning, colors: colors)
        }
        .padding(.horizontal, 24)
        .padding(.vertical, 10)
        .background(colors.surfaceContainerLow.opacity(0.85))
    }

    private func errorBanner(_ message: String) -> some View {
        HStack(spacing: 12) {
            Image(systemName: "exclamationmark.triangle.fill")
                .font(.system(size: 14))
                .foregroundStyle(colors.onErrorContainer)
            Text(message)
                .font(MD3Type.bodyMedium)
                .foregroundStyle(colors.onErrorContainer)
                .textSelection(.enabled)
            Spacer()
            MD3IconButton(systemName: "xmark", variant: .standard, colors: colors, size: 28, iconSize: 11, helpText: "关闭") {
                model.errorMessage = nil
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
        .background(colors.errorContainer, in: RoundedRectangle(cornerRadius: MD3Shape.large, style: .continuous))
    }

    // MARK: - Destination 1: Overview

    private var overviewView: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                // Minimal inline status header (icon + headline only, zero card chrome)
                VStack(alignment: .leading, spacing: 10) {
                    HStack(spacing: 12) {
                        ZStack {
                            if model.isRunning {
                                MD3LoadingIndicator(colors: colors, size: 38, contained: true)
                            } else {
                                RoundedRectangle(cornerRadius: MD3Shape.medium, style: .continuous)
                                    .fill(heroIconBackground)
                                    .frame(width: 38, height: 38)
                                Image(systemName: heroIconName)
                                    .font(.system(size: 16, weight: .semibold))
                                    .foregroundStyle(heroIconForeground)
                            }
                        }

                        Text(heroHeadline)
                            .font(MD3Type.titleLarge)
                            .foregroundStyle(colors.onSurface)

                        Spacer(minLength: 12)

                        if model.isRunning {
                            Text("\(Int((model.progress * 100).rounded()))%")
                                .font(MD3Type.titleSmall.monospacedDigit())
                                .foregroundStyle(colors.primary)
                        } else if !model.stagedChanges.isEmpty {
                            Button("去核对 (\(model.stagedChanges.count))") {
                                withAnimation(MD3Motion.expressiveDefaultSpatial) { destination = .review }
                            }
                            .buttonStyle(MD3ButtonStyle(variant: .filled, colors: colors, compact: true))
                        } else if !model.attentionTracks.isEmpty {
                            Button("去处理 (\(model.attentionTracks.count))") {
                                withAnimation(MD3Motion.expressiveDefaultSpatial) { destination = .attention }
                            }
                            .buttonStyle(MD3ButtonStyle(variant: .tonal, colors: colors, compact: true))
                        }
                    }

                    if model.isRunning {
                        MD3LinearProgressIndicator(
                            progress: model.progress,
                            isActive: true,
                            colors: colors
                        )
                    }
                }
                .padding(.top, 2)

                // Contextual Preview
                if !model.stagedChanges.isEmpty {
                    previewSection(title: "待确认", count: model.stagedChanges.count, target: .review) {
                        let items = Array(model.stagedChanges.prefix(8))
                        VStack(spacing: 2) {
                            ForEach(Array(items.enumerated()), id: \.element.id) { idx, item in
                                stagedListRow(item, index: idx, total: items.count)
                            }
                        }
                    }
                } else if !model.history.isEmpty {
                    previewSection(title: "最近处理", count: model.history.count, target: .history) {
                        let items = Array(model.history.prefix(8))
                        VStack(spacing: 2) {
                            ForEach(Array(items.enumerated()), id: \.element.id) { idx, item in
                                historyListRow(item, index: idx, total: items.count)
                            }
                        }
                    }
                }
            }
            .padding(.horizontal, 24)
            .padding(.top, 4)
            .padding(.bottom, 28)
        }
    }

    private var heroHeadline: String {
        if model.isRunning { return "正在\(model.activeScope.metricTitle)" }
        if !model.stagedChanges.isEmpty { return "发现 \(model.stagedChanges.count) 首待确认修订" }
        if !model.changes.isEmpty { return "已订正 \(model.changes.count) 首曲目" }
        if !model.attentionTracks.isEmpty { return "\(model.attentionTracks.count) 首曲目待处理" }
        return "曲库已就绪"
    }

    private var heroIconName: String {
        if model.errorMessage != nil { return "exclamationmark.triangle.fill" }
        if !model.stagedChanges.isEmpty { return "wand.and.stars" }
        if !model.changes.isEmpty { return "checkmark.seal.fill" }
        if !model.attentionTracks.isEmpty { return "text.magnifyingglass" }
        return "music.note"
    }

    private var heroIconBackground: Color {
        if model.errorMessage != nil { return colors.errorContainer }
        if !model.changes.isEmpty && model.stagedChanges.isEmpty { return colors.tertiaryContainer }
        return colors.primaryContainer
    }

    private var heroIconForeground: Color {
        if model.errorMessage != nil { return colors.onErrorContainer }
        if !model.changes.isEmpty && model.stagedChanges.isEmpty { return colors.onTertiaryContainer }
        return colors.onPrimaryContainer
    }

    private func previewSection<Content: View>(
        title: String,
        count: Int,
        target: MD3Destination,
        @ViewBuilder content: () -> Content
    ) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("\(title) · \(count)")
                    .font(MD3Type.labelMedium)
                    .foregroundStyle(colors.onSurfaceVariant)
                Spacer()
                Button("查看全部") {
                    withAnimation(MD3Motion.expressiveDefaultSpatial) { destination = target }
                }
                .buttonStyle(MD3ButtonStyle(variant: .text, colors: colors, compact: true))
            }
            content()
        }
    }

    // MARK: - Destination 2: Review & Applied Changes

    private var reviewView: some View {
        let hasBoth = !model.stagedChanges.isEmpty && !model.changes.isEmpty
        let effectiveFilter: ReviewFilter = hasBoth ? reviewFilter : .all
        let showStaged = (effectiveFilter == .all || effectiveFilter == .staged) && !filteredStagedChanges.isEmpty
        let showApplied = (effectiveFilter == .all || effectiveFilter == .applied) && !filteredAppliedChanges.isEmpty

        return VStack(spacing: 0) {
            if hasBoth || !model.stagedChanges.isEmpty {
                HStack(spacing: 8) {
                    if hasBoth {
                        MD3FilterChip(label: ReviewFilter.all.rawValue, count: model.stagedChanges.count + model.changes.count, selected: reviewFilter == .all, colors: colors) { reviewFilter = .all }
                        MD3FilterChip(label: ReviewFilter.staged.rawValue, count: model.stagedChanges.count, selected: reviewFilter == .staged, colors: colors) { reviewFilter = .staged }
                        MD3FilterChip(label: ReviewFilter.applied.rawValue, count: model.changes.count, selected: reviewFilter == .applied, colors: colors) { reviewFilter = .applied }
                    }
                    Spacer()
                    if !model.stagedChanges.isEmpty {
                        let allSelected = model.selectedStagedCount == model.stagedChanges.count
                        Button(allSelected ? "取消全选" : "全选") {
                            model.setAllStagedSelected(!allSelected)
                        }
                        .buttonStyle(MD3ButtonStyle(variant: .text, colors: colors, compact: true))
                    }
                }
                .padding(.horizontal, 24)
                .padding(.bottom, 10)
            }

            if !showStaged && !showApplied {
                md3EmptyState(
                    icon: "checkmark.circle",
                    title: filterText.isEmpty ? "暂无修订内容" : "无匹配记录",
                    subtitle: filterText.isEmpty ? "检查新增或选择专辑后，修订会显示于此" : "尝试更换关键词",
                    primaryTitle: filterText.isEmpty ? "检查新增" : "清除筛选"
                ) {
                    if filterText.isEmpty { model.startScan(scope: .incremental) } else { filterText = "" }
                }
            } else {
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 16) {
                        if showStaged {
                            VStack(alignment: .leading, spacing: 6) {
                                if hasBoth {
                                    Text("待确认 · \(filteredStagedChanges.count)")
                                        .font(MD3Type.labelMedium)
                                        .foregroundStyle(colors.onSurfaceVariant)
                                        .padding(.leading, 4)
                                }
                                LazyVStack(spacing: 2) {
                                    ForEach(Array(filteredStagedChanges.enumerated()), id: \.element.id) { idx, staged in
                                        stagedListRow(staged, index: idx, total: filteredStagedChanges.count)
                                    }
                                }
                            }
                        }

                        if showApplied {
                            VStack(alignment: .leading, spacing: 6) {
                                if hasBoth {
                                    Text("已写入 · \(filteredAppliedChanges.count)")
                                        .font(MD3Type.labelMedium)
                                        .foregroundStyle(colors.onSurfaceVariant)
                                        .padding(.leading, 4)
                                }
                                LazyVStack(spacing: 2) {
                                    ForEach(Array(filteredAppliedChanges.enumerated()), id: \.element.id) { idx, change in
                                        appliedListRow(change, index: idx, total: filteredAppliedChanges.count)
                                    }
                                }
                            }
                        }
                    }
                    .padding(.horizontal, 24)
                    .padding(.top, 2)
                    .padding(.bottom, model.stagedChanges.isEmpty ? 28 : 94)
                }
            }
        }
    }

    private func stagedListRow(_ staged: StagedChange, index: Int, total: Int) -> some View {
        MD3SegmentedRow(index: index, total: total, isSelected: staged.isSelected, colors: colors) {
            HStack(spacing: 10) {
                MD3Checkbox(checked: staged.isSelected, colors: colors) {
                    withAnimation(MD3Motion.expressiveFastSpatial) { model.toggleStagedSelection(staged.id) }
                }

                Button { editingTarget = EditingTarget(staged: staged) } label: {
                    diffMetadataBlock(change: staged.display, badge: staged.storefrontLabel)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)

                HStack(spacing: 6) {
                    Button("调整") { editingTarget = EditingTarget(staged: staged) }
                        .buttonStyle(MD3ButtonStyle(variant: .tonal, colors: colors, compact: true))
                    Button("忽略") { model.ignoreStagedItems([staged]) }
                        .buttonStyle(MD3ButtonStyle(variant: .text, colors: colors, compact: true))
                }
            }
        }
    }

    private func appliedListRow(_ change: DisplayChange, index: Int, total: Int) -> some View {
        MD3SegmentedRow(index: index, total: total, colors: colors) {
            HStack(spacing: 12) {
                ZStack {
                    Circle().fill(colors.tertiaryContainer).frame(width: 32, height: 32)
                    Image(systemName: "checkmark")
                        .font(.system(size: 12.5, weight: .bold))
                        .foregroundStyle(colors.onTertiaryContainer)
                }

                diffMetadataBlock(change: change, badge: change.storefrontLabel)
                    .frame(maxWidth: .infinity, alignment: .leading)

                if change.backupEntry != nil {
                    Button("还原") { Task { await model.revertSingleChange(change) } }
                        .buttonStyle(MD3ButtonStyle(variant: .outlined, colors: colors, compact: true))
                        .disabled(model.isRunning)
                }
            }
        }
    }

    private func diffMetadataBlock(change: DisplayChange, badge: String?) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            HStack(spacing: 7) {
                if change.oldTitle != change.newTitle {
                    Text(change.oldTitle)
                        .font(MD3Type.bodyMedium)
                        .foregroundStyle(colors.onSurfaceVariant)
                        .strikethrough(true, color: colors.onSurfaceVariant.opacity(0.75))
                        .lineLimit(1)
                    Image(systemName: "arrow.right")
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(colors.primary)
                }
                Text(change.newTitle)
                    .font(MD3Type.titleSmall)
                    .foregroundStyle(colors.onSurface)
                    .lineLimit(1)

                if let badge, !badge.isEmpty {
                    MD3AssistTag(label: badge, tonal: badge.contains("整专"), colors: colors)
                }
            }

            HStack(spacing: 6) {
                if change.oldAlbum != change.newAlbum {
                    Text("\(change.oldAlbum) → \(change.newAlbum)").foregroundStyle(colors.primary)
                } else if !change.newAlbum.isEmpty {
                    Text(change.newAlbum).foregroundStyle(colors.onSurfaceVariant)
                }

                if change.oldArtist != change.newArtist {
                    Text("· \(change.oldArtist) → \(change.newArtist)").foregroundStyle(colors.primary)
                } else if !change.newArtist.isEmpty {
                    Text("· \(change.newArtist)").foregroundStyle(colors.onSurfaceVariant)
                }
            }
            .font(MD3Type.bodySmall)
            .lineLimit(1)
        }
    }

    // MARK: - Destination 3 & 4: Attention & Kept Tracks

    private func tracksCollectionView(
        tracks: [TrackSnapshot],
        allCount: Int,
        emptyIcon: String,
        emptyTitle: String,
        emptySubtitle: String
    ) -> some View {
        let ids = Set(tracks.map(\.persistentID))
        let allSelected = !ids.isEmpty && ids.isSubset(of: selectedTrackIDs)
        let hasSelection = tracks.contains { selectedTrackIDs.contains($0.persistentID) }

        return VStack(spacing: 0) {
            if allCount > 0 {
                HStack(spacing: 8) {
                    Spacer()
                    Button(allSelected ? "取消全选" : "全选") {
                        withAnimation(MD3Motion.expressiveFastSpatial) {
                            if allSelected { selectedTrackIDs.subtract(ids) } else { selectedTrackIDs.formUnion(ids) }
                        }
                    }
                    .buttonStyle(MD3ButtonStyle(variant: .text, colors: colors, compact: true))

                    Button("全部忽略") {
                        model.ignoreTracks(tracks)
                        selectedTrackIDs.subtract(ids)
                    }
                    .buttonStyle(MD3ButtonStyle(variant: .destructiveText, colors: colors, compact: true))
                }
                .padding(.horizontal, 24)
                .padding(.bottom, 8)
            }

            if tracks.isEmpty {
                md3EmptyState(
                    icon: emptyIcon,
                    title: filterText.isEmpty ? emptyTitle : "无匹配曲目",
                    subtitle: filterText.isEmpty ? emptySubtitle : "尝试更换关键词",
                    primaryTitle: filterText.isEmpty ? "选择专辑" : "清除筛选"
                ) {
                    if filterText.isEmpty { showAlbumPicker = true } else { filterText = "" }
                }
            } else {
                ScrollView {
                    LazyVStack(spacing: 2) {
                        ForEach(Array(tracks.enumerated()), id: \.element.id) { idx, track in
                            trackListRow(track, index: idx, total: tracks.count)
                        }
                    }
                    .padding(.horizontal, 24)
                    .padding(.top, 2)
                    .padding(.bottom, hasSelection ? 94 : 28)
                }
            }
        }
    }

    private func trackListRow(_ track: TrackSnapshot, index: Int, total: Int) -> some View {
        let isSelected = selectedTrackIDs.contains(track.persistentID)
        return MD3SegmentedRow(index: index, total: total, isSelected: isSelected, colors: colors) {
            HStack(spacing: 10) {
                MD3Checkbox(checked: isSelected, colors: colors) {
                    withAnimation(MD3Motion.expressiveFastSpatial) {
                        if isSelected { selectedTrackIDs.remove(track.persistentID) }
                        else { selectedTrackIDs.insert(track.persistentID) }
                    }
                }

                Button { editingTarget = EditingTarget(track: track) } label: {
                    HStack(spacing: 10) {
                        VStack(alignment: .leading, spacing: 2.5) {
                            Text(track.name)
                                .font(MD3Type.titleSmall)
                                .foregroundStyle(colors.onSurface)
                                .lineLimit(1)
                            Text("\(track.artist) · \(track.album)")
                                .font(MD3Type.bodySmall)
                                .foregroundStyle(colors.onSurfaceVariant)
                                .lineLimit(1)
                        }
                        Spacer()
                        if track.trackNumber > 0 {
                            MD3AssistTag(label: track.position, colors: colors)
                        }
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)

                Button("编辑") { editingTarget = EditingTarget(track: track) }
                    .buttonStyle(MD3ButtonStyle(variant: .tonal, colors: colors, compact: true))
            }
        }
    }

    // MARK: - Destination 5: History

    private var historyView: some View {
        let modifiedCount = model.history.filter(\.hasMetadataChange).count
        let ignoredCount = model.history.count - modifiedCount

        return VStack(spacing: 0) {
            if !model.history.isEmpty {
                HStack(spacing: 8) {
                    MD3FilterChip(label: HistoryFilter.all.rawValue, count: model.history.count, selected: historyFilter == .all, colors: colors) { historyFilter = .all }
                    MD3FilterChip(label: HistoryFilter.modified.rawValue, count: modifiedCount, selected: historyFilter == .modified, colors: colors) { historyFilter = .modified }
                    MD3FilterChip(label: HistoryFilter.ignored.rawValue, count: ignoredCount, selected: historyFilter == .ignored, colors: colors) { historyFilter = .ignored }
                    Spacer()
                }
                .padding(.horizontal, 24)
                .padding(.bottom, 10)
            }

            if filteredHistory.isEmpty {
                md3EmptyState(
                    icon: "clock.arrow.circlepath",
                    title: filterText.isEmpty ? "暂无历史记录" : "无匹配历史",
                    subtitle: filterText.isEmpty ? "修订与忽略记录会保存在此，随时可还原" : "尝试更换关键词",
                    primaryTitle: filterText.isEmpty ? "返回总览" : "清除筛选"
                ) {
                    if filterText.isEmpty { destination = .overview } else { filterText = "" }
                }
            } else {
                ScrollView {
                    LazyVStack(spacing: 2) {
                        ForEach(Array(filteredHistory.enumerated()), id: \.element.id) { idx, record in
                            historyListRow(record, index: idx, total: filteredHistory.count)
                        }
                    }
                    .padding(.horizontal, 24)
                    .padding(.top, 2)
                    .padding(.bottom, 28)
                }
            }
        }
    }

    private func historyListRow(_ record: ManualResolutionRecord, index: Int, total: Int) -> some View {
        MD3SegmentedRow(index: index, total: total, colors: colors) {
            HStack(spacing: 12) {
                ZStack {
                    Circle()
                        .fill(record.hasMetadataChange ? colors.tertiaryContainer : colors.surfaceContainerHighest)
                        .frame(width: 32, height: 32)
                    Image(systemName: record.hasMetadataChange ? "pencil.and.outline" : "eye.slash")
                        .font(.system(size: 12.5, weight: .semibold))
                        .foregroundStyle(record.hasMetadataChange ? colors.onTertiaryContainer : colors.onSurfaceVariant)
                }

                Button { editingTarget = EditingTarget(track: model.snapshot(from: record)) } label: {
                    VStack(alignment: .leading, spacing: 2.5) {
                        HStack(spacing: 7) {
                            Text(record.newTitle)
                                .font(MD3Type.titleSmall)
                                .foregroundStyle(colors.onSurface)
                                .lineLimit(1)
                            MD3AssistTag(label: record.action, tonal: record.hasMetadataChange, colors: colors)
                        }
                        Text(record.hasMetadataChange ? "原：\(record.oldTitle) · \(record.oldAlbum)" : "\(record.newArtist) · \(record.newAlbum)")
                            .font(MD3Type.bodySmall)
                            .foregroundStyle(colors.onSurfaceVariant)
                            .lineLimit(1)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)

                Text(record.date.formatted(.dateTime.month().day().hour().minute()))
                    .font(MD3Type.labelSmall.monospacedDigit())
                    .foregroundStyle(colors.onSurfaceVariant)

                HStack(spacing: 6) {
                    Button("编辑") { editingTarget = EditingTarget(track: model.snapshot(from: record)) }
                        .buttonStyle(MD3ButtonStyle(variant: .text, colors: colors, compact: true))

                    if record.hasMetadataChange {
                        Button("还原") { Task { await model.revertHistoryRecord(record) } }
                            .buttonStyle(MD3ButtonStyle(variant: .outlined, colors: colors, compact: true))
                            .disabled(model.isRunning)
                    } else {
                        Button("恢复扫描") { model.restoreFromHistory(record) }
                            .buttonStyle(MD3ButtonStyle(variant: .tonal, colors: colors, compact: true))
                    }
                }
            }
        }
    }

    // MARK: - Frosted M3 Floating Toolbar

    @ViewBuilder
    private var floatingSelectionToolbar: some View {
        if destination == .review && !model.stagedChanges.isEmpty {
            let selected = model.stagedChanges.filter(\.isSelected)
            MD3FloatingToolbar(colors: colors, maxWidth: 520) {
                HStack(spacing: 10) {
                    Text("已选 \(selected.count) / \(model.stagedChanges.count)")
                        .font(MD3Type.labelLarge.monospacedDigit())
                        .foregroundStyle(colors.onSurface)
                        .padding(.leading, 8)
                    Spacer(minLength: 16)
                    if !selected.isEmpty {
                        Button("忽略") { model.ignoreStagedItems(selected) }
                            .buttonStyle(MD3ButtonStyle(variant: .tonal, colors: colors, compact: true))
                            .disabled(model.isRunning)
                    }
                    Button("确认写入 (\(selected.count))") {
                        Task { await model.applySelectedStagedChanges() }
                    }
                    .buttonStyle(MD3ButtonStyle(variant: .filled, colors: colors, compact: true))
                    .disabled(model.isRunning || selected.isEmpty)
                }
            }
        } else if destination == .attention || destination == .kept {
            let tracks = destination == .attention ? model.attentionTracks : model.likelyCorrectTracks
            let chosen = tracks.filter { selectedTrackIDs.contains($0.persistentID) }
            if !chosen.isEmpty {
                MD3FloatingToolbar(colors: colors, maxWidth: 460) {
                    HStack(spacing: 10) {
                        Text("已选 \(chosen.count) 首")
                            .font(MD3Type.labelLarge.monospacedDigit())
                            .foregroundStyle(colors.onSurface)
                            .padding(.leading, 8)
                        Spacer(minLength: 16)
                        Button("取消") {
                            withAnimation(MD3Motion.expressiveFastSpatial) { selectedTrackIDs.removeAll() }
                        }
                        .buttonStyle(MD3ButtonStyle(variant: .text, colors: colors, compact: true))

                        Button("忽略所选 (\(chosen.count))") {
                            model.ignoreTracks(chosen)
                            selectedTrackIDs.subtract(chosen.map(\.persistentID))
                        }
                        .buttonStyle(MD3ButtonStyle(variant: .filled, colors: colors, compact: true))
                    }
                }
            }
        }
    }

    // MARK: - Empty State & Frosted Drop Overlay

    private func md3EmptyState(
        icon: String,
        title: String,
        subtitle: String,
        primaryTitle: String,
        action: @escaping () -> Void
    ) -> some View {
        VStack(spacing: 12) {
            ZStack {
                RoundedRectangle(cornerRadius: MD3Shape.largeIncreased, style: .continuous)
                    .fill(colors.surfaceContainerHigh)
                    .frame(width: 56, height: 56)
                Image(systemName: icon)
                    .font(.system(size: 22, weight: .medium))
                    .foregroundStyle(colors.primary)
            }
            Text(title).font(MD3Type.titleMedium).foregroundStyle(colors.onSurface)
            Text(subtitle).font(MD3Type.bodySmall).foregroundStyle(colors.onSurfaceVariant)
            Button(primaryTitle, action: action)
                .buttonStyle(MD3ButtonStyle(variant: .tonal, colors: colors, compact: true))
                .padding(.top, 4)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding(32)
    }

    private var dropTargetScrim: some View {
        ZStack {
            MD3VisualEffectBlur(material: .hudWindow, blendingMode: .withinWindow)
                .opacity(0.85)
                .ignoresSafeArea()
            colors.scrim.ignoresSafeArea()

            VStack(spacing: 12) {
                ZStack {
                    Circle().fill(colors.primaryContainer).frame(width: 58, height: 58)
                    Image(systemName: "arrow.down.doc.fill")
                        .font(.system(size: 24))
                        .foregroundStyle(colors.onPrimaryContainer)
                }
                Text("松开以核对拖入曲目")
                    .font(MD3Type.titleLarge)
                    .foregroundStyle(colors.onSurface)
            }
            .padding(.horizontal, 36)
            .padding(.vertical, 28)
            .background {
                MD3FrostedSurface(
                    shape: RoundedRectangle(cornerRadius: MD3Shape.extraLarge, style: .continuous),
                    tint: colors.surfaceContainerHigh,
                    tintOpacity: 0.85,
                    borderColor: colors.outlineVariant.opacity(0.6)
                )
            }
            .shadow(color: colors.shadow, radius: 24, y: 10)
        }
        .allowsHitTesting(false)
    }

    // MARK: - Helpers

    private func filterTracks(_ tracks: [TrackSnapshot]) -> [TrackSnapshot] {
        let q = filterText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !q.isEmpty else { return tracks }
        return tracks.filter { matchesQuery(q, fields: [$0.name, $0.album, $0.artist, $0.albumArtist]) }
    }

    private func matchesQuery(_ query: String, fields: [String]) -> Bool {
        let normQ = normalized(query)
        return fields.contains {
            $0.localizedCaseInsensitiveContains(query) || (!normQ.isEmpty && normalized($0).contains(normQ))
        }
    }

    private func showSnackbar(_ text: String) {
        withAnimation(MD3Motion.expressiveDefaultSpatial) { snackbarMessage = text }
        Task {
            try? await Task.sleep(for: .seconds(4.2))
            if snackbarMessage == text {
                withAnimation(MD3Motion.fastEffects) { snackbarMessage = nil }
            }
        }
    }
}

// MARK: - M3 Dialog: Album Picker Sheet

private enum AlbumSortOrder: String, CaseIterable, Identifiable {
    case recent = "最近添加"
    case artist = "艺人"
    case album = "专辑"

    var id: String { rawValue }
}

private struct AlbumPickerSheet: View {
    @ObservedObject var model: AppModel
    let colors: MD3ColorScheme
    @Environment(\.dismiss) private var dismiss

    @State private var searchText = ""
    @State private var sortOrder: AlbumSortOrder = .recent
    @State private var selectedAlbumIDs: Set<String> = []

    private var filteredAlbums: [LibraryAlbumSummary] {
        let matched = model.libraryAlbums.filter { $0.matchesSearch(searchText) }
        switch sortOrder {
        case .recent:
            return matched.sorted {
                if $0.latestDateAdded != $1.latestDateAdded { return $0.latestDateAdded > $1.latestDateAdded }
                return $0.displayAlbum.localizedStandardCompare($1.displayAlbum) == .orderedAscending
            }
        case .artist:
            return matched.sorted {
                let cmp = $0.displayArtist.localizedStandardCompare($1.displayArtist)
                return cmp != .orderedSame
                    ? cmp == .orderedAscending
                    : $0.displayAlbum.localizedStandardCompare($1.displayAlbum) == .orderedAscending
            }
        case .album:
            return matched.sorted {
                $0.displayAlbum.localizedStandardCompare($1.displayAlbum) == .orderedAscending
            }
        }
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Text("选择专辑")
                    .font(MD3Type.headlineSmall)
                    .foregroundStyle(colors.onSurface)
                Spacer()
                MD3IconButton(systemName: "xmark", variant: .standard, colors: colors, helpText: "关闭") { dismiss() }
            }
            .padding(.horizontal, 24)
            .padding(.top, 20)
            .padding(.bottom, 12)

            HStack(spacing: 10) {
                MD3SearchBar(placeholder: "搜索专辑、艺人或歌曲", text: $searchText, colors: colors)
                MD3SegmentedButtons(options: AlbumSortOrder.allCases, selection: $sortOrder, label: \.rawValue, colors: colors)
            }
            .padding(.horizontal, 24)
            .padding(.bottom, 12)

            Group {
                if model.isLoadingAlbums && model.libraryAlbums.isEmpty {
                    VStack(spacing: 12) {
                        MD3LoadingIndicator(colors: colors, size: 42, contained: true)
                        Text("正在读取专辑目录…")
                            .font(MD3Type.bodyMedium)
                            .foregroundStyle(colors.onSurfaceVariant)
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else if filteredAlbums.isEmpty {
                    Text(searchText.isEmpty ? "资料库暂无专辑" : "无匹配专辑")
                        .font(MD3Type.bodyMedium)
                        .foregroundStyle(colors.onSurfaceVariant)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else {
                    ScrollView {
                        LazyVStack(spacing: 2) {
                            ForEach(Array(filteredAlbums.enumerated()), id: \.element.id) { idx, album in
                                let isSelected = selectedAlbumIDs.contains(album.id)
                                MD3SegmentedRow(index: idx, total: filteredAlbums.count, isSelected: isSelected, useLowestSurface: true, colors: colors) {
                                    HStack(spacing: 10) {
                                        MD3Checkbox(checked: isSelected, colors: colors) { toggle(album.id) }
                                        Button { toggle(album.id) } label: {
                                            HStack(spacing: 10) {
                                                VStack(alignment: .leading, spacing: 2) {
                                                    Text(album.displayAlbum).font(MD3Type.titleSmall).foregroundStyle(colors.onSurface).lineLimit(1)
                                                    Text(album.displayArtist).font(MD3Type.bodySmall).foregroundStyle(colors.onSurfaceVariant).lineLimit(1)
                                                }
                                                Spacer()
                                                MD3AssistTag(label: "\(album.trackCount) 首", colors: colors)
                                            }
                                            .contentShape(Rectangle())
                                        }
                                        .buttonStyle(.plain)

                                        Button("核对") {
                                            model.scanSelectedAlbums([album])
                                            dismiss()
                                        }
                                        .buttonStyle(MD3ButtonStyle(variant: .tonal, colors: colors, compact: true))
                                    }
                                }
                            }
                        }
                        .padding(.horizontal, 24)
                        .padding(.vertical, 6)
                    }
                }
            }

            let chosen = model.libraryAlbums.filter { selectedAlbumIDs.contains($0.id) }
            HStack(spacing: 10) {
                if !chosen.isEmpty {
                    MD3AssistTag(
                        label: "已选 \(chosen.count) 张 · \(chosen.reduce(0) { $0 + $1.trackCount }) 首",
                        tonal: true,
                        colors: colors
                    )
                }
                Spacer()
                Button("取消") { dismiss() }
                    .buttonStyle(MD3ButtonStyle(variant: .text, colors: colors))
                Button("开始核对 (\(chosen.count))") {
                    model.scanSelectedAlbums(chosen)
                    dismiss()
                }
                .buttonStyle(MD3ButtonStyle(variant: .filled, colors: colors))
                .disabled(chosen.isEmpty)
            }
            .padding(.horizontal, 24)
            .padding(.vertical, 14)
            .background {
                MD3FrostedSurface(
                    shape: Rectangle(),
                    tint: colors.surfaceContainer,
                    tintOpacity: 0.56
                )
            }
        }
        .frame(width: 660, height: 540)
        .background(colors.surfaceContainerLow)
        .task {
            if model.libraryAlbums.isEmpty { await model.loadLibraryAlbums() }
        }
    }

    private func toggle(_ id: String) {
        withAnimation(MD3Motion.expressiveFastSpatial) {
            if selectedAlbumIDs.contains(id) { selectedAlbumIDs.remove(id) } else { selectedAlbumIDs.insert(id) }
        }
    }
}

// MARK: - M3 Dialog: Track Resolution Sheet

private struct TrackResolutionSheet: View {
    @ObservedObject var model: AppModel
    let target: EditingTarget
    let colors: MD3ColorScheme
    @Environment(\.dismiss) private var dismiss

    @State private var titleDraft: String
    @State private var albumDraft: String
    @State private var artistDraft: String
    @State private var albumArtistDraft: String
    @State private var searchQuery: String
    @State private var candidates: [CandidateOption] = []
    @State private var isLoadingCandidates = false
    @State private var isApplyingAlbum = false
    @State private var isSaving = false

    private var track: TrackSnapshot { target.track }
    private var sameAlbumCount: Int { model.sameAlbumTracks(for: track).count }

    init(model: AppModel, target: EditingTarget, colors: MD3ColorScheme) {
        self.model = model
        self.target = target
        self.colors = colors
        _titleDraft = State(initialValue: target.initialTitle)
        _albumDraft = State(initialValue: target.initialAlbum)
        _artistDraft = State(initialValue: target.initialArtist)
        _albumArtistDraft = State(initialValue: target.initialAlbumArtist)
        _searchQuery = State(initialValue: "\(target.track.artist) \(target.track.name)".trimmingCharacters(in: .whitespaces))
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack(alignment: .top, spacing: 12) {
                VStack(alignment: .leading, spacing: 6) {
                    Text(target.isStagedPreview ? "调整待确认" : "编辑曲目")
                        .font(MD3Type.headlineSmall)
                        .foregroundStyle(colors.onSurface)

                    HStack(spacing: 6) {
                        Text(track.name)
                            .font(MD3Type.bodySmall)
                            .foregroundStyle(colors.onSurfaceVariant)
                            .lineLimit(1)
                        if track.trackNumber > 0 { MD3AssistTag(label: track.position, colors: colors) }
                        MD3AssistTag(label: formatTrackDuration(track.duration), colors: colors)
                        if sameAlbumCount >= 2 { MD3AssistTag(label: "同专 \(sameAlbumCount) 首", tonal: true, colors: colors) }
                    }
                }
                Spacer()
                MD3IconButton(systemName: "xmark", variant: .standard, colors: colors, helpText: "关闭") { dismiss() }
            }
            .padding(.horizontal, 24)
            .padding(.top, 20)
            .padding(.bottom, 12)

            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    // Online Candidates
                    VStack(alignment: .leading, spacing: 10) {
                        HStack(spacing: 10) {
                            MD3SearchBar(placeholder: "检索多区官方候选", text: $searchQuery, colors: colors) {
                                Task { await loadCandidates(custom: searchQuery) }
                            }
                            Button("搜索") { Task { await loadCandidates(custom: searchQuery) } }
                                .buttonStyle(MD3ButtonStyle(variant: .tonal, colors: colors))
                                .disabled(isLoadingCandidates)
                        }

                        if isLoadingCandidates && candidates.isEmpty {
                            HStack(spacing: 10) {
                                MD3LoadingIndicator(colors: colors, size: 28, contained: true)
                                Text("正在检索候选…").font(MD3Type.bodyMedium).foregroundStyle(colors.onSurfaceVariant)
                            }
                            .frame(maxWidth: .infinity, minHeight: 72)
                            .md3Card(.filled, colors: colors, cornerRadius: MD3Shape.large)
                        } else if candidates.isEmpty {
                            Text("未找到在线候选，可在下方手动编辑")
                                .font(MD3Type.bodyMedium)
                                .foregroundStyle(colors.onSurfaceVariant)
                                .frame(maxWidth: .infinity, minHeight: 56)
                                .md3Card(.filled, colors: colors, cornerRadius: MD3Shape.large)
                        } else {
                            LazyVStack(spacing: 2) {
                                ForEach(Array(candidates.enumerated()), id: \.element.id) { idx, option in
                                    candidateRow(option, index: idx, total: candidates.count)
                                }
                            }
                        }
                    }

                    // Manual Metadata Fields
                    VStack(spacing: 12) {
                        HStack(spacing: 12) {
                            MD3OutlinedTextField(label: "歌曲名称", text: $titleDraft, colors: colors)
                            MD3OutlinedTextField(label: "专辑名称", text: $albumDraft, colors: colors)
                        }
                        HStack(spacing: 12) {
                            MD3OutlinedTextField(label: "艺人", text: $artistDraft, colors: colors)
                            MD3OutlinedTextField(label: "专辑艺人", text: $albumArtistDraft, colors: colors)
                        }
                    }
                    .padding(16)
                    .md3Card(.filled, colors: colors, cornerRadius: MD3Shape.large)
                }
                .padding(.horizontal, 24)
                .padding(.vertical, 6)
            }

            HStack(spacing: 10) {
                Button("忽略") {
                    Task {
                        isSaving = true
                        await model.ignoreTrack(track)
                        isSaving = false
                        dismiss()
                    }
                }
                .buttonStyle(MD3ButtonStyle(variant: .destructiveText, colors: colors))
                .disabled(isSaving || isApplyingAlbum)

                Spacer()

                Button("取消") { dismiss() }
                    .buttonStyle(MD3ButtonStyle(variant: .text, colors: colors))
                    .disabled(isSaving || isApplyingAlbum)

                if target.isStagedPreview {
                    Button("立即写入") {
                        Task {
                            isSaving = true
                            let ok = await model.applyManualEdit(
                                for: track,
                                title: titleDraft,
                                album: albumDraft,
                                artist: artistDraft,
                                albumArtist: albumArtistDraft,
                                actionLabel: "手动修改"
                            )
                            isSaving = false
                            if ok { dismiss() }
                        }
                    }
                    .buttonStyle(MD3ButtonStyle(variant: .tonal, colors: colors))
                    .disabled(isSaving || isApplyingAlbum)

                    Button("更新待确认") {
                        model.updateStagedItem(
                            for: track,
                            title: titleDraft,
                            album: albumDraft,
                            artist: artistDraft,
                            albumArtist: albumArtistDraft,
                            sourceLabel: "手动调整"
                        )
                        dismiss()
                    }
                    .buttonStyle(MD3ButtonStyle(variant: .filled, colors: colors))
                    .disabled(isSaving || isApplyingAlbum)
                } else {
                    Button("保存") {
                        Task {
                            isSaving = true
                            let ok = await model.applyManualEdit(
                                for: track,
                                title: titleDraft,
                                album: albumDraft,
                                artist: artistDraft,
                                albumArtist: albumArtistDraft,
                                actionLabel: "手动修改"
                            )
                            isSaving = false
                            if ok { dismiss() }
                        }
                    }
                    .buttonStyle(MD3ButtonStyle(variant: .filled, colors: colors))
                    .disabled(isSaving || isApplyingAlbum)
                }
            }
            .padding(.horizontal, 24)
            .padding(.vertical, 14)
            .background {
                MD3FrostedSurface(
                    shape: Rectangle(),
                    tint: colors.surfaceContainer,
                    tintOpacity: 0.56
                )
            }
        }
        .frame(width: 700, height: 570)
        .background(colors.surfaceContainerLow)
        .task { await loadCandidates(custom: nil) }
    }

    private func candidateRow(_ option: CandidateOption, index: Int, total: Int) -> some View {
        MD3SegmentedRow(index: index, total: total, useLowestSurface: true, colors: colors) {
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 3) {
                    HStack(spacing: 7) {
                        Text(option.trackName).font(MD3Type.titleSmall).foregroundStyle(colors.onSurface).lineLimit(1)
                        MD3AssistTag(label: option.storefrontLabel, colors: colors)
                    }
                    HStack(spacing: 5) {
                        Text("\(option.artistName) · \(option.collectionName)").lineLimit(1)
                        if let sec = option.durationSeconds {
                            Text("· \(formatTrackDuration(sec))").monospacedDigit()
                        }
                    }
                    .font(MD3Type.bodySmall)
                    .foregroundStyle(colors.onSurfaceVariant)
                }

                Spacer(minLength: 8)

                HStack(spacing: 6) {
                    if option.collectionId != nil && sameAlbumCount >= 2 {
                        Button {
                            Task {
                                isApplyingAlbum = true
                                let ok = await model.applyCandidateAlbum(option, for: track)
                                isApplyingAlbum = false
                                if ok { dismiss() }
                            }
                        } label: {
                            HStack(spacing: 5) {
                                if isApplyingAlbum { ProgressView().controlSize(.mini) }
                                Text("套用整专 (\(sameAlbumCount)首)")
                            }
                        }
                        .buttonStyle(MD3ButtonStyle(variant: .tonal, colors: colors, compact: true))
                        .disabled(isSaving || isApplyingAlbum)
                    }

                    Button("填入") {
                        titleDraft = option.trackName
                        albumDraft = option.collectionName
                        artistDraft = option.artistName
                    }
                    .buttonStyle(MD3ButtonStyle(variant: .text, colors: colors, compact: true))

                    if target.isStagedPreview {
                        Button("选用") {
                            model.updateStagedItem(
                                for: track,
                                title: option.trackName,
                                album: option.collectionName,
                                artist: option.artistName,
                                albumArtist: albumArtistDraft.isEmpty ? option.artistName : albumArtistDraft,
                                sourceLabel: option.storefrontLabel
                            )
                            dismiss()
                        }
                        .buttonStyle(MD3ButtonStyle(variant: .filled, colors: colors, compact: true))
                    } else {
                        Button("应用") {
                            Task {
                                isSaving = true
                                let ok = await model.applyManualEdit(
                                    for: track,
                                    title: option.trackName,
                                    album: option.collectionName,
                                    artist: option.artistName,
                                    albumArtist: albumArtistDraft.isEmpty ? option.artistName : albumArtistDraft,
                                    actionLabel: "在线候选"
                                )
                                isSaving = false
                                if ok { dismiss() }
                            }
                        }
                        .buttonStyle(MD3ButtonStyle(variant: .filled, colors: colors, compact: true))
                        .disabled(isSaving || isApplyingAlbum)
                    }
                }
            }
        }
    }

    private func loadCandidates(custom: String?) async {
        isLoadingCandidates = true
        candidates = await model.fetchCandidates(for: track, customQuery: custom)
        isLoadingCandidates = false
    }
}
