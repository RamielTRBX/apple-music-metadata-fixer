import Foundation

struct MusicAutomation {
    private let storage: AppStorage

    init(storage: AppStorage) {
        self.storage = storage
    }

    func readTracks(
        scope: ScanScope,
        since: Date,
        pendingPersistentIDs: [String]
    ) async throws -> [TrackSnapshot] {
        let artworkDirectory = try storage.makeTemporaryDirectory(prefix: "artwork")
        defer { try? FileManager.default.removeItem(at: artworkDirectory) }

        let request: ReadRequest
        switch scope {
        case .incremental:
            request = ReadRequest(
                mode: .incremental,
                since: since.timeIntervalSince1970 * 1000,
                pendingPersistentIDs: pendingPersistentIDs,
                targetPersistentIDs: [],
                targetFilePaths: [],
                artworkDirectory: artworkDirectory.path,
                includeArtwork: true
            )
        case .fullLibrary:
            request = ReadRequest(
                mode: .fullLibrary,
                since: 0,
                pendingPersistentIDs: [],
                targetPersistentIDs: [],
                targetFilePaths: [],
                artworkDirectory: artworkDirectory.path,
                includeArtwork: true
            )
        case .musicSelection:
            request = ReadRequest(
                mode: .selection,
                since: 0,
                pendingPersistentIDs: [],
                targetPersistentIDs: [],
                targetFilePaths: [],
                artworkDirectory: artworkDirectory.path,
                includeArtwork: true
            )
        case .selectedAlbums(let persistentIDs, _):
            request = ReadRequest(
                mode: .persistentIDs,
                since: 0,
                pendingPersistentIDs: [],
                targetPersistentIDs: persistentIDs,
                targetFilePaths: [],
                artworkDirectory: artworkDirectory.path,
                includeArtwork: true
            )
        case .droppedFiles(let paths):
            request = ReadRequest(
                mode: .filePaths,
                since: 0,
                pendingPersistentIDs: [],
                targetPersistentIDs: [],
                targetFilePaths: paths,
                artworkDirectory: artworkDirectory.path,
                includeArtwork: true
            )
        }

        let data = try await executeScript(
            resource: "music_read",
            request: request
        )
        let decoded = try JSONDecoder().decode([TrackSnapshot].self, from: data)
        var hashMemo: [String: UInt64?] = [:]
        return decoded.map { raw in
            var track = raw
            if let path = track.artworkHexPath {
                if let cached = hashMemo[path] {
                    track.artworkHash = cached
                } else {
                    let computed = ArtworkHasher.hash(hexDescriptor: path)
                    hashMemo[path] = computed
                    track.artworkHash = computed
                }
            }
            return track
        }
    }

    func listAlbums() async throws -> [LibraryAlbumSummary] {
        let request = ReadRequest(
            mode: .listCatalog,
            since: 0,
            pendingPersistentIDs: [],
            targetPersistentIDs: [],
            targetFilePaths: [],
            artworkDirectory: "",
            includeArtwork: false
        )
        let data = try await executeScript(
            resource: "music_read",
            request: request
        )
        let tracks = try JSONDecoder()
            .decode([TrackSnapshot].self, from: data)
            .filter { !$0.isPlaceholder }

        let grouped = Dictionary(grouping: tracks) { track -> String in
            let groupArtist = track.albumArtist.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                ? track.artist
                : track.albumArtist
            let normArtist = normalized(groupArtist)
            let normAlbum = normalized(track.album)
            if normAlbum.isEmpty && normArtist.isEmpty {
                return "single:\(track.persistentID)"
            }
            return "\(normArtist)|\(normAlbum)"
        }

        return grouped.compactMap { key, items -> LibraryAlbumSummary? in
            guard let first = items.first else { return nil }
            let ordered = items.sorted {
                if $0.discNumber != $1.discNumber {
                    return $0.discNumber < $1.discNumber
                }
                if $0.trackNumber != $1.trackNumber {
                    return $0.trackNumber < $1.trackNumber
                }
                return $0.name < $1.name
            }
            let representativeArtist = first.albumArtist.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                ? first.artist
                : first.albumArtist
            let latestAdded = items.map(\.dateAdded).max() ?? 0
            return LibraryAlbumSummary(
                id: key,
                album: first.album,
                artist: representativeArtist,
                trackPersistentIDs: ordered.map(\.persistentID),
                trackNames: ordered.map(\.name),
                latestDateAdded: latestAdded
            )
        }
        .sorted { lhs, rhs in
            if lhs.latestDateAdded != rhs.latestDateAdded {
                return lhs.latestDateAdded > rhs.latestDateAdded
            }
            return lhs.displayAlbum.localizedStandardCompare(rhs.displayAlbum) == .orderedAscending
        }
    }

    func applyUpdates(_ updates: [TrackUpdate]) async throws -> ApplyResult {
        guard !updates.isEmpty else {
            return ApplyResult(updated: 0, missing: [], failed: [])
        }
        let data = try await executeScript(
            resource: "music_apply",
            request: ApplyRequest(updates: updates)
        )
        return try JSONDecoder().decode(ApplyResult.self, from: data)
    }

    private func executeScript<T: Encodable>(
        resource: String,
        request: T
    ) async throws -> Data {
        let token = UUID().uuidString
        let requestURL = try storage.writeTemporary(
            request,
            name: "\(resource)-request-\(token).json"
        )
        let responseURL = storage.temporaryURL
            .appendingPathComponent("\(resource)-response-\(token).json")
        let scriptURL = try scriptURL(named: resource)

        defer {
            try? FileManager.default.removeItem(at: requestURL)
            try? FileManager.default.removeItem(at: responseURL)
        }

        return try await Task.detached(priority: .userInitiated) {
            let process = Process()
            process.executableURL = URL(fileURLWithPath: "/usr/bin/osascript")
            process.arguments = [
                "-l",
                "JavaScript",
                scriptURL.path,
                requestURL.path,
                responseURL.path
            ]
            let errorPipe = Pipe()
            process.standardError = errorPipe
            process.standardOutput = Pipe()

            do {
                try process.run()
            } catch {
                throw AppError.message("无法启动 Apple Music 自动化：\(error.localizedDescription)")
            }
            process.waitUntilExit()

            guard process.terminationStatus == 0 else {
                let errorData = errorPipe.fileHandleForReading.readDataToEndOfFile()
                let detail = String(data: errorData, encoding: .utf8)?
                    .trimmingCharacters(in: .whitespacesAndNewlines)
                throw AppError.message(
                    detail?.isEmpty == false
                        ? detail!
                        : "Apple Music 没有响应。请在首次运行时允许自动化权限。"
                )
            }
            guard let data = try? Data(contentsOf: responseURL) else {
                throw AppError.message("Apple Music 返回了空结果。")
            }
            return data
        }.value
    }

    private func scriptURL(named name: String) throws -> URL {
        if let url = Bundle.main.url(forResource: name, withExtension: "js") {
            return url
        }
        let sourceDirectory = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .appendingPathComponent("Resources", isDirectory: true)
        let fallback = sourceDirectory.appendingPathComponent("\(name).js")
        guard FileManager.default.fileExists(atPath: fallback.path) else {
            throw AppError.message("缺少内部脚本：\(name).js")
        }
        return fallback
    }
}
