import Combine
import Foundation

@MainActor
final class AppModel: ObservableObject {
    @Published var isRunning = false
    @Published var status = "准备检查新增歌曲…"
    @Published var progress = 0.0
    @Published var activeScope: ScanScope = .incremental
    @Published var requireConfirmation = true
    @Published var checkedCount = 0
    @Published var changedCount = 0
    @Published var skippedCount = 0
    @Published var stagedChanges: [StagedChange] = []
    @Published var changes: [DisplayChange] = []
    @Published var unresolvedTracks: [TrackSnapshot] = []
    @Published var attentionTracks: [TrackSnapshot] = []
    @Published var likelyCorrectTracks: [TrackSnapshot] = []
    @Published var history: [ManualResolutionRecord] = []
    @Published var libraryAlbums: [LibraryAlbumSummary] = []
    @Published var isLoadingAlbums = false
    @Published var errorMessage: String?
    @Published var canUndo = false

    private let storage = AppStorage()
    private lazy var music = MusicAutomation(storage: storage)
    private let client = ITunesClient()
    private let isDryRun = ProcessInfo.processInfo.arguments.contains("--dry-run")
    private var hasStarted = false
    private var scanTask: Task<Void, Never>?
    private var cachedRules: CuratedRules?

    private static let supportedAudioExtensions: Set<String> = [
        "m4a", "mp3", "flac", "wav", "aiff", "aif", "aac", "alac", "m4p", "caf", "ogg", "opus", "movpkg"
    ]

    init() {
        let state = storage.loadState()
        requireConfirmation = state.requireConfirmation
        history = storage.loadHistory()
        refreshUndoAvailability()
    }

    var selectedStagedCount: Int {
        stagedChanges.filter(\.isSelected).count
    }

    func setRequireConfirmation(_ enabled: Bool) {
        requireConfirmation = enabled
        var state = storage.loadState()
        state.requireConfirmation = enabled
        try? storage.saveState(state)
    }

    func startIfNeeded() async {
        guard !hasStarted else { return }
        hasStarted = true
        if isDryRun {
            await performScan(scope: .incremental)
        } else {
            startScan(scope: .incremental)
        }
    }

    func startScan(scope: ScanScope = .incremental) {
        guard !isRunning else { return }
        scanTask = Task { [weak self] in
            await self?.performScan(scope: scope)
        }
    }

    func cancelScan() {
        guard isRunning else { return }
        status = "正在停止扫描，保留已匹配结果…"
        scanTask?.cancel()
    }

    func loadLibraryAlbums() async {
        guard !isLoadingAlbums else { return }
        isLoadingAlbums = true
        defer { isLoadingAlbums = false }
        do {
            libraryAlbums = try await music.listAlbums()
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func scanSelectedAlbums(_ albums: [LibraryAlbumSummary]) {
        let ids = Array(Set(albums.flatMap(\.trackPersistentIDs)))
        guard !ids.isEmpty else { return }
        let label = albums.count == 1
            ? "「\(albums[0].displayAlbum)」"
            : "\(albums.count) 张选定专辑"
        startScan(scope: .selectedAlbums(persistentIDs: ids, label: label))
    }

    func handleDroppedURLs(_ urls: [URL]) {
        guard !isRunning else { return }
        let paths = Self.collectAudioPaths(from: urls)
        if paths.isEmpty {
            startScan(scope: .musicSelection)
        } else {
            startScan(scope: .droppedFiles(paths: paths))
        }
    }

    func performScan(scope: ScanScope = .incremental) async {
        guard !isRunning else { return }
        isRunning = true
        activeScope = scope
        progress = 0
        stagedChanges = []
        changes = []
        unresolvedTracks = []
        attentionTracks = []
        likelyCorrectTracks = []
        errorMessage = nil
        checkedCount = 0
        changedCount = 0
        skippedCount = 0

        defer {
            isRunning = false
            scanTask = nil
            refreshUndoAvailability()
        }

        do {
            let runStart = Date()
            var state = storage.loadState()
            let rules = try loadRules()
            cachedRules = rules

            let defaultStart = Calendar.current.date(
                byAdding: .day,
                value: -7,
                to: runStart
            ) ?? runStart
            let cutoff = state.lastSuccessfulRun ?? defaultStart

            status = readingStatusText(for: scope)
            let ignored = Set(state.ignoredPersistentIDs)
            let pending = state.pendingPersistentIDs.filter { !ignored.contains($0) }

            var rawTracks = try await music.readTracks(
                scope: scope,
                since: cutoff,
                pendingPersistentIDs: pending
            )

            // Fallback: if dropped files did not match local fileTracks (e.g. cloud tracks
            // dragged from Music.app), try reading Music.app's active selection.
            if case .droppedFiles = scope, rawTracks.isEmpty {
                let selectionFallback = (try? await music.readTracks(
                    scope: .musicSelection,
                    since: cutoff,
                    pendingPersistentIDs: []
                )) ?? []
                if !selectionFallback.isEmpty {
                    activeScope = .musicSelection
                    rawTracks = selectionFallback
                }
            }

            let tracks = rawTracks.filter { track in
                if track.isPlaceholder { return false }
                if activeScope.respectsIgnoredList && ignored.contains(track.persistentID) {
                    return false
                }
                return true
            }
            checkedCount = tracks.count

            guard !tracks.isEmpty else {
                if activeScope == .incremental && !isDryRun {
                    state.lastSuccessfulRun = runStart
                    state.pendingPersistentIDs = []
                    try storage.saveState(state)
                }
                status = emptyScanStatusText(for: scope)
                progress = 1
                return
            }

            let grouped = Dictionary(grouping: tracks) {
                let groupArtist = $0.albumArtist.isEmpty ? $0.artist : $0.albumArtist
                return "\(normalized(groupArtist))|\(normalized($0.album))"
            }
            let sortedGroups = grouped.values.sorted {
                let lhsArtist = ($0.first?.albumArtist.isEmpty == false ? $0.first?.albumArtist : $0.first?.artist) ?? ""
                let rhsArtist = ($1.first?.albumArtist.isEmpty == false ? $1.first?.albumArtist : $1.first?.artist) ?? ""
                if lhsArtist != rhsArtist {
                    return lhsArtist.localizedStandardCompare(rhsArtist) == .orderedAscending
                }
                return ($0.first?.album ?? "").localizedStandardCompare($1.first?.album ?? "") == .orderedAscending
            }
            let matcher = MetadataMatcher(
                rules: rules,
                client: client
            )

            var matchedItems: [MatchedItem] = []
            var resolved = Set<String>()
            var processedTracks: [TrackSnapshot] = []
            var wasCancelled = false

            for (index, group) in sortedGroups.enumerated() {
                if Task.isCancelled {
                    wasCancelled = true
                    break
                }
                let artist = group.first?.artist.isEmpty == false
                    ? (group.first?.artist ?? "未知艺人")
                    : (group.first?.albumArtist ?? "未知艺人")
                let album = group.first?.album.isEmpty == false
                    ? (group.first?.album ?? "未知专辑")
                    : "单曲"
                status = "正在核对 (\(index + 1)/\(sortedGroups.count))：\(artist) — \(album)"

                let matched = await matcher.match(group)
                if Task.isCancelled {
                    wasCancelled = true
                    break
                }
                processedTracks.append(contentsOf: group)
                matchedItems.append(contentsOf: matched.items)
                resolved.formUnion(matched.resolvedPersistentIDs)
                progress = 0.12 + 0.76 * Double(index + 1) / Double(sortedGroups.count)
            }

            let evaluatedTracks = wasCancelled ? processedTracks : tracks
            checkedCount = evaluatedTracks.count
            let changedIDs = Set(matchedItems.map { $0.track.persistentID })
            unresolvedTracks = evaluatedTracks.filter {
                !resolved.contains($0.persistentID)
                    && !changedIDs.contains($0.persistentID)
            }
            classifyUnresolved(rules: rules)
            skippedCount = unresolvedTracks.count

            if matchedItems.isEmpty {
                if !wasCancelled && !isDryRun {
                    persistCheckpointAfterScan(
                        state: &state,
                        scope: activeScope,
                        runStart: runStart,
                        unresolvedIDs: unresolvedTracks.map(\.persistentID),
                        stagedIDs: [],
                        resolvedOrAppliedIDs: resolved
                    )
                }
                changes = []
                stagedChanges = []
                if wasCancelled {
                    status = "已停止扫描：已检查 \(evaluatedTracks.count) 首，暂未发现可自动订正项"
                } else {
                    status = skippedCount == 0
                        ? "检查完成，所选范围内歌曲名称已经正确"
                        : "检查完成，\(skippedCount) 首未能自动确认（可点开手动选择候选）"
                }
                progress = 1
                return
            }

            if isDryRun {
                let allUpdates = matchedItems.map(\.update)
                changes = matchedItems.map(\.display)
                changedCount = allUpdates.count
                let previewURL = storage.rootURL
                    .appendingPathComponent("last-preview.json")
                try? JSONEncoder()
                    .encode(allUpdates)
                    .write(to: previewURL, options: .atomic)
                status = "预览完成：将修正 \(changedCount) 首歌曲"
                progress = 1
                return
            }

            // In confirmation mode (or if the user stopped mid-scan), stage changes for review
            // instead of writing directly to Apple Music.
            if requireConfirmation || wasCancelled {
                stagedChanges = matchedItems.map { item in
                    StagedChange(
                        track: item.track,
                        update: item.update,
                        display: item.display,
                        isSelected: true,
                        storefrontLabel: item.storefrontLabel
                    )
                }
                if !wasCancelled {
                    persistCheckpointAfterScan(
                        state: &state,
                        scope: activeScope,
                        runStart: runStart,
                        unresolvedIDs: unresolvedTracks.map(\.persistentID),
                        stagedIDs: stagedChanges.map(\.id),
                        resolvedOrAppliedIDs: resolved.subtracting(changedIDs)
                    )
                } else {
                    // Preserve discovered staged IDs in pending so they aren't lost on quit.
                    let existingPending = Set(state.pendingPersistentIDs)
                    let merged = Array(existingPending.union(stagedChanges.map(\.id)))
                    state.pendingPersistentIDs = merged
                    try? storage.saveState(state)
                }
                progress = 1
                status = wasCancelled
                    ? "已停止扫描：发现 \(stagedChanges.count) 首可订正歌曲，请核对后确认修改"
                    : "核对完成：发现 \(stagedChanges.count) 首可订正歌曲，请勾选确认后写入"
                return
            }

            // Automatic apply mode: backup and write immediately.
            let allUpdates = matchedItems.map(\.update)
            let changedTracks = matchedItems.map(\.track)
            let backupURL = try storage.saveBackup(
                previousState: state,
                tracks: changedTracks
            )

            status = "正在写入 Apple Music…"
            let result = try await music.applyUpdates(allUpdates)
            let failedIDs = Set(result.failed ?? []).union(result.missing)
            let succeededItems = matchedItems.filter { !failedIDs.contains($0.track.persistentID) }
            let appliedIDs = Set(succeededItems.map { $0.track.persistentID })

            state.lastBackupPath = backupURL.path
            persistCheckpointAfterScan(
                state: &state,
                scope: activeScope,
                runStart: runStart,
                unresolvedIDs: unresolvedTracks.map(\.persistentID),
                stagedIDs: [],
                resolvedOrAppliedIDs: resolved.union(appliedIDs)
            )

            changes = succeededItems.map(\.display)
            changedCount = changes.count
            progress = 1
            if !failedIDs.isEmpty {
                errorMessage = "有 \(failedIDs.count) 首歌曲被 Apple Music 拒绝写入（可能为只读文件或受限云端曲目），其余 \(succeededItems.count) 首已成功更新。"
                status = "部分完成：已自动修正 \(changedCount) 首，\(failedIDs.count) 首无法写入"
            } else {
                status = "完成：已自动修正 \(changedCount) 首歌曲"
            }
        } catch {
            errorMessage = error.localizedDescription
            status = "处理未完成"
            progress = 0
        }
    }

    private func persistCheckpointAfterScan(
        state: inout AppState,
        scope: ScanScope,
        runStart: Date,
        unresolvedIDs: [String],
        stagedIDs: [String],
        resolvedOrAppliedIDs: Set<String>
    ) {
        switch scope {
        case .incremental:
            state.lastSuccessfulRun = runStart
            state.pendingPersistentIDs = Array(Set(unresolvedIDs + stagedIDs))
        case .fullLibrary:
            state.lastSuccessfulRun = runStart
            // Keep only unconfirmed staged items in pending so future incremental scans
            // stay instant and don't re-query hundreds of unmatchable old tracks.
            state.pendingPersistentIDs = stagedIDs
        case .musicSelection, .selectedAlbums, .droppedFiles:
            var updatedPending = Set(state.pendingPersistentIDs)
            updatedPending.subtract(resolvedOrAppliedIDs)
            updatedPending.formUnion(stagedIDs)
            state.pendingPersistentIDs = Array(updatedPending)
        }
        try? storage.saveState(state)
    }

    // MARK: - Staged Confirmation Operations

    func toggleStagedSelection(_ id: String) {
        guard let index = stagedChanges.firstIndex(where: { $0.id == id }) else { return }
        stagedChanges[index].isSelected.toggle()
    }

    func setAllStagedSelected(_ selected: Bool) {
        for index in stagedChanges.indices {
            stagedChanges[index].isSelected = selected
        }
    }

    func updateStagedItem(
        for track: TrackSnapshot,
        title: String,
        album: String,
        artist: String,
        albumArtist: String,
        sourceLabel: String
    ) {
        guard let index = stagedChanges.firstIndex(where: { $0.id == track.persistentID }) else {
            return
        }
        let cleanTitle = title.trimmingCharacters(in: .whitespacesAndNewlines)
        let cleanAlbum = album.trimmingCharacters(in: .whitespacesAndNewlines)
        let cleanArtist = artist.trimmingCharacters(in: .whitespacesAndNewlines)
        let cleanAlbumArtist = albumArtist.trimmingCharacters(in: .whitespacesAndNewlines)

        let finalTitle = cleanTitle.isEmpty ? track.name : cleanTitle
        let finalAlbum = cleanAlbum.isEmpty ? track.album : cleanAlbum
        let finalArtist = cleanArtist.isEmpty ? track.artist : cleanArtist
        let finalAlbumArtist = cleanAlbumArtist.isEmpty ? track.albumArtist : cleanAlbumArtist

        let hasChange = finalTitle != track.name
            || finalAlbum != track.album
            || finalArtist != track.artist
            || finalAlbumArtist != track.albumArtist

        guard hasChange else {
            stagedChanges.remove(at: index)
            status = "「\(track.name)」无改动，已从待确认列表移除"
            return
        }

        let update = TrackUpdate(
            persistentID: track.persistentID,
            name: finalTitle != track.name ? finalTitle : nil,
            sortName: finalTitle != track.name ? finalTitle : nil,
            album: finalAlbum != track.album ? finalAlbum : nil,
            sortAlbum: finalAlbum != track.album ? finalAlbum : nil,
            artist: finalArtist != track.artist ? finalArtist : nil,
            sortArtist: finalArtist != track.artist ? finalArtist : nil,
            albumArtist: finalAlbumArtist != track.albumArtist ? finalAlbumArtist : nil,
            sortAlbumArtist: finalAlbumArtist != track.albumArtist ? finalAlbumArtist : nil
        )
        let display = DisplayChange(
            persistentID: track.persistentID,
            oldTitle: track.name,
            newTitle: finalTitle,
            oldAlbum: track.album,
            newAlbum: finalAlbum,
            oldArtist: track.artist,
            newArtist: finalArtist,
            storefrontLabel: sourceLabel,
            backupEntry: BackupEntry(track: track)
        )
        stagedChanges[index].update = update
        stagedChanges[index].display = display
        stagedChanges[index].storefrontLabel = sourceLabel
        stagedChanges[index].isSelected = true
        status = "已更新「\(finalTitle)」的待确认内容"
    }

    func applySelectedStagedChanges() async {
        guard !isRunning else { return }
        let selected = stagedChanges.filter(\.isSelected)
        guard !selected.isEmpty else { return }

        isRunning = true
        errorMessage = nil
        status = "正在将 \(selected.count) 首歌曲写入 Apple Music…"
        progress = 0.4

        defer {
            isRunning = false
            refreshUndoAvailability()
        }

        do {
            var state = storage.loadState()
            let backupURL = try storage.saveBackup(
                previousState: state,
                tracks: selected.map(\.track)
            )
            let result = try await music.applyUpdates(selected.map(\.update))
            let failedIDs = Set(result.failed ?? []).union(result.missing)
            let succeeded = selected.filter { !failedIDs.contains($0.id) }
            let appliedIDs = Set(succeeded.map(\.id))

            state.lastBackupPath = backupURL.path
            state.pendingPersistentIDs.removeAll { appliedIDs.contains($0) }
            try storage.saveState(state)

            let appliedDisplays = succeeded.map(\.display)
            changes.removeAll { appliedIDs.contains($0.persistentID) }
            changes.insert(contentsOf: appliedDisplays, at: 0)
            stagedChanges.removeAll { appliedIDs.contains($0.id) }
            changedCount = changes.count
            progress = 1
            if !failedIDs.isEmpty {
                errorMessage = "有 \(failedIDs.count) 首歌曲被 Apple Music 拒绝写入（可能为只读本地文件或受限云端曲目），其余 \(succeeded.count) 首已成功更新。"
                status = "部分完成：已修正 \(succeeded.count) 首，\(failedIDs.count) 首无法写入"
            } else {
                status = stagedChanges.isEmpty
                    ? "完成：已确认修正 \(succeeded.count) 首歌曲"
                    : "已修正 \(succeeded.count) 首歌曲（仍有 \(stagedChanges.count) 首未勾选保留在待确认）"
            }
        } catch {
            errorMessage = error.localizedDescription
            status = "写入未完成"
        }
    }

    func ignoreStagedItems(_ items: [StagedChange]) {
        guard !items.isEmpty else { return }
        ignoreTracks(items.map(\.track))
        let ids = Set(items.map(\.id))
        stagedChanges.removeAll { ids.contains($0.id) }
    }

    // MARK: - Rollback (Batch & Single-Track)

    func undoLastRun() async {
        guard !isRunning else { return }
        guard let (url, backup) = storage.loadLatestBackup() else {
            errorMessage = "没有可撤销的修改。"
            canUndo = false
            return
        }

        isRunning = true
        errorMessage = nil
        status = "正在撤销上次修改…"
        progress = 0.35
        let updates = backup.entries.map(\.revertUpdate)
        let revertedIDs = Set(backup.entries.map(\.persistentID))

        do {
            _ = try await music.applyUpdates(updates)
            var restored = backup.previousState
            restored.requireConfirmation = requireConfirmation
            restored.lastBackupPath = nil
            try storage.saveState(restored)
            try? FileManager.default.removeItem(at: url)
            changes.removeAll { revertedIDs.contains($0.persistentID) }
            changedCount = changes.count
            status = "已撤销 \(updates.count) 首歌曲的名称修改"
            progress = 1
            isRunning = false
            refreshUndoAvailability()
        } catch {
            errorMessage = error.localizedDescription
            status = "撤销失败"
            isRunning = false
        }
    }

    func revertSingleChange(_ change: DisplayChange) async {
        guard !isRunning, let backup = change.backupEntry else { return }
        isRunning = true
        errorMessage = nil
        status = "正在还原「\(backup.name)」…"
        defer {
            isRunning = false
            refreshUndoAvailability()
        }

        do {
            let result = try await music.applyUpdates([backup.revertUpdate])
            if !result.missing.isEmpty {
                throw AppError.message("该歌曲已不在 Apple Music 资料库中。")
            }
            var state = storage.loadState()
            state.ignoredPersistentIDs.removeAll { $0 == change.persistentID }
            try? storage.saveState(state)

            changes.removeAll { $0.persistentID == change.persistentID }
            history.removeAll { $0.persistentID == change.persistentID }
            storage.saveHistory(history)
            changedCount = changes.count
            status = "已将「\(change.newTitle)」还原为「\(backup.name)」"
        } catch {
            errorMessage = error.localizedDescription
            status = "单曲还原失败"
        }
    }

    func revertHistoryRecord(_ record: ManualResolutionRecord) async {
        guard !isRunning else { return }
        if !record.hasMetadataChange {
            restoreFromHistory(record)
            return
        }
        isRunning = true
        errorMessage = nil
        status = "正在还原「\(record.oldTitle)」…"
        defer {
            isRunning = false
            refreshUndoAvailability()
        }

        do {
            let result = try await music.applyUpdates([record.backupEntry.revertUpdate])
            if !result.missing.isEmpty {
                throw AppError.message("该歌曲已不在 Apple Music 资料库中。")
            }
            var state = storage.loadState()
            state.ignoredPersistentIDs.removeAll { $0 == record.persistentID }
            if !state.pendingPersistentIDs.contains(record.persistentID) {
                state.pendingPersistentIDs.append(record.persistentID)
            }
            try? storage.saveState(state)

            changes.removeAll { $0.persistentID == record.persistentID }
            changedCount = changes.count
            history.removeAll { $0.id == record.id }
            storage.saveHistory(history)
            status = "已还原「\(record.oldTitle)」并移出忽略列表"
        } catch {
            errorMessage = error.localizedDescription
            status = "还原失败"
        }
    }

    private func refreshUndoAvailability() {
        canUndo = storage.loadLatestBackup() != nil
    }

    // MARK: - Candidate Lookup & Manual Resolution

    func fetchCandidates(
        for track: TrackSnapshot,
        customQuery: String? = nil
    ) async -> [CandidateOption] {
        let rules = cachedRules ?? (try? loadRules()) ?? .empty
        let queryArtist: String
        let queryTerm: String
        if let custom = customQuery?.trimmingCharacters(in: .whitespacesAndNewlines), !custom.isEmpty {
            queryArtist = ""
            queryTerm = custom
        } else {
            let mappedArtist = rules.artists[track.artist] ?? track.artist
            queryArtist = mappedArtist.isEmpty ? track.albumArtist : mappedArtist
            queryTerm = track.name
        }

        let storefronts: [(code: String, lang: String, label: String)]
        if likelyChineseMetadata(track, rules: rules) {
            storefronts = [
                ("cn", "zh_cn", "中国区"),
                ("hk", "zh_hk", "香港区"),
                ("jp", "ja_jp", "日本区")
            ]
        } else {
            storefronts = [
                ("jp", "ja_jp", "日本区"),
                ("cn", "zh_cn", "中国区"),
                ("us", "en_us", "美区")
            ]
        }

        var seen = Set<String>()
        var scored: [(score: Double, option: CandidateOption)] = []

        for store in storefronts {
            guard let items = try? await client.search(
                artist: queryArtist,
                album: queryTerm,
                country: store.code,
                lang: store.lang
            ) else {
                continue
            }

            for item in items {
                guard let trackName = item.trackName,
                      let collectionName = item.collectionName,
                      let artistName = item.artistName
                else {
                    continue
                }
                let dedupeKey = "\(normalized(trackName))|\(normalized(collectionName))|\(normalized(artistName))"
                guard seen.insert(dedupeKey).inserted else { continue }

                var score = 0.0
                if normalized(trackName) == normalized(track.name) { score += 40 }
                else if !normalized(track.name).isEmpty,
                        normalized(trackName).contains(normalized(track.name))
                            || normalized(track.name).contains(normalized(trackName)) {
                    score += 18
                }
                if normalized(artistName) == normalized(track.artist)
                    || normalized(artistName) == normalized(queryArtist) {
                    score += 35
                } else if !normalized(track.artist).isEmpty,
                          normalized(artistName).contains(normalized(track.artist))
                            || normalized(track.artist).contains(normalized(artistName)) {
                    score += 16
                }
                if !normalized(track.album).isEmpty
                    && normalized(collectionName) == normalized(track.album) {
                    score += 25
                }
                let durationSec = item.trackTimeMillis.map { Double($0) / 1000.0 }
                if let durationSec, track.duration > 0 {
                    let diff = abs(durationSec - track.duration)
                    if diff <= 3 { score += 35 }
                    else if diff <= 7 { score += 20 }
                    else if diff <= 15 { score += 5 }
                    else { score -= 15 }
                }
                if store.code == storefronts.first?.code {
                    score += 6
                }

                let option = CandidateOption(
                    id: "\(store.code):\(item.collectionId ?? 0):\(dedupeKey)",
                    collectionId: item.collectionId,
                    trackName: trackName,
                    collectionName: collectionName,
                    artistName: artistName,
                    trackNumber: item.trackNumber,
                    durationSeconds: durationSec,
                    storefrontCode: store.code,
                    storefrontLang: store.lang,
                    storefrontLabel: store.label,
                    artworkUrl: item.artworkUrl100
                )
                scored.append((score, option))
            }
        }

        return scored
            .sorted { $0.score > $1.score }
            .prefix(12)
            .map(\.option)
    }

    func sameAlbumTracks(for track: TrackSnapshot) -> [TrackSnapshot] {
        let targetAlbum = normalized(track.album)
        guard !targetAlbum.isEmpty else { return [track] }
        var byID: [String: TrackSnapshot] = [track.persistentID: track]
        for candidate in unresolvedTracks where normalized(candidate.album) == targetAlbum {
            byID[candidate.persistentID] = candidate
        }
        for staged in stagedChanges where normalized(staged.track.album) == targetAlbum {
            byID[staged.track.persistentID] = staged.track
        }
        return byID.values.sorted {
            if $0.discNumber != $1.discNumber { return $0.discNumber < $1.discNumber }
            if $0.trackNumber != $1.trackNumber { return $0.trackNumber < $1.trackNumber }
            return $0.name < $1.name
        }
    }

    func applyCandidateAlbum(
        _ option: CandidateOption,
        for anchorTrack: TrackSnapshot
    ) async -> Bool {
        guard let collectionId = option.collectionId else {
            errorMessage = "该候选项缺少专辑编号，无法整专匹配。"
            return false
        }
        let albumTracks = sameAlbumTracks(for: anchorTrack)
        guard !albumTracks.isEmpty else { return false }

        errorMessage = nil
        status = "正在拉取「\(option.collectionName)」完整曲目并匹配整张专辑（共 \(albumTracks.count) 首）…"

        do {
            let onlineTracks = try await client.lookupCollectionTracks(
                id: collectionId,
                country: option.storefrontCode,
                lang: option.storefrontLang
            )
            guard !onlineTracks.isEmpty else {
                errorMessage = "未能获取到「\(option.collectionName)」的完整曲目列表。"
                return false
            }

            let rules = cachedRules ?? (try? loadRules()) ?? .empty
            var matchedIDs = Set<String>()
            var newStaged: [StagedChange] = []
            var alreadyCorrectCount = 0

            for local in albumTracks {
                guard let online = matchTrackInExplicitAlbum(local, in: onlineTracks) else {
                    continue
                }
                matchedIDs.insert(local.persistentID)

                let targetTitle = online.trackName?.trimmingCharacters(in: .whitespacesAndNewlines)
                let targetAlbum = online.collectionName?.trimmingCharacters(in: .whitespacesAndNewlines)
                    ?? option.collectionName
                let finalTitle = (targetTitle?.isEmpty == false) ? targetTitle! : local.name
                let finalAlbum = targetAlbum.isEmpty ? local.album : targetAlbum

                let titleChanged = finalTitle != local.name && normalized(finalTitle) != normalized(local.name)
                let albumChanged = finalAlbum != local.album && normalized(finalAlbum) != normalized(local.album)

                if titleChanged || albumChanged {
                    let update = TrackUpdate(
                        persistentID: local.persistentID,
                        name: titleChanged ? finalTitle : nil,
                        sortName: titleChanged ? finalTitle : nil,
                        album: albumChanged ? finalAlbum : nil,
                        sortAlbum: albumChanged ? finalAlbum : nil,
                        artist: nil,
                        sortArtist: nil,
                        albumArtist: nil,
                        sortAlbumArtist: nil
                    )
                    let display = DisplayChange(
                        persistentID: local.persistentID,
                        oldTitle: local.name,
                        newTitle: titleChanged ? finalTitle : local.name,
                        oldAlbum: local.album,
                        newAlbum: albumChanged ? finalAlbum : local.album,
                        oldArtist: local.artist,
                        newArtist: local.artist,
                        storefrontLabel: "\(option.storefrontLabel)·整专",
                        backupEntry: BackupEntry(track: local)
                    )
                    newStaged.append(
                        StagedChange(
                            track: local,
                            update: update,
                            display: display,
                            isSelected: true,
                            storefrontLabel: "\(option.storefrontLabel)·整专"
                        )
                    )
                } else {
                    alreadyCorrectCount += 1
                }
            }

            guard !matchedIDs.isEmpty else {
                errorMessage = "「\(option.collectionName)」中的曲序与时长未能匹配当前专辑中的任何曲目。"
                return false
            }

            let stagedIDs = Set(newStaged.map(\.id))
            stagedChanges.removeAll { stagedIDs.contains($0.id) }
            stagedChanges.insert(contentsOf: newStaged, at: 0)

            unresolvedTracks.removeAll { matchedIDs.contains($0.persistentID) }
            classifyUnresolved(rules: rules)
            skippedCount = unresolvedTracks.count

            var state = storage.loadState()
            let pendingSet = Set(state.pendingPersistentIDs)
                .subtracting(matchedIDs.subtracting(stagedIDs))
                .union(stagedIDs)
            state.pendingPersistentIDs = Array(pendingSet)
            try? storage.saveState(state)

            let unmatchedCount = albumTracks.count - matchedIDs.count
            if newStaged.isEmpty {
                status = "已核对「\(option.collectionName)」，\(alreadyCorrectCount) 首曲目名称已完全一致"
            } else if unmatchedCount > 0 {
                status = "已按「\(option.collectionName)」整专匹配 \(newStaged.count) 首待确认（另有 \(unmatchedCount) 首未匹配留在待处理）"
            } else {
                status = "已按「\(option.collectionName)」整专匹配全部 \(newStaged.count) 首，请确认后一键写入"
            }
            return true
        } catch {
            errorMessage = error.localizedDescription
            return false
        }
    }

    private func matchTrackInExplicitAlbum(
        _ local: TrackSnapshot,
        in candidates: [OnlineTrack]
    ) -> OnlineTrack? {
        func durationDiff(_ online: OnlineTrack) -> Double {
            guard let ms = online.trackTimeMillis, local.duration > 0 else { return .infinity }
            return abs(Double(ms) / 1000.0 - local.duration)
        }

        // 1. Exact (discNumber, trackNumber) with duration agreement (<= 10s)
        if local.trackNumber > 0 {
            let exactPos = candidates.filter {
                ($0.discNumber ?? 1) == local.discNumber
                    && ($0.trackNumber ?? 0) == local.trackNumber
            }
            if let match = exactPos.first(where: { durationDiff($0) <= 10 }) {
                return match
            }
            // If user explicitly chose this album and duration is missing on either side, accept unique exact position.
            if exactPos.count == 1,
               local.duration <= 0 || exactPos[0].trackTimeMillis == nil {
                return exactPos[0]
            }
        }

        // 2. Normalized title match with duration agreement
        let normLocal = normalized(local.name)
        if !normLocal.isEmpty {
            let titleMatches = candidates.filter { normalized($0.trackName ?? "") == normLocal }
            if let match = titleMatches.first(where: { durationDiff($0) <= 10 }) {
                return match
            }
        }

        // 3. Unique tight duration match (<= 3s) for sequentially numbered multi-disc rips
        if local.duration > 0 {
            let tightDuration = candidates.filter { durationDiff($0) <= 3.0 }
            if tightDuration.count == 1 {
                return tightDuration[0]
            }
        }

        return nil
    }

    func applyManualEdit(
        for track: TrackSnapshot,
        title: String,
        album: String,
        artist: String,
        albumArtist: String,
        actionLabel: String
    ) async -> Bool {
        let cleanTitle = title.trimmingCharacters(in: .whitespacesAndNewlines)
        let cleanAlbum = album.trimmingCharacters(in: .whitespacesAndNewlines)
        let cleanArtist = artist.trimmingCharacters(in: .whitespacesAndNewlines)
        let cleanAlbumArtist = albumArtist.trimmingCharacters(in: .whitespacesAndNewlines)

        let finalTitle = cleanTitle.isEmpty ? track.name : cleanTitle
        let finalAlbum = cleanAlbum.isEmpty ? track.album : cleanAlbum
        let finalArtist = cleanArtist.isEmpty ? track.artist : cleanArtist
        let finalAlbumArtist = cleanAlbumArtist.isEmpty ? track.albumArtist : cleanAlbumArtist

        let hasMetadataChange =
            finalTitle != track.name
            || finalAlbum != track.album
            || finalArtist != track.artist
            || finalAlbumArtist != track.albumArtist

        do {
            var state = storage.loadState()
            if hasMetadataChange {
                let backupURL = try storage.saveBackup(
                    previousState: state,
                    tracks: [track]
                )
                let update = TrackUpdate(
                    persistentID: track.persistentID,
                    name: finalTitle != track.name ? finalTitle : nil,
                    sortName: finalTitle != track.name ? finalTitle : nil,
                    album: finalAlbum != track.album ? finalAlbum : nil,
                    sortAlbum: finalAlbum != track.album ? finalAlbum : nil,
                    artist: finalArtist != track.artist ? finalArtist : nil,
                    sortArtist: finalArtist != track.artist ? finalArtist : nil,
                    albumArtist: finalAlbumArtist != track.albumArtist ? finalAlbumArtist : nil,
                    sortAlbumArtist: finalAlbumArtist != track.albumArtist ? finalAlbumArtist : nil
                )
                let result = try await music.applyUpdates([update])
                if !result.missing.isEmpty {
                    errorMessage = "该歌曲已不在 Apple Music 资料库中。"
                    return false
                }
                state.lastBackupPath = backupURL.path
            }

            state.pendingPersistentIDs.removeAll { $0 == track.persistentID }
            if !state.ignoredPersistentIDs.contains(track.persistentID) {
                state.ignoredPersistentIDs.append(track.persistentID)
            }
            try storage.saveState(state)

            let record = ManualResolutionRecord(
                id: UUID(),
                persistentID: track.persistentID,
                date: Date(),
                action: hasMetadataChange ? actionLabel : "保持原样",
                oldTitle: track.name,
                newTitle: finalTitle,
                oldAlbum: track.album,
                newAlbum: finalAlbum,
                oldArtist: track.artist,
                newArtist: finalArtist,
                oldAlbumArtist: track.albumArtist,
                newAlbumArtist: finalAlbumArtist,
                oldSortName: track.sortName ?? "",
                oldSortAlbum: track.sortAlbum ?? "",
                oldSortArtist: track.sortArtist ?? "",
                oldSortAlbumArtist: track.sortAlbumArtist ?? "",
                duration: track.duration,
                trackNumber: track.trackNumber,
                discNumber: track.discNumber
            )
            history.removeAll { $0.persistentID == track.persistentID }
            history.insert(record, at: 0)
            storage.saveHistory(history)

            stagedChanges.removeAll { $0.id == track.persistentID }
            unresolvedTracks.removeAll { $0.persistentID == track.persistentID }
            classifyUnresolved(rules: cachedRules ?? .empty)
            skippedCount = unresolvedTracks.count

            if hasMetadataChange {
                let display = DisplayChange(
                    persistentID: track.persistentID,
                    oldTitle: track.name,
                    newTitle: finalTitle,
                    oldAlbum: track.album,
                    newAlbum: finalAlbum,
                    oldArtist: track.artist,
                    newArtist: finalArtist,
                    storefrontLabel: actionLabel,
                    backupEntry: BackupEntry(track: track)
                )
                changes.removeAll { $0.persistentID == track.persistentID }
                changes.insert(display, at: 0)
                changedCount = changes.count
                status = "已更新「\(finalTitle)」并记录到历史"
            } else {
                status = "已忽略「\(track.name)」，后续自动扫描不再提示"
            }
            errorMessage = nil
            refreshUndoAvailability()
            return true
        } catch {
            errorMessage = error.localizedDescription
            return false
        }
    }

    func ignoreTrack(_ track: TrackSnapshot) async {
        ignoreTracks([track])
    }

    func ignoreTracks(_ tracks: [TrackSnapshot]) {
        guard !tracks.isEmpty else { return }
        do {
            var state = storage.loadState()
            let ids = Set(tracks.map(\.persistentID))
            state.pendingPersistentIDs.removeAll { ids.contains($0) }
            for id in ids where !state.ignoredPersistentIDs.contains(id) {
                state.ignoredPersistentIDs.append(id)
            }
            try storage.saveState(state)

            let now = Date()
            history.removeAll { ids.contains($0.persistentID) }
            let newRecords = tracks.map { track in
                ManualResolutionRecord(
                    id: UUID(),
                    persistentID: track.persistentID,
                    date: now,
                    action: "保持原样",
                    oldTitle: track.name,
                    newTitle: track.name,
                    oldAlbum: track.album,
                    newAlbum: track.album,
                    oldArtist: track.artist,
                    newArtist: track.artist,
                    oldAlbumArtist: track.albumArtist,
                    newAlbumArtist: track.albumArtist,
                    oldSortName: track.sortName ?? "",
                    oldSortAlbum: track.sortAlbum ?? "",
                    oldSortArtist: track.sortArtist ?? "",
                    oldSortAlbumArtist: track.sortAlbumArtist ?? "",
                    duration: track.duration,
                    trackNumber: track.trackNumber,
                    discNumber: track.discNumber
                )
            }
            history.insert(contentsOf: newRecords, at: 0)
            storage.saveHistory(history)

            stagedChanges.removeAll { ids.contains($0.id) }
            unresolvedTracks.removeAll { ids.contains($0.persistentID) }
            classifyUnresolved(rules: cachedRules ?? .empty)
            skippedCount = unresolvedTracks.count
            status = tracks.count == 1
                ? "已忽略「\(tracks[0].name)」，后续自动扫描不再提示"
                : "已批量保持原样并忽略 \(tracks.count) 首歌曲"
            errorMessage = nil
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func restoreFromHistory(_ record: ManualResolutionRecord) {
        var state = storage.loadState()
        state.ignoredPersistentIDs.removeAll { $0 == record.persistentID }
        if !state.pendingPersistentIDs.contains(record.persistentID) {
            state.pendingPersistentIDs.append(record.persistentID)
        }
        try? storage.saveState(state)
        history.removeAll { $0.id == record.id }
        storage.saveHistory(history)
        status = "已将「\(record.newTitle)」移出忽略列表，下次检查会重新扫描"
    }

    func snapshot(from record: ManualResolutionRecord) -> TrackSnapshot {
        TrackSnapshot(
            persistentID: record.persistentID,
            databaseID: 0,
            name: record.newTitle,
            artist: record.newArtist,
            albumArtist: record.newAlbumArtist,
            album: record.newAlbum,
            sortName: record.oldSortName,
            sortAlbum: record.oldSortAlbum,
            sortArtist: record.oldSortArtist,
            sortAlbumArtist: record.oldSortAlbumArtist,
            genre: "",
            discNumber: record.discNumber,
            discCount: 1,
            trackNumber: record.trackNumber,
            trackCount: 0,
            duration: record.duration,
            dateAdded: record.date.timeIntervalSince1970 * 1000,
            artworkHexPath: nil,
            artworkHash: nil
        )
    }

    // MARK: - Helpers

    private func classifyUnresolved(rules: CuratedRules) {
        attentionTracks = unresolvedTracks.filter {
            likelyNeedsJapaneseMetadata($0, rules: rules)
        }
        likelyCorrectTracks = unresolvedTracks.filter {
            !likelyNeedsJapaneseMetadata($0, rules: rules)
        }
    }

    private func readingStatusText(for scope: ScanScope) -> String {
        switch scope {
        case .incremental:
            return "正在读取 Apple Music 新增歌曲…"
        case .fullLibrary:
            return "正在读取 Apple Music 全部资料库曲目…"
        case .musicSelection:
            return "正在读取音乐 App 当前选中的曲目…"
        case .selectedAlbums(_, let label):
            return "正在读取\(label)的曲目…"
        case .droppedFiles:
            return "正在匹配拖入的音频文件…"
        }
    }

    private func emptyScanStatusText(for scope: ScanScope) -> String {
        switch scope {
        case .incremental:
            return "没有发现需要检查的新增歌曲（可通过底部“选择专辑”或“全库扫描”检查早期曲目）"
        case .fullLibrary:
            return "资料库中没有可检查的歌曲"
        case .musicSelection:
            return "未检测到选中项：请先在“音乐”App 中选中歌曲或专辑"
        case .selectedAlbums(_, let label):
            return "\(label)中没有可检查的歌曲"
        case .droppedFiles:
            return "拖入的文件不在本地资料库中（流媒体歌曲可在音乐 App 选中后点“检查选中项”）"
        }
    }

    private static func collectAudioPaths(from urls: [URL]) -> [String] {
        let fm = FileManager.default
        var collected = Set<String>()

        func recordFile(_ fileURL: URL) {
            let ext = fileURL.pathExtension.lowercased()
            guard supportedAudioExtensions.contains(ext) else { return }
            collected.insert(fileURL.path.precomposedStringWithCanonicalMapping)
            let resolved = fileURL.standardizedFileURL.resolvingSymlinksInPath().path
            collected.insert(resolved.precomposedStringWithCanonicalMapping)
        }

        for url in urls {
            var isDir: ObjCBool = false
            guard fm.fileExists(atPath: url.path, isDirectory: &isDir) else {
                continue
            }
            if isDir.boolValue {
                if let enumerator = fm.enumerator(
                    at: url,
                    includingPropertiesForKeys: [.isRegularFileKey],
                    options: [.skipsHiddenFiles]
                ) {
                    for case let itemURL as URL in enumerator {
                        recordFile(itemURL)
                    }
                }
            } else {
                recordFile(url)
            }
        }
        return Array(collected)
    }

    private func loadRules() throws -> CuratedRules {
        if let url = Bundle.main.url(
            forResource: "curated_rules",
            withExtension: "json"
        ) {
            return try JSONDecoder().decode(
                CuratedRules.self,
                from: Data(contentsOf: url)
            )
        }
        let fallback = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .appendingPathComponent("Resources", isDirectory: true)
            .appendingPathComponent("curated_rules.json")
        guard FileManager.default.fileExists(atPath: fallback.path) else {
            return .empty
        }
        return try JSONDecoder().decode(
            CuratedRules.self,
            from: Data(contentsOf: fallback)
        )
    }
}
