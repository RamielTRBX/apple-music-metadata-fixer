import Foundation

actor ITunesClient {
    private static let userAgent = "AppleMusicMetadataFixer/1.5"
    private var cache: [String: [OnlineTrack]] = [:]
    private var artworkCache: [String: UInt64?] = [:]

    func search(
        artist: String,
        album: String,
        country: String = "jp",
        lang: String = "ja_jp"
    ) async throws -> [OnlineTrack] {
        try Task.checkCancellation()
        let term = [artist, album]
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
            .joined(separator: " ")
        guard !term.isEmpty else { return [] }

        let key = "\(country)|\(lang)|\(normalized(term))"
        if let cached = cache[key] {
            return cached
        }

        var components = URLComponents(string: "https://itunes.apple.com/search")!
        components.queryItems = [
            URLQueryItem(name: "term", value: term),
            URLQueryItem(name: "entity", value: "song"),
            URLQueryItem(name: "country", value: country),
            URLQueryItem(name: "lang", value: lang),
            URLQueryItem(name: "limit", value: "200")
        ]
        var request = URLRequest(url: components.url!)
        request.timeoutInterval = 20
        request.setValue(Self.userAgent, forHTTPHeaderField: "User-Agent")

        var lastError: Error = AppError.message("在线曲库查询失败。")
        for attempt in 0..<3 {
            try Task.checkCancellation()
            do {
                let (data, response) = try await URLSession.shared.data(for: request)
                guard let http = response as? HTTPURLResponse else {
                    throw AppError.message("联网查询没有返回有效响应。")
                }
                if http.statusCode == 429 || (500..<600).contains(http.statusCode) {
                    lastError = http.statusCode == 429
                        ? AppError.message("在线曲库暂时限制了查询，请稍后再试。")
                        : AppError.message("在线曲库服务暂时不可用（HTTP \(http.statusCode)）。")
                    if attempt < 2 {
                        let backoffMs = UInt64(600 * (1 << attempt))
                        try await Task.sleep(nanoseconds: backoffMs * 1_000_000)
                        continue
                    }
                    throw lastError
                }
                guard (200..<300).contains(http.statusCode) else {
                    throw AppError.message("在线曲库查询失败（HTTP \(http.statusCode)）。")
                }

                let payload = try JSONDecoder().decode(SearchResponse.self, from: data)
                cache[key] = payload.results
                try await Task.sleep(nanoseconds: 180_000_000)
                return payload.results
            } catch is CancellationError {
                throw CancellationError()
            } catch {
                lastError = error
                if attempt < 2 {
                    let backoffMs = UInt64(500 * (1 << attempt))
                    try await Task.sleep(nanoseconds: backoffMs * 1_000_000)
                    continue
                }
            }
        }
        throw lastError
    }

    func lookupCollectionHeader(
        id: Int,
        country: String = "us",
        lang: String = "en_us"
    ) async -> OnlineTrack? {
        if Task.isCancelled { return nil }
        let key = "header|\(country)|\(lang)|\(id)"
        if let cached = cache[key] {
            return cached.first
        }

        var components = URLComponents(string: "https://itunes.apple.com/lookup")!
        components.queryItems = [
            URLQueryItem(name: "id", value: String(id)),
            URLQueryItem(name: "country", value: country),
            URLQueryItem(name: "lang", value: lang)
        ]
        var request = URLRequest(url: components.url!)
        request.timeoutInterval = 15
        request.setValue(Self.userAgent, forHTTPHeaderField: "User-Agent")

        guard
            let (data, response) = try? await URLSession.shared.data(for: request),
            let http = response as? HTTPURLResponse,
            (200..<300).contains(http.statusCode),
            let payload = try? JSONDecoder().decode(SearchResponse.self, from: data)
        else {
            cache[key] = []
            return nil
        }
        cache[key] = payload.results
        return payload.results.first
    }

    func lookupCollectionTracks(
        id: Int,
        country: String = "jp",
        lang: String = "ja_jp"
    ) async throws -> [OnlineTrack] {
        try Task.checkCancellation()
        let key = "tracks|\(country)|\(lang)|\(id)"
        if let cached = cache[key] {
            return cached
        }

        var components = URLComponents(string: "https://itunes.apple.com/lookup")!
        components.queryItems = [
            URLQueryItem(name: "id", value: String(id)),
            URLQueryItem(name: "entity", value: "song"),
            URLQueryItem(name: "country", value: country),
            URLQueryItem(name: "lang", value: lang),
            URLQueryItem(name: "limit", value: "200")
        ]
        var request = URLRequest(url: components.url!)
        request.timeoutInterval = 20
        request.setValue(Self.userAgent, forHTTPHeaderField: "User-Agent")

        let (data, response) = try await URLSession.shared.data(for: request)
        guard let http = response as? HTTPURLResponse,
              (200..<300).contains(http.statusCode) else {
            throw AppError.message("无法读取该专辑的完整曲目列表。")
        }
        let payload = try JSONDecoder().decode(SearchResponse.self, from: data)
        let songs = payload.results.filter { $0.trackName != nil && $0.collectionId != nil }
        cache[key] = songs
        try? await Task.sleep(nanoseconds: 140_000_000)
        return songs
    }

    func artworkHash(urlString: String) async -> UInt64? {
        if Task.isCancelled { return nil }
        if let cached = artworkCache[urlString] {
            return cached
        }
        let highResolution = urlString
            .replacingOccurrences(of: "100x100bb", with: "600x600bb")
            .replacingOccurrences(of: "100x100-75", with: "600x600-75")
        guard let url = URL(string: highResolution) else {
            artworkCache[urlString] = nil
            return nil
        }
        var request = URLRequest(url: url)
        request.timeoutInterval = 15
        request.setValue(Self.userAgent, forHTTPHeaderField: "User-Agent")
        guard
            let (data, response) = try? await URLSession.shared.data(for: request),
            let http = response as? HTTPURLResponse,
            (200..<300).contains(http.statusCode),
            data.count <= 12_000_000
        else {
            artworkCache[urlString] = nil
            return nil
        }
        let hash = ArtworkHasher.hash(imageData: data)
        artworkCache[urlString] = hash
        return hash
    }
}
