import AppKit
import SwiftUI

private enum ResultTab: String, CaseIterable, Identifiable {
    case changes = "本次更改"
    case attention = "需要处理"
    case kept = "已正确 / 保留"
    case history = "历史记录"

    var id: String { rawValue }
}

struct ContentView: View {
    @StateObject private var model = AppModel()
    @State private var selectedTab: ResultTab = .changes
    @State private var editingTrack: TrackSnapshot?
    @State private var selectedTrackIDs: Set<String> = []

    var body: some View {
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
        .task {
            await model.startIfNeeded()
        }
        .onChange(of: model.isRunning) { _, running in
            guard !running else { return }
            if !model.changes.isEmpty {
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
        .sheet(item: $editingTrack) { track in
            TrackResolutionSheet(model: model, track: track)
        }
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
                Text("自动检查新增歌曲，并联网核对官方名称与专辑")
                    .font(.system(size: 12))
                    .foregroundStyle(.secondary)
            }

            Spacer()

            statusBadge
        }
        .padding(.horizontal, 20)
        .padding(.top, 26)
        .padding(.bottom, 14)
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
            HStack(alignment: .firstTextBaseline) {
                Text(model.status)
                    .font(.system(size: 13, weight: .medium))
                    .lineLimit(1)
                Spacer()
                Text("\(Int((model.progress * 100).rounded()))%")
                    .font(.system(size: 11.5, weight: .medium).monospacedDigit())
                    .foregroundStyle(.secondary)
            }

            ProgressView(value: model.progress)
                .progressViewStyle(.linear)

            HStack(spacing: 10) {
                metricTile(
                    title: "新增扫描",
                    value: model.checkedCount,
                    tint: .primary
                )
                metricTile(
                    title: "本次修正",
                    value: model.changedCount,
                    tint: model.changedCount > 0 ? .green : .secondary
                )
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

    private var tabbedResultsSection: some View {
        VStack(spacing: 10) {
            Picker("", selection: $selectedTab) {
                Text("本次更改 (\(model.changes.count))").tag(ResultTab.changes)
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
        if model.changes.isEmpty {
            emptyStateView(
                symbol: model.isRunning ? "hourglass" : "checkmark.circle",
                tint: model.isRunning ? .secondary : .green,
                title: model.isRunning ? "正在核对曲库信息…" : "本次没有名称修改",
                subtitle: model.isRunning
                    ? "正在与在线曲库比对曲序、时长与专辑封面。"
                    : "所有可确认的曲目名称与专辑信息均已符合官方格式。"
            )
        } else {
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 0) {
                    ForEach(Array(model.changes.enumerated()), id: \.element.id) { index, change in
                        VStack(alignment: .leading, spacing: 5) {
                            if change.oldTitle != change.newTitle {
                                HStack(alignment: .firstTextBaseline, spacing: 6) {
                                    Text(change.oldTitle)
                                        .font(.system(size: 12.5))
                                        .foregroundStyle(.secondary)
                                        .strikethrough(true, color: .secondary.opacity(0.6))
                                    Image(systemName: "arrow.right")
                                        .font(.system(size: 10, weight: .semibold))
                                        .foregroundStyle(.tertiary)
                                    Text(change.newTitle)
                                        .font(.system(size: 13, weight: .semibold))
                                }
                            } else {
                                Text(change.newTitle)
                                    .font(.system(size: 13, weight: .semibold))
                            }

                            HStack(spacing: 12) {
                                if change.oldAlbum != change.newAlbum {
                                    Label("\(change.oldAlbum) → \(change.newAlbum)", systemImage: "square.stack")
                                }
                                if change.oldArtist != change.newArtist {
                                    Label("\(change.oldArtist) → \(change.newArtist)", systemImage: "person")
                                }
                            }
                            .font(.system(size: 11))
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                        }
                        .padding(.horizontal, 14)
                        .padding(.vertical, 10)
                        if index < model.changes.count - 1 {
                            Divider().padding(.leading, 14)
                        }
                    }
                }
            }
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
                                    editingTrack = track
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
                subtitle: "手动修改或忽略过的歌曲会保存在这里，后续扫描不再提示，但随时可以点开重新修改。"
            )
        } else {
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 0) {
                    ForEach(Array(model.history.enumerated()), id: \.element.id) { index, record in
                        HStack(alignment: .center, spacing: 10) {
                            Button {
                                editingTrack = model.snapshot(from: record)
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
                                    if record.oldTitle != record.newTitle || record.oldAlbum != record.newAlbum {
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
                                        editingTrack = model.snapshot(from: record)
                                    }
                                    .font(.system(size: 11, weight: .medium))
                                    .buttonStyle(.plain)
                                    .foregroundStyle(Color.accentColor)

                                    Button("恢复扫描") {
                                        model.restoreFromHistory(record)
                                    }
                                    .font(.system(size: 11))
                                    .buttonStyle(.plain)
                                    .foregroundStyle(.secondary)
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
                .frame(maxWidth: 360)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding(24)
    }

    private var footerBar: some View {
        HStack {
            Button {
                Task { await model.undoLastRun() }
            } label: {
                Label("撤销上次修改", systemImage: "arrow.uturn.backward")
            }
            .buttonStyle(.bordered)
            .disabled(model.isRunning || !model.canUndo)

            Spacer()

            Button {
                Task { await model.run() }
            } label: {
                Label("再次检查", systemImage: "arrow.clockwise")
            }
            .buttonStyle(.borderedProminent)
            .disabled(model.isRunning)
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 12)
        .background(Color(nsColor: .windowBackgroundColor))
    }
}

private struct TrackResolutionSheet: View {
    @ObservedObject var model: AppModel
    let track: TrackSnapshot
    @Environment(\.dismiss) private var dismiss

    @State private var titleDraft: String
    @State private var albumDraft: String
    @State private var artistDraft: String
    @State private var albumArtistDraft: String
    @State private var searchQuery: String
    @State private var candidates: [CandidateOption] = []
    @State private var isLoadingCandidates = false
    @State private var isSaving = false

    init(model: AppModel, track: TrackSnapshot) {
        self.model = model
        self.track = track
        _titleDraft = State(initialValue: track.name)
        _albumDraft = State(initialValue: track.album)
        _artistDraft = State(initialValue: track.artist)
        _albumArtistDraft = State(initialValue: track.albumArtist)
        _searchQuery = State(initialValue: "\(track.artist) \(track.name)".trimmingCharacters(in: .whitespaces))
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack(alignment: .center, spacing: 12) {
                VStack(alignment: .leading, spacing: 3) {
                    Text("处理歌曲信息")
                        .font(.system(size: 16, weight: .semibold))
                    Text("\(track.name) · \(track.artist) · \(durationLabel(track.duration))")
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
                            Text("在线候选匹配")
                                .font(.system(size: 12.5, weight: .semibold))
                            Spacer()
                            if isLoadingCandidates {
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
                                            Button("填入") {
                                                titleDraft = option.trackName
                                                albumDraft = option.collectionName
                                                artistDraft = option.artistName
                                            }
                                            .buttonStyle(.bordered)
                                            .controlSize(.small)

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

                Button("保存修改并忽略") {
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
            .padding(.horizontal, 18)
            .padding(.vertical, 12)
        }
        .frame(width: 600, height: 560)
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
