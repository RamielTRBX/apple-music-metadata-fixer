ObjC.import("Foundation");

function readText(path) {
  return $.NSString
    .stringWithContentsOfFileEncodingError(path, $.NSUTF8StringEncoding, null)
    .js;
}

function writeText(path, text) {
  const value = $.NSString.stringWithString(text);
  if (
    !value.writeToFileAtomicallyEncodingError(
      path,
      true,
      $.NSUTF8StringEncoding,
      null
    )
  ) {
    throw new Error("Could not write " + path);
  }
}

function nfc(text) {
  return $.NSString.stringWithString(String(text || ""))
    .precomposedStringWithCanonicalMapping.js;
}

function run(argv) {
  const request = JSON.parse(readText(argv[0]));
  const outputPath = argv[1];
  const mode = String(request.mode || "incremental");
  const includeArtwork = request.includeArtwork !== false && mode !== "listCatalog";
  const music = Application("Music");

  let selectedIDs = null;
  if (mode === "selection") {
    selectedIDs = new Set();
    try {
      const selected = music.selection() || [];
      for (let i = 0; i < selected.length; i += 1) {
        try {
          selectedIDs.add(String(selected[i].persistentID()));
        } catch {}
      }
    } catch {}
    if (selectedIDs.size === 0) {
      writeText(outputPath, "[]");
      return "0";
    }
  } else if (mode === "persistentIDs") {
    selectedIDs = new Set(
      (request.targetPersistentIDs || []).map((value) => String(value))
    );
    if (selectedIDs.size === 0) {
      writeText(outputPath, "[]");
      return "0";
    }
  } else if (mode === "filePaths") {
    selectedIDs = new Set();
    const targetPaths = new Set(
      (request.targetFilePaths || []).map((value) => nfc(value))
    );
    if (targetPaths.size > 0) {
      try {
        const ftIDs = music.fileTracks.persistentID();
        const ftLocs = music.fileTracks.location();
        const ftCount = Math.min(ftIDs.length, ftLocs.length);
        for (let i = 0; i < ftCount; i += 1) {
          const loc = ftLocs[i];
          if (!loc) continue;
          const posix = nfc(loc.toString());
          if (targetPaths.has(posix)) {
            selectedIDs.add(String(ftIDs[i]));
          }
        }
      } catch {}
    }
    if (selectedIDs.size === 0) {
      writeText(outputPath, "[]");
      return "0";
    }
  }

  const tracks = includeArtwork ? music.tracks() : null;
  const persistentIDs = music.tracks.persistentID();
  const count = persistentIDs.length;

  if (count === 0) {
    writeText(outputPath, "[]");
    return "0";
  }

  const dates = music.tracks.dateAdded();
  const databaseIDs = music.tracks.databaseID();
  const names = music.tracks.name();
  const artists = music.tracks.artist();
  const albumArtists = music.tracks.albumArtist();
  const albums = music.tracks.album();
  const genres = music.tracks.genre();
  const discNumbers = music.tracks.discNumber();
  const discCounts = music.tracks.discCount();
  const trackNumbers = music.tracks.trackNumber();
  const trackCounts = music.tracks.trackCount();
  const durations = music.tracks.duration();

  const lengths = [
    dates.length,
    databaseIDs.length,
    names.length,
    artists.length,
    albumArtists.length,
    albums.length,
    genres.length,
    discNumbers.length,
    discCounts.length,
    trackNumbers.length,
    trackCounts.length,
    durations.length
  ];
  if (tracks && tracks.length !== count) {
    throw new Error("Apple Music changed while its metadata was being read.");
  }
  if (lengths.some((length) => length !== count)) {
    throw new Error("Apple Music changed while its metadata was being read.");
  }

  let sortNames = null;
  let sortAlbums = null;
  let sortArtists = null;
  let sortAlbumArtists = null;
  if (mode !== "listCatalog") {
    try {
      const sn = music.tracks.sortName();
      const sa = music.tracks.sortAlbum();
      const sar = music.tracks.sortArtist();
      const saa = music.tracks.sortAlbumArtist();
      if (
        sn.length === count &&
        sa.length === count &&
        sar.length === count &&
        saa.length === count
      ) {
        sortNames = sn;
        sortAlbums = sa;
        sortArtists = sar;
        sortAlbumArtists = saa;
      }
    } catch {}
  }

  const pending = new Set(
    (request.pendingPersistentIDs || []).map((value) => String(value))
  );
  const cutoff = Number(request.since || 0);
  const albumArtworkState = new Map();
  const rows = [];

  for (let index = 0; index < count; index += 1) {
    const persistentID = String(persistentIDs[index]);
    const added = new Date(dates[index]).getTime();

    if (selectedIDs !== null) {
      if (!selectedIDs.has(persistentID)) {
        continue;
      }
    } else if (mode === "incremental") {
      if (added < cutoff && !pending.has(persistentID)) {
        continue;
      }
    }

    const artist = String(artists[index] || "");
    const albumArtist = String(albumArtists[index] || "");
    const album = String(albums[index] || "");

    let artworkHexPath = null;
    if (includeArtwork && tracks) {
      const groupArtist = (albumArtist || artist).trim().toLowerCase();
      const groupAlbum = album.trim().toLowerCase();
      const albumKey = groupAlbum.length > 0 ? `${groupArtist}|${groupAlbum}` : "";

      if (albumKey.length > 0 && albumArtworkState.has(albumKey)) {
        const entry = albumArtworkState.get(albumKey);
        if (entry.path) {
          artworkHexPath = entry.path;
        } else if (entry.attempts < 2) {
          entry.attempts += 1;
          try {
            const artworks = tracks[index].artworks();
            if (artworks.length > 0) {
              const raw = ObjC.unwrap(artworks[0].rawData());
              const target = `${request.artworkDirectory}/${persistentID}.hex`;
              writeText(target, String(raw));
              entry.path = target;
              artworkHexPath = target;
            }
          } catch {}
        }
      } else {
        let extractedPath = null;
        try {
          const artworks = tracks[index].artworks();
          if (artworks.length > 0) {
            const raw = ObjC.unwrap(artworks[0].rawData());
            const target = `${request.artworkDirectory}/${persistentID}.hex`;
            writeText(target, String(raw));
            extractedPath = target;
            artworkHexPath = target;
          }
        } catch {}
        if (albumKey.length > 0) {
          albumArtworkState.set(albumKey, {
            path: extractedPath,
            attempts: 1
          });
        }
      }
    }

    let sortName = "";
    let sortAlbum = "";
    let sortArtist = "";
    let sortAlbumArtist = "";
    if (mode !== "listCatalog") {
      if (sortNames) {
        sortName = String(sortNames[index] || "");
        sortAlbum = String(sortAlbums[index] || "");
        sortArtist = String(sortArtists[index] || "");
        sortAlbumArtist = String(sortAlbumArtists[index] || "");
      } else if (tracks) {
        try {
          sortName = String(tracks[index].sortName() || "");
          sortAlbum = String(tracks[index].sortAlbum() || "");
          sortArtist = String(tracks[index].sortArtist() || "");
          sortAlbumArtist = String(tracks[index].sortAlbumArtist() || "");
        } catch {}
      }
    }

    rows.push({
      persistentID,
      databaseID: Number(databaseIDs[index]),
      name: String(names[index] || ""),
      artist,
      albumArtist,
      album,
      sortName,
      sortAlbum,
      sortArtist,
      sortAlbumArtist,
      genre: String(genres[index] || ""),
      discNumber: Number(discNumbers[index] || 1),
      discCount: Number(discCounts[index] || 1),
      trackNumber: Number(trackNumbers[index] || 0),
      trackCount: Number(trackCounts[index] || 0),
      duration: Number(durations[index] || 0),
      dateAdded: added,
      artworkHexPath
    });
  }

  writeText(outputPath, JSON.stringify(rows));
  return String(rows.length);
}
