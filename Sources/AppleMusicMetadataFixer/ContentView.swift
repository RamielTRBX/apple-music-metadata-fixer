import AppKit
import SwiftUI

private enum ResultTab: String, CaseIterable, Identifiable {
    case changes = "本次更改"
    case attention = "需要处理"
    case kept = "已正确 / 保留"
    case history = "历史记录"

    var id: String { rawValue }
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

struct ContentView: View {
    @StateObject private var model = AppModel()
    @State private var selectedTab: ResultTab = .changes
    @State private var editingTarget: EditingTarget?
    @State private var showAlbumPicker = false
    @State private var isDropTargeted = false
    @State private var selectedTrackIDs: Set<String> = []

    var body: some View {
        ZStack {
            VStack(spacing: 0) {
                headerSection
                Divider()

                VStack(alignment: .leading, spacing: 16) {
                    statusAndMetricsCard
                    tabbedResultsSection

                    if let errorMessage = model.errorMessage {
                        HStack(alignment: .top, spacing: 8) {
                            Image(systemName: "exclamationmark.triangle.fill")
                                .foregroundStyle(.red)
                                .font(.system(size: 13))
                            Text(errorMessage)
                                .font(.system(size: 12))
                                .foregroundStyle(.red)
                                .textSelection(.enabled)
                            Spacer()
                            Button {
                                model.errorMessage = nil
                            } label: {
                                Image(systemName: "xmark")
                                    .font(.system(size: 10, weight: .semibold))
                                    .foregroundStyle(.secondary)
                            }
                            .buttonStyle(.plain)
                        }
                        .padding(10)
                        .background(Color.red.opacity(0.08), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                        .overlay {
                            RoundedRectangle(cornerRadius: 8, style: .continuous)
                                .stroke(Color.red.opacity(0.2), lineWidth: 1)
                        }
                    }
                }
                .padding(20)

                Divider()
                footerBar
            }
            .background(Color(nsColor: .windowBackgroundColor))

            if isDropTargeted {
                dropOverlay
            }
        }
        .dropDestination(for: URL.self) { urls, _ in
            guard !urls.isEmpty, !model.isRunning else { return false }
            model.handleDroppedURLs(urls)
            return true
        } isTargeted: { targeted in
            isDropTargeted = targeted && !model.isRunning
        }
        .task {
            await model.startIfNeeded()
        }
        .onChange(of: model.isRunning) { _, running in
            guard !running else { return }
            if !model.stagedChanges.isEmpty || !model.changes.isEmpty {
                selectedTab = .changes
            } else if !model.attentionTracks.isEmpty {
                selectedTab = .attention
            } else if !model.likelyCorrectTracks.isEmpty {
                selectedTab = .kept
            }
        }
        .onChange(of: selectedTab) { _, _ in
            selectedTrackIDs.removeAll()
        }
        .onChange(of: model.stagedChanges.count) { oldCount, newCount in
            if oldCount == 0 && newCount > 0 {
                selectedTab = .changes
            }
        }
        .sheet(item: $editingTarget) { target in
            TrackResolutionSheet(model: model, target: target)
        }
        .sheet(isPresented: $showAlbumPicker) {
            AlbumPickerSheet(model: model)
        }
    }

    private var dropOverlay: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(Color.accentColor.opacity(0.08))
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .strokeBorder(Color.accentColor, style: StrokeStyle(lineWidth: 2, dash: [7, 5]))

            VStack(spacing: 8) {
                Image(systemName: "arrow.down.doc.fill")
                    .font(.system(size: 30, weight: .medium))
                    .foregroundStyle(Color.accentColor)
                Text("松开以核对拖入的歌曲或专辑文件夹")
                    .font(.system(size: 14, weight: .semibold))
                Text("将自动匹配资料库曲目并核对官方名称")
                    .font(.system(size: 11.5))
                    .foregroundStyle(.secondary)
            }
            .padding(.horizontal, 24)
            .padding(.vertical, 18)
            .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            .shadow(color: .black.opacity(0.12), radius: 10, y: 4)
        }
        .padding(10)
        .allowsHitTesting(false)
    }

    private var headerSection: some View {
        HStack(spacing: 14) {
            appIconView
                .frame(width: 46, height: 46)
                .clipShape(RoundedRectangle(cornerRadius: 11, style: .continuous))
                .shadow(color: .black.opacity(0.14), radius: 4, y: 2)

            VStack(alignment: .leading, spacing: 2) {
                Text("Apple Music 音乐信息订正")
                    .font(.system(size: 18, weight: .semibold))
                Text("支持新增、选定专辑、全库扫描与拖放文件核对")
                    .font(.system(size: 12))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }

            Spacer()

            applyModeMenu
            statusBadge
        }
        .padding(.horizontal, 20)
        .padding(.top, 26)
        .padding(.bottom, 14)
    }

    private var applyModeMenu: some View {
        Menu {
            Button {
                model.setRequireConfirmation(true)
            } label: {
                if model.requireConfirmation {
                    Label("先核对再修改（推荐）", systemImage: "checkmark")
                } else {
                    Text("先核对再修改（推荐）")
                }
            }
            Button {
                model.setRequireConfirmation(false)
            } label: {
                if !model.requireConfirmation {
                    Label("扫描后直接自动修改", systemImage: "checkmark")
                } else {
                    Text("扫描后直接自动修改")
                }
            }
        } label: {
            HStack(spacing: 4) {
                Image(systemName: model.requireConfirmation ? "checkmark.shield" : "bolt.fill")
                    .font(.system(size: 10.5, weight: .semibold))
                    .foregroundStyle(model.requireConfirmation ? Color.accentColor : Color.orange)
                Text(model.requireConfirmation ? "核对后修改" : "自动修改")
                    .font(.system(size: 11.5, weight: .medium))
            }
        }
        .menuStyle(.borderlessButton)
        .fixedSize()
        .padding(.horizontal, 9)
        .frame(height: 26)
        .background(Color(nsColor: .controlBackgroundColor), in: Capsule())
        .overlay {
            Capsule().stroke(Color(nsColor: .separatorColor).opacity(0.6), lineWidth: 1)
        }
        .help("切换匹配完成后的写入方式：先由您勾选确认，或直接自动写入")
    }

    @ViewBuilder
    private var appIconView: some View {
        if let icon = NSApp.applicationIconImage {
            Image(nsImage: icon)
                .resizable()
                .interpolation(.high)
                .scaledToFit()
        } else {
            ZStack {
                RoundedRectangle(cornerRadius: 11, style: .continuous)
                    .fill(Color.primary.opacity(0.08))
                Image(systemName: "music.note")
                    .font(.system(size: 20, weight: .semibold))
            }
        }
    }

    private var statusBadge: some View {
        HStack(spacing: 6) {
            if model.isRunning {
                ProgressView()
                    .controlSize(.small)
                    .scaleEffect(0.72)
                Text("核对中")
            } else if model.errorMessage != nil {
                Image(systemName: "xmark.circle.fill")
                    .foregroundStyle(.red)
                Text("未完成")
            } else if !model.stagedChanges.isEmpty {
                Image(systemName: "checkmark.circle.badge.questionmark.fill")
                    .foregroundStyle(Color.accentColor)
                Text("待确认")
            } else if !model.attentionTracks.isEmpty {
                Image(systemName: "exclamationmark.circle.fill")
                    .foregroundStyle(.orange)
                Text("有待处理")
            } else {
                Image(systemName: "checkmark.circle.fill")
                    .foregroundStyle(.green)
                Text("已就绪")
            }
        }
        .font(.system(size: 11.5, weight: .medium))
        .foregroundStyle(.secondary)
        .padding(.horizontal, 10)
        .frame(height: 26)
        .background(Color(nsColor: .controlBackgroundColor), in: Capsule())
        .overlay {
            Capsule().stroke(Color(nsColor: .separatorColor).opacity(0.6), lineWidth: 1)
        }
    }

    private var statusAndMetricsCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .center, spacing: 8) {
                Text(model.status)
                    .font(.system(size: 13, weight: .medium))
                    .lineLimit(1)
                Spacer()
                if model.isRunning {
                    Button("停止") {
                        model.cancelScan()
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.mini)
                }
                Text("\(Int((model.progress * 100).rounded()))%")
                    .font(.system(size: 11.5, weight: .medium).monospacedDigit())
                    .foregroundStyle(.secondary)
            }

            ProgressView(value: model.progress)
                .progressViewStyle(.linear)

            HStack(spacing: 10) {
                metricTile(
                    title: model.activeScope.metricTitle,
                    value: model.checkedCount,
                    tint: .primary
                )
                if !model.stagedChanges.isEmpty {
                    metricTile(
                        title: "待确认",
                        value: model.stagedChanges.count,
                        tint: Color.accentColor
                    )
                } else {
                    metricTile(
                        title: "本次修正",
                        value: model.changedCount,
                        tint: model.changedCount > 0 ? .green : .secondary
                    )
                }
                metricTile(
                    title: "待处理",
                    value: model.attentionTracks.count,
                    tint: model.attentionTracks.isEmpty ? .secondary : .orange
                )
                metricTile(
                    title: "已正确",
                    value: model.likelyCorrectTracks.count,
                    tint: .secondary
                )
            }
        }
        .padding(14)
        .background(Color(nsColor: .controlBackgroundColor), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .stroke(Color(nsColor: .separatorColor).opacity(0.55), lineWidth: 1)
        }
    }

    private func metricTile(title: String, value: Int, tint: Color) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(title)
                .font(.system(size: 11))
                .foregroundStyle(.secondary)
            Text("\(value)")
                .font(.system(size: 18, weight: .semibold).monospacedDigit())
                .foregroundStyle(tint)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
        .background(Color(nsColor: .windowBackgroundColor).opacity(0.7), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
    }

    private var changesTabTitle: String {
        if !model.stagedChanges.isEmpty {
            return "待确认 (\(model.stagedChanges.count))"
        }
        return "本次更改 (\(model.changes.count))"
    }

    private var tabbedResultsSection: some View {
        VStack(spacing: 10) {
            Picker("", selection: $selectedTab) {
                Text(changesTabTitle).tag(ResultTab.changes)
                Text("需要处理 (\(model.attentionTracks.count))").tag(ResultTab.attention)
                Text("已正确 (\(model.likelyCorrectTracks.count))").tag(ResultTab.kept)
                Text("历史记录 (\(model.history.count))").tag(ResultTab.history)
            }
            .pickerStyle(.segmented)
            .labelsHidden()

            Group {
                switch selectedTab {
                case .changes:
                    changesListView
                case .attention:
                    tracksListView(
                        tracks: model.attentionTracks,
                        emptySymbol: "checkmark.seal",
                        emptyTitle: model.isRunning ? "正在匹配歌曲…" : "没有需要手动处理的歌曲",
                        emptySubtitle: "点击任意待处理曲目，可从在线候选中选择、手动编辑或直接忽略。"
                    )
                case .kept:
                    tracksListView(
                        tracks: model.likelyCorrectTracks,
                        emptySymbol: "music.note.list",
                        emptyTitle: model.isRunning ? "正在判断歌曲…" : "暂无保留说明的歌曲",
                        emptySubtitle: "点击任意曲目也可以手动修改或加入忽略列表。"
                    )
                case .history:
                    historyListView
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(Color(nsColor: .controlBackgroundColor), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .stroke(Color(nsColor: .separatorColor).opacity(0.55), lineWidth: 1)
            }
        }
    }

    @ViewBuilder
    private var changesListView: some View {
        if model.stagedChanges.isEmpty && model.changes.isEmpty {
            emptyStateView(
                symbol: model.isRunning ? "hourglass" : "checkmark.circle",
                tint: model.isRunning ? .secondary : .green,
                title: model.isRunning ? "正在核对曲库信息…" : "本次没有待确认或已修改项",
                subtitle: model.isRunning
                    ? "正在与在线曲库比对曲序、时长与专辑封面。"
                    : "所有已扫描的可确认曲目均符合官方格式。也可将音频文件拖入窗口，或在底部选择专辑／全库扫描。"
            )
        } else {
            VStack(spacing: 0) {
                if !model.stagedChanges.isEmpty {
                    stagedToolbar
                    Divider()
                }

                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 0) {
                        ForEach(Array(model.stagedChanges.enumerated()), id: \.element.id) { index, staged in
                            stagedChangeRow(staged)
                            if index < model.stagedChanges.count - 1 || !model.changes.isEmpty {
                                Divider().padding(.leading, 38)
                            }
                        }

                        if !model.stagedChanges.isEmpty && !model.changes.isEmpty {
                            HStack {
                                Text("本次已写入 (\(model.changes.count))")
                                    .font(.system(size: 11, weight: .semibold))
                                    .foregroundStyle(.secondary)
                                Spacer()
                            }
                            .padding(.horizontal, 14)
                            .padding(.vertical, 6)
                            .background(Color(nsColor: .windowBackgroundColor).opacity(0.45))
                            Divider()
                        }

                        ForEach(Array(model.changes.enumerated()), id: \.element.id) { index, change in
                            appliedChangeRow(change)
                            if index < model.changes.count - 1 {
                                Divider().padding(.leading, 14)
                            }
                        }
                    }
                }
            }
        }
    }

    private var stagedToolbar: some View {
        let allSelected = !model.stagedChanges.isEmpty
            && model.selectedStagedCount == model.stagedChanges.count
        let selectedItems = model.stagedChanges.filter(\.isSelected)

        return HStack(spacing: 10) {
            Button {
                model.setAllStagedSelected(!allSelected)
            } label: {
                HStack(spacing: 5) {
                    Image(systemName: allSelected ? "checkmark.square.fill" : "square")
                        .foregroundStyle(allSelected ? Color.accentColor : Color.secondary)
                    Text(allSelected ? "取消全选" : "全选 (\(model.stagedChanges.count))")
                }
                .font(.system(size: 11.5, weight: .medium))
            }
            .buttonStyle(.plain)

            Spacer()

            if !selectedItems.isEmpty {
                Button("忽略所选 (\(selectedItems.count))") {
                    model.ignoreStagedItems(selectedItems)
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
                .disabled(model.isRunning)
            }

            Button("确认修改所选 (\(model.selectedStagedCount))") {
                Task { await model.applySelectedStagedChanges() }
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.small)
            .disabled(model.isRunning || model.selectedStagedCount == 0)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 8)
        .background(Color(nsColor: .windowBackgroundColor).opacity(0.5))
    }

    private func stagedChangeRow(_ staged: StagedChange) -> some View {
        let change = staged.display
        return HStack(alignment: .center, spacing: 10) {
            Button {
                model.toggleStagedSelection(staged.id)
            } label: {
                Image(systemName: staged.isSelected ? "checkmark.square.fill" : "square")
                    .font(.system(size: 14))
                    .foregroundStyle(staged.isSelected ? Color.accentColor : Color.secondary.opacity(0.65))
            }
            .buttonStyle(.plain)

            Button {
                editingTarget = EditingTarget(staged: staged)
            } label: {
                diffSummaryContent(change: change, badge: staged.storefrontLabel)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            HStack(spacing: 8) {
                Button("调整") {
                    editingTarget = EditingTarget(staged: staged)
                }
                .font(.system(size: 11, weight: .medium))
                .buttonStyle(.plain)
                .foregroundStyle(Color.accentColor)

                Button("忽略") {
                    model.ignoreStagedItems([staged])
                }
                .font(.system(size: 11))
                .buttonStyle(.plain)
                .foregroundStyle(.secondary)
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 9)
    }

    private func appliedChangeRow(_ change: DisplayChange) -> some View {
        HStack(alignment: .center, spacing: 10) {
            diffSummaryContent(change: change, badge: change.storefrontLabel)
                .frame(maxWidth: .infinity, alignment: .leading)

            if change.backupEntry != nil {
                Button("还原此曲") {
                    Task { await model.revertSingleChange(change) }
                }
                .buttonStyle(.bordered)
                .controlSize(.mini)
                .disabled(model.isRunning)
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
    }

    private func diffSummaryContent(change: DisplayChange, badge: String?) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                if change.oldTitle != change.newTitle {
                    Text(change.oldTitle)
                        .font(.system(size: 12.5))
                        .foregroundStyle(.secondary)
                        .strikethrough(true, color: .secondary.opacity(0.6))
                        .lineLimit(1)
                    Image(systemName: "arrow.right")
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(.tertiary)
                    Text(change.newTitle)
                        .font(.system(size: 13, weight: .semibold))
                        .lineLimit(1)
                } else {
                    Text(change.newTitle)
                        .font(.system(size: 13, weight: .semibold))
                        .lineLimit(1)
                }

                if let badge, !badge.isEmpty {
                    Text(badge)
                        .font(.system(size: 9.5, weight: .medium))
                        .foregroundStyle(.secondary)
                        .padding(.horizontal, 5)
                        .padding(.vertical, 1.5)
                        .background(Color.primary.opacity(0.06), in: Capsule())
                }
            }

            HStack(spacing: 12) {
                if change.oldAlbum != change.newAlbum {
                    Label("\(change.oldAlbum) → \(change.newAlbum)", systemImage: "square.stack")
                } else if !change.newAlbum.isEmpty {
                    Label(change.newAlbum, systemImage: "square.stack")
                        .foregroundStyle(.tertiary)
                }
                if change.oldArtist != change.newArtist {
                    Label("\(change.oldArtist) → \(change.newArtist)", systemImage: "person")
                } else if !change.newArtist.isEmpty {
                    Label(change.newArtist, systemImage: "person")
                        .foregroundStyle(.tertiary)
                }
            }
            .font(.system(size: 11))
            .foregroundStyle(.secondary)
            .lineLimit(1)
        }
    }

    @ViewBuilder
    private func tracksListView(
        tracks: [TrackSnapshot],
        emptySymbol: String,
        emptyTitle: String,
        emptySubtitle: String
    ) -> some View {
        if tracks.isEmpty {
            emptyStateView(
                symbol: emptySymbol,
                tint: .secondary,
                title: emptyTitle,
                subtitle: emptySubtitle
            )
        } else {
            let trackIDs = Set(tracks.map(\.persistentID))
            let selectedInList = tracks.filter { selectedTrackIDs.contains($0.persistentID) }
            let allSelected = !tracks.isEmpty && selectedInList.count == tracks.count

            VStack(spacing: 0) {
                HStack(spacing: 10) {
                    Button {
                        if allSelected {
                            selectedTrackIDs.subtract(trackIDs)
                        } else {
                            selectedTrackIDs.formUnion(trackIDs)
                        }
                    } label: {
                        HStack(spacing: 5) {
                            Image(systemName: allSelected ? "checkmark.square.fill" : "square")
                                .foregroundStyle(allSelected ? Color.accentColor : Color.secondary)
                            Text(allSelected ? "取消全选" : "全选 (\(tracks.count))")
                        }
                        .font(.system(size: 11.5, weight: .medium))
                    }
                    .buttonStyle(.plain)

                    Spacer()

                    if !selectedInList.isEmpty {
                        Button("忽略所选 (\(selectedInList.count))") {
                            model.ignoreTracks(selectedInList)
                            selectedTrackIDs.subtract(selectedInList.map(\.persistentID))
                        }
                        .buttonStyle(.borderedProminent)
                        .controlSize(.small)
                    }

                    Button("全部保持原样并忽略") {
                        model.ignoreTracks(tracks)
                        selectedTrackIDs.subtract(trackIDs)
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 8)
                .background(Color(nsColor: .windowBackgroundColor).opacity(0.5))

                Divider()

                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 0) {
                        ForEach(Array(tracks.enumerated()), id: \.element.id) { index, track in
                            let isSelected = selectedTrackIDs.contains(track.persistentID)
                            HStack(alignment: .center, spacing: 10) {
                                Button {
                                    if isSelected {
                                        selectedTrackIDs.remove(track.persistentID)
                                    } else {
                                        selectedTrackIDs.insert(track.persistentID)
                                    }
                                } label: {
                                    Image(systemName: isSelected ? "checkmark.square.fill" : "square")
                                        .font(.system(size: 14))
                                        .foregroundStyle(isSelected ? Color.accentColor : Color.secondary.opacity(0.65))
                                }
                                .buttonStyle(.plain)

                                Button {
                                    editingTarget = EditingTarget(track: track)
                                } label: {
                                    HStack(alignment: .center, spacing: 10) {
                                        VStack(alignment: .leading, spacing: 3) {
                                            Text(track.name)
                                                .font(.system(size: 13, weight: .medium))
                                                .foregroundStyle(.primary)
                                                .lineLimit(1)
                                            Text("\(track.artist) · \(track.album)")
                                                .font(.system(size: 11.5))
                                                .foregroundStyle(.secondary)
                                                .lineLimit(1)
                                        }
                                        Spacer()
                                        if track.trackNumber > 0 {
                                            Text(track.position)
                                                .font(.system(size: 11).monospacedDigit())
                                                .foregroundStyle(.tertiary)
                                        }
                                        Text("处理")
                                            .font(.system(size: 11, weight: .medium))
                                            .foregroundStyle(Color.accentColor)
                                        Image(systemName: "chevron.right")
                                            .font(.system(size: 10, weight: .semibold))
                                            .foregroundStyle(.tertiary)
                                    }
                                    .contentShape(Rectangle())
                                }
                                .buttonStyle(.plain)
                            }
                            .padding(.horizontal, 14)
                            .padding(.vertical, 9)
                            if index < tracks.count - 1 {
                                Divider().padding(.leading, 38)
                            }
                        }
                    }
                }
            }
        }
    }

    @ViewBuilder
    private var historyListView: some View {
        if model.history.isEmpty {
            emptyStateView(
                symbol: "clock.arrow.circlepath",
                tint: .secondary,
                title: "暂无手动处理历史",
                subtitle: "手动修改或忽略过的歌曲会保存在这里，后续自动扫描不再提示，也可随时单曲还原或重新编辑。"
            )
        } else {
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 0) {
                    ForEach(Array(model.history.enumerated()), id: \.element.id) { index, record in
                        HStack(alignment: .center, spacing: 10) {
                            Button {
                                editingTarget = EditingTarget(track: model.snapshot(from: record))
                            } label: {
                                VStack(alignment: .leading, spacing: 4) {
                                    HStack(spacing: 6) {
                                        Text(record.newTitle)
                                            .font(.system(size: 13, weight: .medium))
                                            .foregroundStyle(.primary)
                                            .lineLimit(1)
                                        Text(record.action)
                                            .font(.system(size: 10, weight: .medium))
                                            .foregroundStyle(record.action == "保持原样" ? Color.secondary : Color.green)
                                            .padding(.horizontal, 6)
                                            .padding(.vertical, 2)
                                            .background(
                                                (record.action == "保持原样" ? Color.secondary : Color.green).opacity(0.12),
                                                in: Capsule()
                                            )
                                    }
                                    if record.hasMetadataChange {
                                        Text("原：\(record.oldTitle) · \(record.oldAlbum)")
                                            .font(.system(size: 11))
                                            .foregroundStyle(.secondary)
                                            .lineLimit(1)
                                    } else {
                                        Text("\(record.newArtist) · \(record.newAlbum)")
                                            .font(.system(size: 11))
                                            .foregroundStyle(.secondary)
                                            .lineLimit(1)
                                    }
                                }
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)

                            VStack(alignment: .trailing, spacing: 4) {
                                Text(record.date.formatted(.dateTime.month().day().hour().minute()))
                                    .font(.system(size: 10.5).monospacedDigit())
                                    .foregroundStyle(.tertiary)
                                HStack(spacing: 8) {
                                    Button("修改") {
                                        editingTarget = EditingTarget(track: model.snapshot(from: record))
                                    }
                                    .font(.system(size: 11, weight: .medium))
                                    .buttonStyle(.plain)
                                    .foregroundStyle(Color.accentColor)

                                    if record.hasMetadataChange {
                                        Button("还原原信息") {
                                            Task { await model.revertHistoryRecord(record) }
                                        }
                                        .font(.system(size: 11))
                                        .buttonStyle(.plain)
                                        .foregroundStyle(.orange)
                                        .disabled(model.isRunning)
                                    } else {
                                        Button("恢复扫描") {
                                            model.restoreFromHistory(record)
                                        }
                                        .font(.system(size: 11))
                                        .buttonStyle(.plain)
                                        .foregroundStyle(.secondary)
                                    }
                                }
                            }
                        }
                        .padding(.horizontal, 14)
                        .padding(.vertical, 9)
                        if index < model.history.count - 1 {
                            Divider().padding(.leading, 14)
                        }
                    }
                }
            }
        }
    }

    private func emptyStateView(
        symbol: String,
        tint: Color,
        title: String,
        subtitle: String
    ) -> some View {
        VStack(spacing: 8) {
            Image(systemName: symbol)
                .font(.system(size: 28, weight: .light))
                .foregroundStyle(tint)
            Text(title)
                .font(.system(size: 13.5, weight: .medium))
            Text(subtitle)
                .font(.system(size: 11.5))
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .frame(maxWidth: 400)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding(24)
    }

    private var footerBar: some View {
        HStack(spacing: 10) {
            Button {
                Task { await model.undoLastRun() }
            } label: {
                Label("撤销上次修改", systemImage: "arrow.uturn.backward")
            }
            .buttonStyle(.bordered)
            .disabled(model.isRunning || !model.canUndo)

            Button {
                showAlbumPicker = true
            } label: {
                Label("选择专辑…", systemImage: "square.stack")
            }
            .buttonStyle(.bordered)
            .disabled(model.isRunning)

            Spacer()

            if model.isRunning {
                Button(role: .destructive) {
                    model.cancelScan()
                } label: {
                    Label("停止扫描", systemImage: "stop.fill")
                }
                .buttonStyle(.bordered)
            } else {
                Menu {
                    Button {
                        model.startScan(scope: .musicSelection)
                    } label: {
                        Label("检查“音乐”当前选中项", systemImage: "cursorarrow.rays")
                    }

                    Button {
                        showAlbumPicker = true
                    } label: {
                        Label("选择指定专辑检查…", systemImage: "square.stack")
                    }

                    Divider()

                    Button {
                        model.startScan(scope: .fullLibrary(includeIgnored: false))
                    } label: {
                        Label("全库扫描（含早期添加曲目）", systemImage: "books.vertical")
                    }

                    Button {
                        model.startScan(scope: .fullLibrary(includeIgnored: true))
                    } label: {
                        Label("全库深度扫描（包含已忽略项）", systemImage: "arrow.triangle.2.circlepath")
                    }
                } label: {
                    Label("更多扫描", systemImage: "ellipsis.circle")
                }
                .menuStyle(.borderedButton)
                .fixedSize()

                Button {
                    model.startScan(scope: .incremental)
                } label: {
                    Label("检查新增", systemImage: "arrow.clockwise")
                }
                .buttonStyle(.borderedProminent)
            }
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 12)
        .background(Color(nsColor: .windowBackgroundColor))
    }
}

private enum AlbumSortOrder: String, CaseIterable, Identifiable {
    case recent = "最近添加"
    case artist = "按艺人"
    case album = "按专辑"

    var id: String { rawValue }
}

private struct AlbumPickerSheet: View {
    @ObservedObject var model: AppModel
    @Environment(\.dismiss) private var dismiss

    @State private var searchText = ""
    @State private var sortOrder: AlbumSortOrder = .recent
    @State private var selectedAlbumIDs: Set<String> = []

    private var filteredAlbums: [LibraryAlbumSummary] {
        let matched = model.libraryAlbums.filter { $0.matchesSearch(searchText) }
        switch sortOrder {
        case .recent:
            return matched.sorted {
                if $0.latestDateAdded != $1.latestDateAdded {
                    return $0.latestDateAdded > $1.latestDateAdded
                }
                return $0.displayAlbum.localizedStandardCompare($1.displayAlbum) == .orderedAscending
            }
        case .artist:
            return matched.sorted {
                let cmp = $0.displayArtist.localizedStandardCompare($1.displayArtist)
                if cmp != .orderedSame { return cmp == .orderedAscending }
                return $0.displayAlbum.localizedStandardCompare($1.displayAlbum) == .orderedAscending
            }
        case .album:
            return matched.sorted {
                $0.displayAlbum.localizedStandardCompare($1.displayAlbum) == .orderedAscending
            }
        }
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack(alignment: .center, spacing: 12) {
                VStack(alignment: .leading, spacing: 3) {
                    Text("选择专辑进行核对")
                        .font(.system(size: 16, weight: .semibold))
                    Text("支持搜索专辑名、艺人或曲目名称，可多选早期添加的任意专辑")
                        .font(.system(size: 11.5))
                        .foregroundStyle(.secondary)
                }
                Spacer()
                Button {
                    dismiss()
                } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 11, weight: .semibold))
                        .frame(width: 26, height: 26)
                        .background(Color.primary.opacity(0.08), in: Circle())
                }
                .buttonStyle(.plain)
            }
            .padding(.horizontal, 18)
            .padding(.vertical, 14)

            Divider()

            HStack(spacing: 10) {
                HStack(spacing: 6) {
                    Image(systemName: "magnifyingglass")
                        .font(.system(size: 12))
                        .foregroundStyle(.secondary)
                    TextField("搜索专辑、艺人或包含的歌曲名…", text: $searchText)
                        .textFieldStyle(.plain)
                        .font(.system(size: 12.5))
                    if !searchText.isEmpty {
                        Button {
                            searchText = ""
                        } label: {
                            Image(systemName: "xmark.circle.fill")
                                .font(.system(size: 12))
                                .foregroundStyle(.tertiary)
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, 9)
                .padding(.vertical, 6)
                .background(Color(nsColor: .controlBackgroundColor), in: RoundedRectangle(cornerRadius: 7, style: .continuous))
                .overlay {
                    RoundedRectangle(cornerRadius: 7, style: .continuous)
                        .stroke(Color(nsColor: .separatorColor).opacity(0.6), lineWidth: 1)
                }

                Picker("", selection: $sortOrder) {
                    ForEach(AlbumSortOrder.allCases) { order in
                        Text(order.rawValue).tag(order)
                    }
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .frame(width: 190)
            }
            .padding(.horizontal, 18)
            .padding(.vertical, 10)

            Divider()

            Group {
                if model.isLoadingAlbums && model.libraryAlbums.isEmpty {
                    VStack(spacing: 10) {
                        ProgressView()
                            .controlSize(.regular)
                        Text("正在读取 Apple Music 资料库专辑…")
                            .font(.system(size: 12.5))
                            .foregroundStyle(.secondary)
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else if filteredAlbums.isEmpty {
                    VStack(spacing: 8) {
                        Image(systemName: "square.stack")
                            .font(.system(size: 26, weight: .light))
                            .foregroundStyle(.secondary)
                        Text(searchText.isEmpty ? "资料库中暂无专辑" : "没有匹配的专辑")
                            .font(.system(size: 13, weight: .medium))
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else {
                    let visibleIDs = Set(filteredAlbums.map(\.id))
                    let allVisibleSelected = !filteredAlbums.isEmpty
                        && visibleIDs.isSubset(of: selectedAlbumIDs)

                    VStack(spacing: 0) {
                        HStack {
                            Button {
                                if allVisibleSelected {
                                    selectedAlbumIDs.subtract(visibleIDs)
                                } else {
                                    selectedAlbumIDs.formUnion(visibleIDs)
                                }
                            } label: {
                                HStack(spacing: 5) {
                                    Image(systemName: allVisibleSelected ? "checkmark.square.fill" : "square")
                                        .foregroundStyle(allVisibleSelected ? Color.accentColor : Color.secondary)
                                    Text(allVisibleSelected ? "取消全选当前列表" : "全选当前列表 (\(filteredAlbums.count))")
                                }
                                .font(.system(size: 11.5, weight: .medium))
                            }
                            .buttonStyle(.plain)

                            Spacer()

                            if !selectedAlbumIDs.isEmpty {
                                Button("清空已选 (\(selectedAlbumIDs.count))") {
                                    selectedAlbumIDs.removeAll()
                                }
                                .font(.system(size: 11))
                                .buttonStyle(.plain)
                                .foregroundStyle(.secondary)
                            }
                        }
                        .padding(.horizontal, 18)
                        .padding(.vertical, 7)
                        .background(Color(nsColor: .controlBackgroundColor).opacity(0.6))

                        Divider()

                        ScrollView {
                            LazyVStack(alignment: .leading, spacing: 0) {
                                ForEach(Array(filteredAlbums.enumerated()), id: \.element.id) { index, album in
                                    let isSelected = selectedAlbumIDs.contains(album.id)
                                    HStack(spacing: 10) {
                                        Button {
                                            toggle(album.id)
                                        } label: {
                                            HStack(spacing: 10) {
                                                Image(systemName: isSelected ? "checkmark.square.fill" : "square")
                                                    .font(.system(size: 14))
                                                    .foregroundStyle(isSelected ? Color.accentColor : Color.secondary.opacity(0.65))

                                                VStack(alignment: .leading, spacing: 2) {
                                                    Text(album.displayAlbum)
                                                        .font(.system(size: 13, weight: .medium))
                                                        .foregroundStyle(.primary)
                                                        .lineLimit(1)
                                                    Text(album.displayArtist)
                                                        .font(.system(size: 11.5))
                                                        .foregroundStyle(.secondary)
                                                        .lineLimit(1)
                                                }
                                                Spacer()
                                                Text("\(album.trackCount) 首")
                                                    .font(.system(size: 11).monospacedDigit())
                                                    .foregroundStyle(.secondary)
                                                    .padding(.horizontal, 7)
                                                    .padding(.vertical, 2)
                                                    .background(Color.primary.opacity(0.06), in: Capsule())
                                            }
                                            .contentShape(Rectangle())
                                        }
                                        .buttonStyle(.plain)

                                        Button("直接核对") {
                                            model.scanSelectedAlbums([album])
                                            dismiss()
                                        }
                                        .buttonStyle(.bordered)
                                        .controlSize(.mini)
                                    }
                                    .padding(.horizontal, 18)
                                    .padding(.vertical, 8)
                                    if index < filteredAlbums.count - 1 {
                                        Divider().padding(.leading, 42)
                                    }
                                }
                            }
                        }
                    }
                }
            }

            Divider()

            let chosenAlbums = model.libraryAlbums.filter { selectedAlbumIDs.contains($0.id) }
            let totalTracks = chosenAlbums.reduce(0) { $0 + $1.trackCount }

            HStack(spacing: 10) {
                Button {
                    Task { await model.loadLibraryAlbums() }
                } label: {
                    Label("刷新列表", systemImage: "arrow.clockwise")
                }
                .buttonStyle(.bordered)
                .disabled(model.isLoadingAlbums)

                if !chosenAlbums.isEmpty {
                    Text("已选 \(chosenAlbums.count) 张专辑 · 共 \(totalTracks) 首")
                        .font(.system(size: 11.5).monospacedDigit())
                        .foregroundStyle(.secondary)
                }

                Spacer()

                Button("取消") {
                    dismiss()
                }
                .buttonStyle(.bordered)

                Button("开始核对所选 (\(chosenAlbums.count))") {
                    model.scanSelectedAlbums(chosenAlbums)
                    dismiss()
                }
                .buttonStyle(.borderedProminent)
                .disabled(chosenAlbums.isEmpty)
            }
            .padding(.horizontal, 18)
            .padding(.vertical, 12)
        }
        .frame(width: 580, height: 520)
        .background(Color(nsColor: .windowBackgroundColor))
        .task {
            if model.libraryAlbums.isEmpty {
                await model.loadLibraryAlbums()
            }
        }
    }

    private func toggle(_ id: String) {
        if selectedAlbumIDs.contains(id) {
            selectedAlbumIDs.remove(id)
        } else {
            selectedAlbumIDs.insert(id)
        }
    }
}

private struct TrackResolutionSheet: View {
    @ObservedObject var model: AppModel
    let target: EditingTarget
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

    init(model: AppModel, target: EditingTarget) {
        self.model = model
        self.target = target
        _titleDraft = State(initialValue: target.initialTitle)
        _albumDraft = State(initialValue: target.initialAlbum)
        _artistDraft = State(initialValue: target.initialArtist)
        _albumArtistDraft = State(initialValue: target.initialAlbumArtist)
        _searchQuery = State(
            initialValue: "\(target.track.artist) \(target.track.name)"
                .trimmingCharacters(in: .whitespaces)
        )
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack(alignment: .center, spacing: 12) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(target.isStagedPreview ? "调整待确认歌曲信息" : "处理歌曲信息")
                        .font(.system(size: 16, weight: .semibold))
                    Text("原信息：\(track.name) · \(track.artist) · \(track.album) · \(durationLabel(track.duration))")
                        .font(.system(size: 11.5).monospacedDigit())
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
                Spacer()
                Button {
                    dismiss()
                } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 11, weight: .semibold))
                        .frame(width: 26, height: 26)
                        .background(Color.primary.opacity(0.08), in: Circle())
                }
                .buttonStyle(.plain)
            }
            .padding(.horizontal, 18)
            .padding(.vertical, 14)

            Divider()

            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    VStack(alignment: .leading, spacing: 8) {
                        HStack {
                            Text(isApplyingAlbum ? "正在拉取完整专辑曲目表并批量匹配…" : "在线候选匹配")
                                .font(.system(size: 12.5, weight: .semibold))
                            Spacer()
                            if isLoadingCandidates || isApplyingAlbum {
                                ProgressView()
                                    .controlSize(.small)
                                    .scaleEffect(0.7)
                            }
                        }

                        HStack(spacing: 8) {
                            TextField("输入歌名、艺人或专辑重新搜索…", text: $searchQuery)
                                .textFieldStyle(.roundedBorder)
                                .onSubmit {
                                    Task { await loadCandidates(custom: searchQuery) }
                                }
                            Button("搜索") {
                                Task { await loadCandidates(custom: searchQuery) }
                            }
                            .buttonStyle(.bordered)
                            .disabled(isLoadingCandidates)
                        }

                        Group {
                            if isLoadingCandidates && candidates.isEmpty {
                                HStack(spacing: 8) {
                                    ProgressView().controlSize(.small)
                                    Text("正在从在线曲库查找候选…")
                                        .font(.system(size: 12))
                                        .foregroundStyle(.secondary)
                                }
                                .frame(maxWidth: .infinity, minHeight: 84)
                            } else if candidates.isEmpty {
                                Text("未找到在线候选，可以直接在下方手动修改，或点击左下角“保持原样并忽略”。")
                                    .font(.system(size: 12))
                                    .foregroundStyle(.secondary)
                                    .frame(maxWidth: .infinity, minHeight: 64)
                                    .padding(.horizontal, 12)
                            } else {
                                VStack(spacing: 0) {
                                    ForEach(Array(candidates.enumerated()), id: \.element.id) { index, option in
                                        HStack(alignment: .center, spacing: 10) {
                                            VStack(alignment: .leading, spacing: 3) {
                                                HStack(spacing: 6) {
                                                    Text(option.trackName)
                                                        .font(.system(size: 12.5, weight: .medium))
                                                        .lineLimit(1)
                                                    Text(option.storefrontLabel)
                                                        .font(.system(size: 9.5, weight: .medium))
                                                        .foregroundStyle(.secondary)
                                                        .padding(.horizontal, 5)
                                                        .padding(.vertical, 1.5)
                                                        .background(Color.primary.opacity(0.06), in: Capsule())
                                                }
                                                HStack(spacing: 6) {
                                                    Text("\(option.artistName) · \(option.collectionName)")
                                                        .lineLimit(1)
                                                    if let sec = option.durationSeconds {
                                                        Text("· \(durationLabel(sec))")
                                                            .monospacedDigit()
                                                    }
                                                }
                                                .font(.system(size: 11))
                                                .foregroundStyle(.secondary)
                                            }
                                            Spacer()
                                            if option.collectionId != nil && sameAlbumCount >= 2 {
                                                Button("套用整专 (\(sameAlbumCount)首)") {
                                                    Task {
                                                        isApplyingAlbum = true
                                                        let ok = await model.applyCandidateAlbum(option, for: track)
                                                        isApplyingAlbum = false
                                                        if ok { dismiss() }
                                                    }
                                                }
                                                .buttonStyle(.bordered)
                                                .tint(.accentColor)
                                                .controlSize(.small)
                                                .disabled(isSaving || isApplyingAlbum)
                                                .help("拉取「\(option.collectionName)」完整曲目表，按碟号、曲序与时长一次性匹配本专辑全部 \(sameAlbumCount) 首歌曲并放入待确认列表")
                                            }

                                            Button("填入") {
                                                titleDraft = option.trackName
                                                albumDraft = option.collectionName
                                                artistDraft = option.artistName
                                            }
                                            .buttonStyle(.bordered)
                                            .controlSize(.small)
                                            .disabled(isSaving || isApplyingAlbum)

                                            if target.isStagedPreview {
                                                Button("选用此候选") {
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
                                                .buttonStyle(.borderedProminent)
                                                .controlSize(.small)
                                            } else {
                                                Button("直接应用") {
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
                                                .buttonStyle(.borderedProminent)
                                                .controlSize(.small)
                                                .disabled(isSaving)
                                            }
                                        }
                                        .padding(.horizontal, 12)
                                        .padding(.vertical, 8)
                                        if index < candidates.count - 1 {
                                            Divider().padding(.leading, 12)
                                        }
                                    }
                                }
                            }
                        }
                        .background(Color(nsColor: .controlBackgroundColor), in: RoundedRectangle(cornerRadius: 9, style: .continuous))
                        .overlay {
                            RoundedRectangle(cornerRadius: 9, style: .continuous)
                                .stroke(Color(nsColor: .separatorColor).opacity(0.55), lineWidth: 1)
                        }
                    }

                    VStack(alignment: .leading, spacing: 10) {
                        Text("手动修改元数据")
                            .font(.system(size: 12.5, weight: .semibold))

                        VStack(spacing: 10) {
                            fieldRow("歌曲名称", text: $titleDraft)
                            fieldRow("专辑名称", text: $albumDraft)
                            fieldRow("艺人", text: $artistDraft)
                            fieldRow("专辑艺人", text: $albumArtistDraft)
                        }
                        .padding(12)
                        .background(Color(nsColor: .controlBackgroundColor), in: RoundedRectangle(cornerRadius: 9, style: .continuous))
                        .overlay {
                            RoundedRectangle(cornerRadius: 9, style: .continuous)
                                .stroke(Color(nsColor: .separatorColor).opacity(0.55), lineWidth: 1)
                        }
                    }
                }
                .padding(18)
            }

            Divider()

            HStack(spacing: 10) {
                Button("保持原样并忽略") {
                    Task {
                        isSaving = true
                        await model.ignoreTrack(track)
                        isSaving = false
                        dismiss()
                    }
                }
                .buttonStyle(.bordered)
                .disabled(isSaving)

                Spacer()

                Button("取消") {
                    dismiss()
                }
                .buttonStyle(.bordered)
                .disabled(isSaving)

                if target.isStagedPreview {
                    Button("立即写入此曲") {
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
                    .buttonStyle(.bordered)
                    .disabled(isSaving)

                    Button("更新待确认项") {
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
                    .buttonStyle(.borderedProminent)
                    .disabled(isSaving)
                } else {
                    Button("保存修改并记录") {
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
                    .buttonStyle(.borderedProminent)
                    .disabled(isSaving)
                }
            }
            .padding(.horizontal, 18)
            .padding(.vertical, 12)
        }
        .frame(width: 650, height: 570)
        .background(Color(nsColor: .windowBackgroundColor))
        .task {
            await loadCandidates(custom: nil)
        }
    }

    private func fieldRow(_ label: String, text: Binding<String>) -> some View {
        HStack(spacing: 10) {
            Text(label)
                .font(.system(size: 12))
                .foregroundStyle(.secondary)
                .frame(width: 62, alignment: .trailing)
            TextField(label, text: text)
                .textFieldStyle(.roundedBorder)
        }
    }

    private func loadCandidates(custom: String?) async {
        isLoadingCandidates = true
        candidates = await model.fetchCandidates(for: track, customQuery: custom)
        isLoadingCandidates = false
    }

    private func durationLabel(_ seconds: Double) -> String {
        guard seconds.isFinite, seconds > 0 else { return "--:--" }
        let total = Int(seconds.rounded())
        return String(format: "%d:%02d", total / 60, total % 60)
    }
}
