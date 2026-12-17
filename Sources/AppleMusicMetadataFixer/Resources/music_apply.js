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

function run(argv) {
  const request = JSON.parse(readText(argv[0]));
  const outputPath = argv[1];
  const music = Application("Music");
  const primaryFields = ["name", "album", "artist", "albumArtist"];
  const sortFields = ["sortName", "sortAlbum", "sortArtist", "sortAlbumArtist"];

  let updated = 0;
  const missing = [];
  const failed = [];

  for (const update of request.updates || []) {
    const persistentID = String(update.persistentID || "");
    if (!persistentID) continue;

    let matches = [];
    try {
      matches = music.tracks.whose({ persistentID })();
    } catch {}
    if (!matches.length) {
      missing.push(persistentID);
      continue;
    }

    const track = matches[0];
    let trackFailed = false;

    for (const field of primaryFields) {
      if (!Object.prototype.hasOwnProperty.call(update, field)) continue;
      const value = update[field];
      if (typeof value !== "string") continue;
      try {
        track[field] = value;
      } catch (err) {
        trackFailed = true;
      }
    }

    // Sort fields are best-effort: some Apple Music cloud/subscription tracks
    // reject sort* writes with -50 (paramErr) even when primary tags succeed.
    for (const field of sortFields) {
      if (!Object.prototype.hasOwnProperty.call(update, field)) continue;
      const value = update[field];
      if (typeof value !== "string") continue;
      try {
        track[field] = value;
      } catch {}
    }

    if (trackFailed) {
      failed.push(persistentID);
    } else {
      updated += 1;
    }
  }

  writeText(outputPath, JSON.stringify({ updated, missing, failed }));
  return String(updated);
}
