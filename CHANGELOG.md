# Changelog

## 2.0.0 — 2026-12-25

- **Material Design 3 (M3 Expressive) & Frosted Glass UI Redesign**:
  - Rebuilt the entire desktop UI around official Google Material Design 3 tokens (`MD3ColorScheme`, 5-tier Tonal Surface hierarchy, physics-based Spatial/Effects springs) combined with native macOS `NSVisualEffectView` Gaussian blur depth.
  - Added expandable **Navigation Rail** with sliding `primaryContainer` active pill, numeric badges, and System / Light / Dark appearance cycling.
  - Added **Expressive Split Button** (`检查新增 | ▾`) backed by native AppKit `NSMenu`, consolidating all 5 scan scopes and the `先核对再修改` write-mode toggle in one place.
  - Upgraded all review, track, history, album picker, and candidate views to **M3 Expressive Segmented Lists** with dynamic corner-radius selection morphing, frosted **Floating Toolbar**, **Wavy Linear Progress Indicator**, **Shape-Morphing Loading Indicator**, and **Snackbar** feedback.
  - Added full desktop keyboard shortcuts (`⌘K`, `⌘R`, `⇧⌘Z`, `⌘1`–`⌘5`, `Esc`) and removed redundant controls and verbose UI copy.
- **One-Click Whole-Album Apply (`套用整专`)**:
  - In the candidate resolution sheet, any matched album candidate can now fetch the complete official tracklist and match all tracks in the same local album at once by disc number, track number, and duration.
- **Compilation & Multi-Disc Boxset Auto-Matching**:
  - Automatically detects multi-artist compilations (≥3 artists or `Various Artists / 群星`) and multi-disc boxsets, querying by album title and expanding up to 200 official tracks via `lookupCollectionTracks`.
- **Resilient JXA Write Guard (`-50` Protection)**:
  - Separated primary metadata writes from `sort*` field updates and added per-track read-only error isolation so restricted cloud or read-only tracks never abort a batch write.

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
