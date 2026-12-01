import Combine
import Foundation

@MainActor
final class AppModel: ObservableObject {
    @Published var isRunning = false
    @Published var status = "准备检查新增歌曲…"
    @Published var progress = 0.0
    @Published var checkedCount = 0
    @Published var changedCount = 0
    @Published var skippedCount = 0
    @Published var changes: [DisplayChange] = []
    @Published var unresolvedTracks: [TrackSnapshot] = []
    @Published var attentionTracks: [TrackSnapshot] = []
    @Published var likelyCorrectTracks: [TrackSnapshot] = []
    @Published var history: [ManualResolutionRecord] = []
    @Published var errorMessage: String?
    @Published var canUndo = false

    private let storage = AppStorage()
    private lazy var music = MusicAutomation(storage: storage)
    private let client = ITunesClient()
    private let isDryRun = ProcessInfo.processInfo.arguments.contains("--dry-run")
    private var hasStarted = false

    init() {
        history = storage.loadHistory()
        refreshUndoAvailability()
    }

    func startIfNeeded() async {
        guard !hasStarted else { return }
        hasStarted = true
        await run()
    }

    func run() async {
        guard !isRunning else { return }
        isRunning = true
        progress = 0
        changes = []
        unresolvedTracks = []
        attentionTracks = []
        likelyCorrectTracks = []
        errorMessage = nil
        checkedCount = 0
        changedCount = 0
        skippedCount = 0

        do {
            let runStart = Date()
            var state = storage.loadState()
            let defaultStart = Calendar.current.date(
                byAdding: .day,
                value: -7,
                to: runStart
            ) ?? runStart
            let cutoff = state.lastSuccessfulRun ?? defaultStart

            status = "正在读取 Apple Music 新增歌曲…"
            let ignored = Set(state.ignoredPersistentIDs)
            let pending = state.pendingPersistentIDs.filter { !ignored.contains($0) }
            let tracks = try await music.readTracks(
                since: cutoff,
                pendingPersistentIDs: pending
            ).filter { !$0.isPlaceholder && !ignored.contains($0.persistentID) }
            checkedCount = tracks.count

            guard !tracks.isEmpty else {
                if !isDryRun {
                    state.lastSuccessfulRun = runStart
                    state.pendingPersistentIDs = []
                    try storage.saveState(state)
                }
                status = "没有发现需要检查的新增歌曲"
                progress = 1
                isRunning = false
                refreshUndoAvailability()
                return
            }

            let grouped = Dictionary(grouping: tracks) {
                let groupArtist = $0.albumArtist.isEmpty ? $0.artist : $0.albumArtist
                return "\(normalized(groupArtist))|\(normalized($0.album))"
            }
            let sortedGroups = grouped.values.sorted {
                ($0.first?.artist ?? "") < ($1.first?.artist ?? "")
            }
            let matcher = MetadataMatcher(
                rules: try loadRules(),
                client: client
            )

            var allUpdates: [TrackUpdate] = []
            var allDisplays: [DisplayChange] = []
            var resolved = Set<String>()

            for (index, group) in sortedGroups.enumerated() {
                let artist = group.first?.artist ?? "未知艺人"
                let album = group.first?.album ?? "未知专辑"
                status = "正在核对：\(artist) — \(album)"
                let matched = await matcher.match(group)
                allUpdates.append(contentsOf: matched.changes)
                allDisplays.append(contentsOf: matched.displayChanges)
                resolved.formUnion(matched.resolvedPersistentIDs)
                progress = 0.15 + 0.65 * Double(index + 1) / Double(sortedGroups.count)
            }

            if allUpdates.isEmpty {
                unresolvedTracks = tracks.filter {
                    !resolved.contains($0.persistentID)
                }
                classifyUnresolved()
                skippedCount = unresolvedTracks.count
                if !isDryRun {
                    state.lastSuccessfulRun = runStart
                    state.pendingPersistentIDs = tracks
                        .map(\.persistentID)
                        .filter { !resolved.contains($0) }
                    try storage.saveState(state)
                }
                changes = []
                status = skippedCount == 0
                    ? "检查完成，新增歌曲的名称已经正确"
                    : "检查完成，\(skippedCount) 首无法可靠匹配"
                progress = 1
                isRunning = false
                refreshUndoAvailability()
                return
            }

            if isDryRun {
                changes = allDisplays
                let changedIDs = Set(allUpdates.map(\.persistentID))
                unresolvedTracks = tracks.filter {
                    !resolved.contains($0.persistentID)
                        && !changedIDs.contains($0.persistentID)
                }
                classifyUnresolved()
                changedCount = allUpdates.count
                skippedCount = unresolvedTracks.count
                let previewURL = storage.rootURL
                    .appendingPathComponent("last-preview.json")
                try? JSONEncoder()
                    .encode(allUpdates)
                    .write(to: previewURL, options: .atomic)
                status = "预览完成：将修正 \(changedCount) 首歌曲"
                progress = 1
                isRunning = false
                refreshUndoAvailability()
                return
            }

            let changedIDs = Set(allUpdates.map(\.persistentID))
            let changedTracks = tracks.filter {
                changedIDs.contains($0.persistentID)
            }
            let backupURL = try storage.saveBackup(
                previousState: state,
                tracks: changedTracks
            )

            status = "正在写入 Apple Music…"
            let result = try await music.applyUpdates(allUpdates)
            if !result.missing.isEmpty {
                throw AppError.message(
                    "有 \(result.missing.count) 首歌在写入前已不在资料库中。"
                )
            }

            state.lastSuccessfulRun = runStart
            state.lastBackupPath = backupURL.path
            state.pendingPersistentIDs = tracks
                .map(\.persistentID)
                .filter { !resolved.contains($0) && !changedIDs.contains($0) }
            try storage.saveState(state)

            changes = allDisplays
            unresolvedTracks = tracks.filter {
                !resolved.contains($0.persistentID)
                    && !changedIDs.contains($0.persistentID)
            }
            classifyUnresolved()
            changedCount = allDisplays.count
            skippedCount = unresolvedTracks.count
            progress = 1
            status = changedCount > 0
                ? "完成：已修正 \(changedCount) 首歌曲"
                : "检查完成，歌曲名称已经正确"
            isRunning = false
            refreshUndoAvailability()
        } catch {
            errorMessage = error.localizedDescription
            unresolvedTracks = []
            attentionTracks = []
            likelyCorrectTracks = []
            status = "处理未完成"
            progress = 0
            isRunning = false
            refreshUndoAvailability()
        }
    }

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
        let updates = backup.entries.map {
            TrackUpdate(
                persistentID: $0.persistentID,
                name: $0.name,
                sortName: $0.sortName,
                album: $0.album,
                sortAlbum: $0.sortAlbum,
                artist: $0.artist,
                sortArtist: $0.sortArtist,
                albumArtist: $0.albumArtist,
                sortAlbumArtist: $0.sortAlbumArtist
            )
        }

        do {
            _ = try await music.applyUpdates(updates)
            var restored = backup.previousState
            restored.lastBackupPath = nil
            try storage.saveState(restored)
            try? FileManager.default.removeItem(at: url)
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

    private func refreshUndoAvailability() {
        canUndo = storage.loadLatestBackup() != nil
    }

    func fetchCandidates(
        for track: TrackSnapshot,
        customQuery: String? = nil
    ) async -> [CandidateOption] {
        let queryArtist: String
        let queryTerm: String
        if let custom = customQuery?.trimmingCharacters(in: .whitespacesAndNewlines), !custom.isEmpty {
            queryArtist = ""
            queryTerm = custom
        } else {
            let rules = (try? loadRules()) ?? .empty
            let mappedArtist = rules.artists[track.artist] ?? track.artist
            queryArtist = mappedArtist.isEmpty ? track.albumArtist : mappedArtist
            queryTerm = track.name
        }

        let storefronts: [(code: String, lang: String, label: String)]
        if likelyChineseMetadata(track) {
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
                else if normalized(trackName).contains(normalized(track.name))
                            || normalized(track.name).contains(normalized(trackName)) {
                    score += 18
                }
                if normalized(artistName) == normalized(track.artist)
                    || normalized(artistName) == normalized(queryArtist) {
                    score += 35
                } else if normalized(artistName).contains(normalized(track.artist))
                            || normalized(track.artist).contains(normalized(artistName)) {
                    score += 16
                }
                if normalized(collectionName) == normalized(track.album) {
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
                    trackName: trackName,
                    collectionName: collectionName,
                    artistName: artistName,
                    trackNumber: item.trackNumber,
                    durationSeconds: durationSec,
                    storefrontLabel: store.label,
                    artworkUrl: item.artworkUrl100
                )
                scored.append((score, option))
            }
        }

        return scored
            .sorted { $0.score > $1.score }
            .prefix(10)
            .map(\.option)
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

            unresolvedTracks.removeAll { $0.persistentID == track.persistentID }
            classifyUnresolved()
            skippedCount = unresolvedTracks.count

            if hasMetadataChange {
                let display = DisplayChange(
                    persistentID: track.persistentID,
                    oldTitle: track.name,
                    newTitle: finalTitle,
                    oldAlbum: track.album,
                    newAlbum: finalAlbum,
                    oldArtist: track.artist,
                    newArtist: finalArtist
                )
                changes.removeAll { $0.persistentID == track.persistentID }
                changes.insert(display, at: 0)
                changedCount = changes.count
                status = "已更新「\(finalTitle)」并加入忽略列表"
            } else {
                status = "已忽略「\(track.name)」，后续扫描不再提示"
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

            unresolvedTracks.removeAll { ids.contains($0.persistentID) }
            classifyUnresolved()
            skippedCount = unresolvedTracks.count
            status = tracks.count == 1
                ? "已忽略「\(tracks[0].name)」，后续扫描不再提示"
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

    private func classifyUnresolved() {
        attentionTracks = unresolvedTracks.filter(likelyNeedsJapaneseMetadata)
        likelyCorrectTracks = unresolvedTracks.filter {
            !likelyNeedsJapaneseMetadata($0)
        }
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
