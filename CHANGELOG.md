# Changelog

## 1.5.0 — 2026-12-10

- Added **"先核对再修改" (Review Before Apply)** mode (enabled by default, switchable anytime to automatic apply): preview proposed changes, toggle checkboxes per song, tweak candidates or fields individually, ignore false matches, and confirm-write only selected tracks.
- Added **5 flexible scan scopes** so tracks added before installing the app can be fixed easily:
  - **检查新增** (incremental scan since last checkpoint)
  - **选择专辑…** (instant searchable in-app multi-album picker across the entire library)
  - **检查“音乐”当前选中项** (directly checks songs or albums highlighted in Apple Music, supporting both streaming and local tracks)
  - **拖放文件／文件夹核对** (drag audio files or album folders straight onto the window)
  - **全库扫描 / 全库深度扫描** (cancellable at any time while keeping already-discovered matches)
- Added **single-track rollback (`还原此曲` / `还原原信息`)** on applied changes and history entries without undoing an entire batch.
- Optimized JXA reading & perceptual hashing by deduplicating artwork extraction once per album group and bulk-reading sort fields (~10× faster on multi-album and full-library scans).
- Improved matching precision: capped per-track duration score to require an artist/album/cover/full-album identity anchor, prevented Western English releases from matching Japanese Katakana titles, fixed pure-Han CJK cleaning rules, and fixed Chinese/Japanese classification for Latin-named Japanese artists with Chinese-translated track titles.

## 1.4.0 — 2026-12-01

- Redesigned UI following macOS Human Interface Guidelines with native segmented tabs, real app icon, and metric summary cards.
- Added interactive track resolution sheet: click any unresolved track to pick from multi-storefront online candidates, manually edit metadata, or keep as-is and ignore.
- Added batch "keep as-is and ignore" selection and persistent manual resolution history with one-click re-edit or restore to scan.
- Added multi-storefront iTunes lookup (`jp`/`cn`/`hk`/`us`) with exponential backoff retry on HTTP 429/transient errors.
- Fixed secondary title-search scoring, `albumArtist` grouping/preservation, CJK title correction rules, and sort-field preservation in backups.

## 1.3.0 — 2026-11-13

- Added perceptual album-artwork comparison as an additional matching signal.
- Reject candidates whose artwork clearly belongs to another album.
- Cache downloaded artwork during a scan.
- Preserved all existing language and position checks.

## 1.2.1 — 2026-11-13

- Fixed a cross-album false positive that could match `Shandy Gaff` to `Aoi`.
- Required matching track positions to agree on duration before accepting a result.
- Added explicit mappings for `Adapt` / `アダプト(ADAPT)` and
  `Shandy Gaff` / `シャンディガフ`.

## 1.2.0 — 2026-11-13

- Added a precision macOS-style icon featuring a bass clef and correction gear.
- Added second-pass matching by song title when album matching fails.
- Added Simplified/Traditional Chinese comparison.
- Added multilingual title preservation rules.
- Split unmatched songs into actionable and likely-correct categories.
- Renamed the app and installer to `Apple Music 音乐信息订正`.
- Added one-click rollback for each metadata change.

## 1.0.0

- Initial macOS application.
