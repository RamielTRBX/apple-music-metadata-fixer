import Foundation

struct MatchedItem {
    let track: TrackSnapshot
    let update: TrackUpdate
    let display: DisplayChange
    let storefrontLabel: String
}

struct MatchedGroup {
    let items: [MatchedItem]
    let resolvedPersistentIDs: Set<String>
}

struct MetadataMatcher {
    let rules: CuratedRules
    let client: ITunesClient

    func match(_ tracks: [TrackSnapshot]) async -> MatchedGroup {
        guard let first = tracks.first else {
            return MatchedGroup(items: [], resolvedPersistentIDs: [])
        }
        if Task.isCancelled {
            return MatchedGroup(items: [], resolvedPersistentIDs: [])
        }

        let curatedArtist = rules.artists[first.artist] ?? first.artist
        let curatedAlbum = rules.albums[first.album] ?? first.album
        let distinctArtists = Set(tracks.map { normalized($0.artist) }.filter { !$0.isEmpty })
        let isCompilation = distinctArtists.count >= 3
            || tracks.contains { ["群星", "Various Artists", "Compilation"].contains($0.albumArtist) }
        let searchAlbum = curatedAlbum.isEmpty ? first.album : curatedAlbum
        let searchArtist: String
        if isCompilation && !searchAlbum.isEmpty {
            // For multi-artist compilations / box sets, querying by album title alone
            // avoids biasing iTunes Search toward a single track's artist.
            searchArtist = ""
        } else {
            searchArtist = curatedArtist.isEmpty ? first.albumArtist : curatedArtist
        }

        let hasCurated = tracks.contains(where: { rules.hasRule(for: $0) })
        let isChineseGroup = !hasCurated && !isCompilation && tracks.contains(where: {
            likelyChineseMetadata($0, rules: rules)
        })
        let needsJapaneseGroup = hasCurated || tracks.contains(where: {
            likelyNeedsJapaneseMetadata($0, rules: rules)
        })

        let storefronts: [(country: String, lang: String)]
        if isChineseGroup {
            storefronts = [("cn", "zh_cn"), ("hk", "zh_hk"), ("jp", "ja_jp")]
        } else if needsJapaneseGroup {
            storefronts = [("jp", "ja_jp"), ("us", "en_us")]
        } else {
            storefronts = [("jp", "ja_jp"), ("us", "en_us"), ("cn", "zh_cn")]
        }

        var candidate: CandidateCollection?
        var anyNetworkSucceeded = false

        for store in storefronts {
            if Task.isCancelled {
                return MatchedGroup(items: [], resolvedPersistentIDs: [])
            }
            do {
                let results = try await client.search(
                    artist: searchArtist,
                    album: searchAlbum,
                    country: store.country,
                    lang: store.lang
                )
                anyNetworkSucceeded = true
                candidate = await bestCandidate(
                    from: results,
                    tracks: tracks,
                    artist: searchArtist,
                    album: searchAlbum,
                    storefrontCountry: store.country,
                    storefrontLang: store.lang,
                    preferJapaneseTitles: needsJapaneseGroup,
                    isTitleFallback: false
                )
                if candidate != nil {
                    break
                }
            } catch is CancellationError {
                return MatchedGroup(items: [], resolvedPersistentIDs: [])
            } catch {
                continue
            }
        }

        if candidate == nil {
            for store in storefronts.prefix(2) {
                if Task.isCancelled {
                    return MatchedGroup(items: [], resolvedPersistentIDs: [])
                }
                do {
                    let titleResults = try await client.search(
                        artist: searchArtist,
                        album: first.name,
                        country: store.country,
                        lang: store.lang
                    )
                    anyNetworkSucceeded = true
                    candidate = await bestCandidate(
                        from: titleResults,
                        tracks: tracks,
                        artist: searchArtist,
                        album: searchAlbum,
                        storefrontCountry: store.country,
                        storefrontLang: store.lang,
                        preferJapaneseTitles: needsJapaneseGroup,
                        isTitleFallback: true
                    )
                    if candidate != nil {
                        break
                    }
                } catch is CancellationError {
                    return MatchedGroup(items: [], resolvedPersistentIDs: [])
                } catch {
                    continue
                }
            }
        }

        if !anyNetworkSucceeded {
            return directCuratedChanges(for: tracks)
        }

        var matchedItems: [MatchedItem] = []
        var resolved = Set<String>()
        let isJapaneseWork = needsJapaneseGroup
            || (candidate.map(collectionIsGenuineJapaneseWork) ?? false)

        for track in tracks {
            let mappedArtist = rules.artists[track.artist] ?? track.artist
            let mappedAlbum = rules.albums[track.album] ?? track.album
            let mappedAlbumArtist: String
            if ["群星", "Various Artists"].contains(track.albumArtist) {
                mappedAlbumArtist = track.albumArtist
            } else if track.albumArtist.isEmpty {
                mappedAlbumArtist = mappedArtist
            } else {
                mappedAlbumArtist = rules.artists[track.albumArtist] ?? track.albumArtist
            }
            let curatedTitle = rules.titles[
                titleAliasKey(artist: track.artist, title: track.name)
            ]

            var update = TrackUpdate(
                persistentID: track.persistentID,
                name: nil,
                sortName: nil,
                album: nil,
                sortAlbum: nil,
                artist: nil,
                sortArtist: nil,
                albumArtist: nil,
                sortAlbumArtist: nil
            )
            var sourceLabel = "内置规则"

            if let curatedTitle, curatedTitle != track.name {
                update.name = curatedTitle
                update.sortName = preferredSortValue(
                    oldValue: track.name,
                    oldSort: track.sortName,
                    newValue: curatedTitle
                )
            }

            if mappedAlbum != track.album {
                update.album = mappedAlbum
                update.sortAlbum = preferredSortValue(
                    oldValue: track.album,
                    oldSort: track.sortAlbum,
                    newValue: mappedAlbum
                )
            }

            if mappedArtist != track.artist {
                update.artist = mappedArtist
                update.sortArtist = preferredSortValue(
                    oldValue: track.artist,
                    oldSort: track.sortArtist,
                    newValue: mappedArtist
                )
            }

            if mappedAlbumArtist != track.albumArtist {
                update.albumArtist = mappedAlbumArtist
                update.sortAlbumArtist = preferredSortValue(
                    oldValue: track.albumArtist,
                    oldSort: track.sortAlbumArtist,
                    newValue: mappedAlbumArtist
                )
            }

            if let candidate {
                let onlineTrack = matchOnlineTrack(track, in: candidate.tracks)
                if let onlineTrack {
                    resolved.insert(track.persistentID)
                    sourceLabel = storefrontDisplayLabel(for: candidate.storefrontCountry)
                    let trackIsChinese = likelyChineseMetadata(track, rules: rules)

                    if let title = onlineTrack.trackName,
                       shouldUseOnlineText(
                           current: update.name ?? track.name,
                           candidate: title,
                           hasCurated: curatedTitle != nil,
                           storefrontCountry: candidate.storefrontCountry,
                           isChineseTrack: trackIsChinese,
                           isJapaneseCatalog: isJapaneseWork
                       ) {
                        update.name = title
                        update.sortName = preferredSortValue(
                            oldValue: track.name,
                            oldSort: track.sortName,
                            newValue: title
                        )
                    }

                    if let album = onlineTrack.collectionName,
                       shouldUseOnlineText(
                           current: update.album ?? track.album,
                           candidate: album,
                           hasCurated: rules.albums[track.album] != nil,
                           storefrontCountry: candidate.storefrontCountry,
                           isChineseTrack: trackIsChinese,
                           isJapaneseCatalog: isJapaneseWork
                       ) {
                        update.album = album
                        update.sortAlbum = preferredSortValue(
                            oldValue: track.album,
                            oldSort: track.sortAlbum,
                            newValue: album
                        )
                    }
                }
            }

            let finalTitle = update.name ?? track.name
            let finalAlbum = update.album ?? track.album
            let finalArtist = update.artist ?? track.artist
            if finalTitle != track.name
                || finalAlbum != track.album
                || update.artist != nil
                || update.albumArtist != nil {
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
                matchedItems.append(
                    MatchedItem(
                        track: track,
                        update: update,
                        display: display,
                        storefrontLabel: sourceLabel
                    )
                )
            }
            if curatedTitle != nil
                || mappedAlbum != track.album
                || mappedArtist != track.artist {
                resolved.insert(track.persistentID)
            }
        }

        return MatchedGroup(
            items: matchedItems,
            resolvedPersistentIDs: resolved
        )
    }

    private func directCuratedChanges(for tracks: [TrackSnapshot]) -> MatchedGroup {
        var items: [MatchedItem] = []
        var resolved = Set<String>()

        for track in tracks {
            let artist = rules.artists[track.artist] ?? track.artist
            let album = rules.albums[track.album] ?? track.album
            let albumArtist: String
            if ["群星", "Various Artists"].contains(track.albumArtist) {
                albumArtist = track.albumArtist
            } else if track.albumArtist.isEmpty {
                albumArtist = artist
            } else {
                albumArtist = rules.artists[track.albumArtist] ?? track.albumArtist
            }
            let title = rules.titles[
                titleAliasKey(artist: track.artist, title: track.name)
            ] ?? track.name

            if title != track.name
                || album != track.album
                || artist != track.artist
                || albumArtist != track.albumArtist {
                let update = TrackUpdate(
                    persistentID: track.persistentID,
                    name: title != track.name ? title : nil,
                    sortName: title != track.name
                        ? preferredSortValue(oldValue: track.name, oldSort: track.sortName, newValue: title)
                        : nil,
                    album: album != track.album ? album : nil,
                    sortAlbum: album != track.album
                        ? preferredSortValue(oldValue: track.album, oldSort: track.sortAlbum, newValue: album)
                        : nil,
                    artist: artist != track.artist ? artist : nil,
                    sortArtist: artist != track.artist
                        ? preferredSortValue(oldValue: track.artist, oldSort: track.sortArtist, newValue: artist)
                        : nil,
                    albumArtist: albumArtist != track.albumArtist ? albumArtist : nil,
                    sortAlbumArtist: albumArtist != track.albumArtist
                        ? preferredSortValue(oldValue: track.albumArtist, oldSort: track.sortAlbumArtist, newValue: albumArtist)
                        : nil
                )
                let display = DisplayChange(
                    persistentID: track.persistentID,
                    oldTitle: track.name,
                    newTitle: title,
                    oldAlbum: track.album,
                    newAlbum: album,
                    oldArtist: track.artist,
                    newArtist: artist,
                    storefrontLabel: "内置规则",
                    backupEntry: BackupEntry(track: track)
                )
                items.append(
                    MatchedItem(
                        track: track,
                        update: update,
                        display: display,
                        storefrontLabel: "内置规则"
                    )
                )
                resolved.insert(track.persistentID)
            }
        }

        return MatchedGroup(items: items, resolvedPersistentIDs: resolved)
    }
}

private struct CandidateCollection {
    let id: Int
    let name: String
    let tracks: [OnlineTrack]
    let score: Double
    let coverSimilarity: Double?
    let storefrontCountry: String
    let hasIdentitySignal: Bool
    let allTightPositionsMatch: Bool
}

private extension MetadataMatcher {
    func preferredSortValue(
        oldValue: String,
        oldSort: String?,
        newValue: String
    ) -> String {
        let trimmedSort = (oldSort ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmedSort.isEmpty,
           trimmedSort != oldValue,
           containsKana(trimmedSort),
           !containsHan(trimmedSort),
           containsHan(oldValue),
           containsHan(newValue) {
            return trimmedSort
        }
        return newValue
    }

    func containsHiraganaOrHan(_ value: String) -> Bool {
        if containsHan(value) { return true }
        return value.unicodeScalars.contains { scalar in
            (0x3040...0x309F).contains(scalar.value)
        }
    }

    /// Distinguishes genuine Japanese catalog works from Western releases whose
    /// titles were merely transliterated into pure Katakana in the JP storefront.
    func collectionIsGenuineJapaneseWork(_ collection: CandidateCollection) -> Bool {
        if containsHiraganaOrHan(collection.name) {
            return true
        }
        for item in collection.tracks {
            if let genre = item.primaryGenreName,
               isExplicitJapaneseGenre(genre)
                || ["アニメ", "歌謡曲", "演歌", "J-Pop"].contains(where: {
                    genre.localizedCaseInsensitiveContains($0)
                }) {
                return true
            }
            if containsHiraganaOrHan(item.artistName ?? "")
                || containsHiraganaOrHan(item.trackName ?? "") {
                return true
            }
        }
        return false
    }

    func bestCandidate(
        from results: [OnlineTrack],
        tracks: [TrackSnapshot],
        artist: String,
        album: String,
        storefrontCountry: String,
        storefrontLang: String,
        preferJapaneseTitles: Bool,
        isTitleFallback: Bool = false
    ) async -> CandidateCollection? {
        var grouped = Dictionary(
            grouping: results.filter {
                $0.collectionId != nil && $0.trackName != nil
            },
            by: { $0.collectionId! }
        )

        // Hydrate full album tracklists for multi-track albums & box sets when
        // iTunes Search returned only a partial subset of tracks from a collection.
        if tracks.count >= 4 {
            let topCollectionIDs = grouped
                .sorted { $0.value.count > $1.value.count }
                .prefix(3)
                .map(\.key)
            for cid in topCollectionIDs {
                if Task.isCancelled { return nil }
                if let existing = grouped[cid], existing.count < tracks.count {
                    if let fullTracks = try? await client.lookupCollectionTracks(
                        id: cid,
                        country: storefrontCountry,
                        lang: storefrontLang
                    ), fullTracks.count > existing.count {
                        grouped[cid] = fullTracks
                    }
                }
            }
        }

        let normSearchAlbum = normalized(album)
        let normSearchArtist = normalized(artist)

        let ranked = grouped.compactMap { id, items -> CandidateCollection? in
            guard let name = items.first?.collectionName else { return nil }
            let candidateArtist = items.first?.artistName ?? ""
            let mappedCandidateArtist = rules.artists[candidateArtist] ?? candidateArtist
            let normCandidateAlbum = normalized(name)
            let normCandidateArtist = normalized(mappedCandidateArtist)

            var score = 0.0
            let albumMatch = !normSearchAlbum.isEmpty && normCandidateAlbum == normSearchAlbum
            let artistMatch = !normSearchArtist.isEmpty && normCandidateArtist == normSearchArtist
            let albumContained = !albumMatch
                && normSearchAlbum.count >= 2
                && normCandidateAlbum.count >= 2
                && (normCandidateAlbum.contains(normSearchAlbum)
                    || normSearchAlbum.contains(normCandidateAlbum))
            let artistContained = !artistMatch
                && normSearchArtist.count >= 2
                && normCandidateArtist.count >= 2
                && (normCandidateArtist.contains(normSearchArtist)
                    || normSearchArtist.contains(normCandidateArtist))

            if albumMatch { score += 75 }
            if artistMatch { score += 45 }
            if albumContained { score += 30 }
            if artistContained { score += 18 }

            if (preferJapaneseTitles || storefrontCountry == "jp")
                && containsHiraganaOrHan(name) && !containsJapanese(album) {
                score += 12
            }

            let exactTitleMatches = tracks.filter { local in
                let normLocal = normalized(local.name)
                guard !normLocal.isEmpty else { return false }
                return items.contains { online in
                    normalized(online.trackName ?? "") == normLocal
                        && self.durationMatches(local, online)
                }
            }.count

            if isTitleFallback && exactTitleMatches > 0 {
                score += 35 + min(Double(exactTitleMatches) * 10.0, 35.0)
            }

            let positions = Set(items.map { "\($0.discNumber ?? 1)-\($0.trackNumber ?? 0)" })
            let localPositions = tracks.map { "\($0.discNumber)-\($0.trackNumber)" }
            let allPositionsPresent = tracks.allSatisfy { $0.trackNumber > 0 }
                && localPositions.allSatisfy { positions.contains($0) }
            if allPositionsPresent {
                score += 22
            }

            var tightMatches = 0
            var looseMatches = 0
            for track in tracks {
                guard let online = matchOnlineTrack(track, in: items),
                      let millis = online.trackTimeMillis else { continue }
                let difference = abs(Double(millis) / 1000.0 - track.duration)
                if difference <= 3 {
                    tightMatches += 1
                } else if difference <= 7 {
                    looseMatches += 1
                }
            }

            let totalDurationMatches = tightMatches + looseMatches
            guard totalDurationMatches > 0 else { return nil }
            if tracks.count >= 3 && Double(totalDurationMatches) / Double(tracks.count) < 0.5 {
                return nil
            }

            let weightedRatio = (Double(tightMatches) + Double(looseMatches) * 0.45)
                / Double(max(tracks.count, 1))
            score += weightedRatio * 24.0
            if totalDurationMatches == tracks.count {
                score += 8.0
            }

            let hasIdentitySignal = albumMatch
                || artistMatch
                || albumContained
                || artistContained
                || exactTitleMatches > 0
            let allTightPositionsMatch = tracks.count >= 4
                && allPositionsPresent
                && tightMatches == tracks.count

            return CandidateCollection(
                id: id,
                name: name,
                tracks: items,
                score: score,
                coverSimilarity: nil,
                storefrontCountry: storefrontCountry,
                hasIdentitySignal: hasIdentitySignal,
                allTightPositionsMatch: allTightPositionsMatch
            )
        }

        let localCoverHash = tracks.compactMap(\.artworkHash).first
        var rescored: [CandidateCollection] = []

        for (rankIndex, candidate) in ranked.sorted(by: { $0.score > $1.score }).prefix(6).enumerated() {
            if Task.isCancelled { return nil }
            var score = candidate.score
            var hasIdentity = candidate.hasIdentitySignal

            // Cross-script identity verification: when local tags are in Romaji/English
            // (e.g. "Yorushika - Creation - EP" or "Ghost In The Shell Superb Music") and
            // JP storefront returned Japanese script ("ヨルシカ - 創作 - EP" / "攻殻機動隊 superb music"),
            // verify against Apple's English collection header.
            if !hasIdentity && storefrontCountry == "jp" && rankIndex < 3
                && (!containsJapanese(artist) || !containsJapanese(album)) {
                if let enHeader = await client.lookupCollectionHeader(
                    id: candidate.id,
                    country: "us",
                    lang: "en_us"
                ) {
                    let normEnArtist = normalized(enHeader.artistName ?? "")
                    let normEnAlbum = normalized(enHeader.collectionName ?? "")
                    if !normSearchArtist.isEmpty && normEnArtist == normSearchArtist {
                        score += 45
                        hasIdentity = true
                    } else if normSearchArtist.count >= 2 && normEnArtist.count >= 2
                        && (normEnArtist.contains(normSearchArtist)
                            || normSearchArtist.contains(normEnArtist)) {
                        score += 18
                        hasIdentity = true
                    }
                    if !normSearchAlbum.isEmpty && normEnAlbum == normSearchAlbum {
                        score += 75
                        hasIdentity = true
                    } else if normSearchAlbum.count >= 2 && normEnAlbum.count >= 2
                        && (normEnAlbum.contains(normSearchAlbum)
                            || normSearchAlbum.contains(normEnAlbum)) {
                        score += 30
                        hasIdentity = true
                    }
                }
            }

            var coverSimilarity: Double?
            if let localCoverHash,
               let artworkURL = candidate.tracks.first?.artworkUrl100,
               let onlineCoverHash = await client.artworkHash(urlString: artworkURL) {
                let similarity = ArtworkHasher.similarity(
                    localCoverHash,
                    onlineCoverHash
                )
                coverSimilarity = similarity
                if similarity >= 0.72 {
                    score += 25
                } else if similarity >= 0.55 {
                    score += 10
                } else if similarity < 0.42 {
                    score -= 35
                }
            }

            let strongCoverAnchor = (coverSimilarity ?? 0) >= 0.72
            guard hasIdentity
                || strongCoverAnchor
                || candidate.allTightPositionsMatch else {
                continue
            }

            rescored.append(
                CandidateCollection(
                    id: candidate.id,
                    name: candidate.name,
                    tracks: candidate.tracks,
                    score: score,
                    coverSimilarity: coverSimilarity,
                    storefrontCountry: candidate.storefrontCountry,
                    hasIdentitySignal: hasIdentity,
                    allTightPositionsMatch: candidate.allTightPositionsMatch
                )
            )
        }

        guard let best = rescored.sorted(by: { $0.score > $1.score }).first else {
            return nil
        }
        if let similarity = best.coverSimilarity, similarity < 0.42 {
            return nil
        }
        return best.score >= 72 ? best : nil
    }

    func matchOnlineTrack(
        _ local: TrackSnapshot,
        in candidates: [OnlineTrack]
    ) -> OnlineTrack? {
        if local.trackNumber > 0 {
            let exactPosition = candidates.filter {
                ($0.discNumber ?? 1) == local.discNumber
                    && ($0.trackNumber ?? 0) == local.trackNumber
            }
            if !exactPosition.isEmpty {
                return exactPosition.first(where: {
                    durationMatches(local, $0)
                })
            }
        }

        let normLocal = normalized(local.name)
        guard !normLocal.isEmpty else { return nil }
        let titleMatches = candidates.filter {
            normalized($0.trackName ?? "") == normLocal
        }
        if let titleMatch = titleMatches.first(where: {
            durationMatches(local, $0)
        }) {
            return titleMatch
        }

        return nil
    }

    func durationMatches(_ local: TrackSnapshot, _ online: OnlineTrack) -> Bool {
        guard online.trackTimeMillis != nil else { return false }
        return durationDifference(local, online) <= 7
    }

    func durationDifference(_ local: TrackSnapshot, _ online: OnlineTrack) -> Double {
        guard let millis = online.trackTimeMillis else { return .infinity }
        return abs(Double(millis) / 1000.0 - local.duration)
    }

    func shouldUseOnlineText(
        current: String,
        candidate: String,
        hasCurated: Bool,
        storefrontCountry: String,
        isChineseTrack: Bool,
        isJapaneseCatalog: Bool
    ) -> Bool {
        guard current != candidate else { return false }
        if normalized(current) == normalized(candidate) { return false }
        if hasCurated { return false }

        // Never replace existing Japanese or Chinese titles with pure Latin/English.
        if containsJapanese(current) && !containsJapanese(candidate) {
            return false
        }

        // Neither has CJK: allow official English/international corrections.
        if !containsJapanese(current) && !containsJapanese(candidate) {
            return true
        }

        // Current is pure Latin, candidate has CJK:
        // Only apply CJK replacement if this is genuinely a Japanese or Chinese work
        // (prevents Western English tracks from turning into Katakana or Chinese).
        if !containsJapanese(current) && containsJapanese(candidate) {
            return isJapaneseCatalog || isChineseTrack
        }

        // Both current and candidate contain CJK (Kana and/or Han):
        if containsKana(candidate) && !containsKana(current) {
            return !isChineseTrack
        }
        if containsKana(current) && !containsKana(candidate) {
            return storefrontCountry == "jp"
        }
        if storefrontCountry == "jp" && !isChineseTrack {
            return true
        }
        if (storefrontCountry == "cn" || storefrontCountry == "hk") && isChineseTrack {
            return true
        }
        return false
    }
}
