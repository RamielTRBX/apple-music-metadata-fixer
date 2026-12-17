import Foundation

struct TrackSnapshot: Codable, Identifiable, Hashable {
    let persistentID: String
    let databaseID: Int
    let name: String
    let artist: String
    let albumArtist: String
    let album: String
    let sortName: String?
    let sortAlbum: String?
    let sortArtist: String?
    let sortAlbumArtist: String?
    let genre: String
    let discNumber: Int
    let discCount: Int
    let trackNumber: Int
    let trackCount: Int
    let duration: Double
    let dateAdded: Double
    let artworkHexPath: String?
    var artworkHash: UInt64?

    var id: String { persistentID }
    var position: String {
        if discCount > 1 {
            return "Disc \(discNumber) · 曲 \(trackNumber)"
        }
        return "曲 \(trackNumber)"
    }

    var isPlaceholder: Bool {
        let cleanName = name.trimmingCharacters(in: .whitespacesAndNewlines)
        let cleanAlbum = album.trimmingCharacters(in: .whitespacesAndNewlines)
        return trackNumber == 0
            && !cleanName.isEmpty
            && !cleanAlbum.isEmpty
            && cleanName.allSatisfy(\.isNumber)
            && cleanAlbum.allSatisfy(\.isNumber)
    }
}

enum ScanScope: Equatable {
    case incremental
    case fullLibrary(includeIgnored: Bool)
    case musicSelection
    case selectedAlbums(persistentIDs: [String], label: String)
    case droppedFiles(paths: [String])

    var metricTitle: String {
        switch self {
        case .incremental:
            return "新增扫描"
        case .fullLibrary:
            return "全库扫描"
        case .musicSelection:
            return "选中扫描"
        case .selectedAlbums:
            return "选定专辑"
        case .droppedFiles:
            return "拖入扫描"
        }
    }

    var advancesCheckpoint: Bool {
        switch self {
        case .incremental, .fullLibrary:
            return true
        case .musicSelection, .selectedAlbums, .droppedFiles:
            return false
        }
    }

    var respectsIgnoredList: Bool {
        switch self {
        case .incremental:
            return true
        case .fullLibrary(let includeIgnored):
            return !includeIgnored
        case .musicSelection, .selectedAlbums, .droppedFiles:
            return false
        }
    }
}

enum ReadMode: String, Codable {
    case incremental
    case fullLibrary
    case selection
    case persistentIDs
    case filePaths
    case listCatalog
}

struct ReadRequest: Codable {
    let mode: ReadMode
    let since: Double
    let pendingPersistentIDs: [String]
    let targetPersistentIDs: [String]
    let targetFilePaths: [String]
    let artworkDirectory: String
    let includeArtwork: Bool
}

struct LibraryAlbumSummary: Identifiable, Hashable {
    let id: String
    let album: String
    let artist: String
    let trackPersistentIDs: [String]
    let trackNames: [String]
    let latestDateAdded: Double

    var displayAlbum: String {
        let trimmed = album.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? "未知专辑" : trimmed
    }

    var displayArtist: String {
        let trimmed = artist.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? "未知艺人" : trimmed
    }

    var trackCount: Int { trackPersistentIDs.count }

    func matchesSearch(_ query: String) -> Bool {
        let clean = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !clean.isEmpty else { return true }
        let normQuery = normalized(clean)
        if !normQuery.isEmpty {
            if normalized(album).contains(normQuery)
                || normalized(artist).contains(normQuery)
                || trackNames.contains(where: { normalized($0).contains(normQuery) }) {
                return true
            }
        }
        return album.localizedCaseInsensitiveContains(clean)
            || artist.localizedCaseInsensitiveContains(clean)
            || trackNames.contains(where: { $0.localizedCaseInsensitiveContains(clean) })
    }
}

struct TrackUpdate: Codable, Identifiable, Hashable {
    var persistentID: String
    var name: String?
    var sortName: String?
    var album: String?
    var sortAlbum: String?
    var artist: String?
    var sortArtist: String?
    var albumArtist: String?
    var sortAlbumArtist: String?

    var id: String { persistentID }
}

struct ApplyRequest: Codable {
    let updates: [TrackUpdate]
}

struct ApplyResult: Codable {
    let updated: Int
    let missing: [String]
    let failed: [String]?
}

struct BackupEntry: Codable, Hashable {
    let persistentID: String
    let name: String
    let album: String
    let artist: String
    let albumArtist: String
    let sortName: String
    let sortAlbum: String
    let sortArtist: String
    let sortAlbumArtist: String

    init(
        persistentID: String,
        name: String,
        album: String,
        artist: String,
        albumArtist: String,
        sortName: String,
        sortAlbum: String,
        sortArtist: String,
        sortAlbumArtist: String
    ) {
        self.persistentID = persistentID
        self.name = name
        self.album = album
        self.artist = artist
        self.albumArtist = albumArtist
        self.sortName = sortName
        self.sortAlbum = sortAlbum
        self.sortArtist = sortArtist
        self.sortAlbumArtist = sortAlbumArtist
    }

    init(track: TrackSnapshot) {
        self.persistentID = track.persistentID
        self.name = track.name
        self.album = track.album
        self.artist = track.artist
        self.albumArtist = track.albumArtist
        self.sortName = track.sortName ?? ""
        self.sortAlbum = track.sortAlbum ?? ""
        self.sortArtist = track.sortArtist ?? ""
        self.sortAlbumArtist = track.sortAlbumArtist ?? ""
    }

    var revertUpdate: TrackUpdate {
        TrackUpdate(
            persistentID: persistentID,
            name: name,
            sortName: sortName,
            album: album,
            sortAlbum: sortAlbum,
            artist: artist,
            sortArtist: sortArtist,
            albumArtist: albumArtist,
            sortAlbumArtist: sortAlbumArtist
        )
    }
}

struct AppState: Codable {
    var lastSuccessfulRun: Date?
    var pendingPersistentIDs: [String]
    var ignoredPersistentIDs: [String]
    var lastBackupPath: String?
    var requireConfirmation: Bool

    init(
        lastSuccessfulRun: Date?,
        pendingPersistentIDs: [String],
        ignoredPersistentIDs: [String] = [],
        lastBackupPath: String?,
        requireConfirmation: Bool = true
    ) {
        self.lastSuccessfulRun = lastSuccessfulRun
        self.pendingPersistentIDs = pendingPersistentIDs
        self.ignoredPersistentIDs = ignoredPersistentIDs
        self.lastBackupPath = lastBackupPath
        self.requireConfirmation = requireConfirmation
    }

    private enum CodingKeys: String, CodingKey {
        case lastSuccessfulRun
        case pendingPersistentIDs
        case ignoredPersistentIDs
        case lastBackupPath
        case requireConfirmation
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        lastSuccessfulRun = try container.decodeIfPresent(Date.self, forKey: .lastSuccessfulRun)
        pendingPersistentIDs = try container.decodeIfPresent([String].self, forKey: .pendingPersistentIDs) ?? []
        ignoredPersistentIDs = try container.decodeIfPresent([String].self, forKey: .ignoredPersistentIDs) ?? []
        lastBackupPath = try container.decodeIfPresent(String.self, forKey: .lastBackupPath)
        requireConfirmation = try container.decodeIfPresent(Bool.self, forKey: .requireConfirmation) ?? true
    }

    static let empty = AppState(
        lastSuccessfulRun: nil,
        pendingPersistentIDs: [],
        ignoredPersistentIDs: [],
        lastBackupPath: nil,
        requireConfirmation: true
    )
}

struct ManualResolutionRecord: Codable, Identifiable, Hashable {
    let id: UUID
    let persistentID: String
    let date: Date
    let action: String
    let oldTitle: String
    let newTitle: String
    let oldAlbum: String
    let newAlbum: String
    let oldArtist: String
    let newArtist: String
    let oldAlbumArtist: String
    let newAlbumArtist: String
    let oldSortName: String
    let oldSortAlbum: String
    let oldSortArtist: String
    let oldSortAlbumArtist: String
    let duration: Double
    let trackNumber: Int
    let discNumber: Int

    var hasMetadataChange: Bool {
        oldTitle != newTitle
            || oldAlbum != newAlbum
            || oldArtist != newArtist
            || oldAlbumArtist != newAlbumArtist
    }

    var backupEntry: BackupEntry {
        BackupEntry(
            persistentID: persistentID,
            name: oldTitle,
            album: oldAlbum,
            artist: oldArtist,
            albumArtist: oldAlbumArtist,
            sortName: oldSortName,
            sortAlbum: oldSortAlbum,
            sortArtist: oldSortArtist,
            sortAlbumArtist: oldSortAlbumArtist
        )
    }
}

struct CandidateOption: Identifiable, Hashable {
    let id: String
    let collectionId: Int?
    let trackName: String
    let collectionName: String
    let artistName: String
    let trackNumber: Int?
    let durationSeconds: Double?
    let storefrontCode: String
    let storefrontLang: String
    let storefrontLabel: String
    let artworkUrl: String?
}

struct RunBackup: Codable {
    let createdAt: Date
    let previousState: AppState
    let entries: [BackupEntry]
}

struct CuratedRules: Codable {
    var artists: [String: String]
    var albums: [String: String]
    var titles: [String: String]

    static let empty = CuratedRules(artists: [:], albums: [:], titles: [:])

    func hasRule(for track: TrackSnapshot) -> Bool {
        artists[track.artist] != nil
            || artists[track.albumArtist] != nil
            || albums[track.album] != nil
            || titles[titleAliasKey(artist: track.artist, title: track.name)] != nil
    }
}

struct SearchResponse: Decodable {
    let resultCount: Int
    let results: [OnlineTrack]
}

struct OnlineTrack: Decodable {
    let artistName: String?
    let collectionId: Int?
    let collectionName: String?
    let trackName: String?
    let trackNumber: Int?
    let discNumber: Int?
    let trackCount: Int?
    let releaseDate: String?
    let trackTimeMillis: Int?
    let artworkUrl100: String?
    let primaryGenreName: String?
}

struct DisplayChange: Identifiable, Codable, Hashable {
    let persistentID: String
    let oldTitle: String
    let newTitle: String
    let oldAlbum: String
    let newAlbum: String
    let oldArtist: String
    let newArtist: String
    var storefrontLabel: String? = nil
    var backupEntry: BackupEntry? = nil

    var id: String { persistentID }
}

struct StagedChange: Identifiable, Hashable {
    let track: TrackSnapshot
    var update: TrackUpdate
    var display: DisplayChange
    var isSelected: Bool
    var storefrontLabel: String

    var id: String { track.persistentID }
}

enum AppError: LocalizedError {
    case message(String)

    var errorDescription: String? {
        switch self {
        case .message(let text):
            return text
        }
    }
}

func normalized(_ value: String) -> String {
    let comparable = value.applyingTransform(
        StringTransform("Hant-Hans"),
        reverse: false
    ) ?? value
    let folded = comparable
        .folding(
            options: [.caseInsensitive, .diacriticInsensitive, .widthInsensitive],
            locale: Locale(identifier: "ja_JP")
        )
        .lowercased()
    let kept = folded.unicodeScalars.filter { scalar in
        CharacterSet.alphanumerics.contains(scalar)
    }
    return String(String.UnicodeScalarView(kept))
}

func containsJapanese(_ value: String) -> Bool {
    value.unicodeScalars.contains { scalar in
        switch scalar.value {
        case 0x3040...0x30FF, 0x3400...0x9FFF, 0xF900...0xFAFF:
            return true
        default:
            return false
        }
    }
}

func containsKana(_ value: String) -> Bool {
    value.unicodeScalars.contains { scalar in
        (0x3040...0x30FF).contains(scalar.value)
    }
}

func containsHan(_ value: String) -> Bool {
    value.unicodeScalars.contains { scalar in
        (0x3400...0x9FFF).contains(scalar.value)
            || (0xF900...0xFAFF).contains(scalar.value)
    }
}

private let knownChineseGenres: Set<String> = [
    "mandopop",
    "cantopop/hk-pop",
    "cantopop",
    "c-pop",
    "chinese",
    "chinese pop",
    "chinese rock",
    "chinese hip-hop",
    "华语流行",
    "華語流行",
    "粤语流行",
    "粵語流行",
    "国语流行",
    "國語流行",
    "中国摇滚"
]

private let knownJapaneseGenres: Set<String> = [
    "j-pop",
    "j-rock",
    "japanese pop",
    "japanese rock",
    "kayokyoku",
    "enka",
    "anime",
    "vocaloid",
    "video game",
    "tv soundtrack",
    "j-hip-hop",
    "j-indie",
    "city pop"
]

func isExplicitChineseGenre(_ genre: String) -> Bool {
    knownChineseGenres.contains(genre.trimmingCharacters(in: .whitespacesAndNewlines).lowercased())
}

func isExplicitJapaneseGenre(_ genre: String) -> Bool {
    knownJapaneseGenres.contains(genre.trimmingCharacters(in: .whitespacesAndNewlines).lowercased())
}

func likelyChineseMetadata(_ track: TrackSnapshot, rules: CuratedRules = .empty) -> Bool {
    if isExplicitJapaneseGenre(track.genre) || rules.hasRule(for: track) {
        return false
    }
    let hasKana = containsKana(track.name)
        || containsKana(track.album)
        || containsKana(track.artist)
        || containsKana(track.albumArtist)
    if hasKana {
        return false
    }
    if isExplicitChineseGenre(track.genre) {
        return true
    }
    let artistHasHan = containsHan(track.artist) || containsHan(track.albumArtist)
    return artistHasHan
}

func likelyNeedsJapaneseMetadata(_ track: TrackSnapshot, rules: CuratedRules = .empty) -> Bool {
    if isExplicitJapaneseGenre(track.genre) || rules.hasRule(for: track) {
        return true
    }
    if containsKana(track.name) || containsKana(track.album) || containsKana(track.artist) {
        return true
    }
    if containsHan(track.name) || containsHan(track.album) {
        return !likelyChineseMetadata(track, rules: rules)
    }
    return false
}

func storefrontDisplayLabel(for country: String) -> String {
    switch country.lowercased() {
    case "jp": return "日本区"
    case "cn": return "中国区"
    case "hk": return "香港区"
    case "us": return "美区"
    default: return country.uppercased()
    }
}

func titleAliasKey(artist: String, title: String) -> String {
    "\(normalized(artist))|\(normalized(title))"
}
