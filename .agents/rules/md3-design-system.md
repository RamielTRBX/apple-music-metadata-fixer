---
trigger: always_on
---

# Material Design 3 (M3 / M3 Expressive) UI Guidelines

All UI work in this project MUST strictly follow official Google Material Design 3 (`https://m3.material.io/components`) with restrained macOS Gaussian blur depth:

1. **Tonal Surface Hierarchy + Gaussian Blur**: Use `MD3ColorScheme` roles (`surface`, `surfaceContainerLowest` through `surfaceContainerHighest`, `primary`, `primaryContainer`, `secondaryContainer`, `tertiaryContainer`, `errorContainer`, `outline`, `outlineVariant`, `inverseSurface`). Apply native `MD3VisualEffectBlur` / `MD3FrostedSurface` on layered surfaces (Navigation Rail backdrop, main content pane glass, Floating Toolbar, Snackbar, Drop Scrim, Dialog footers) tinted with M3 tonal surface tokens. Never hardcode ad-hoc hex colors in views.
2. **Official M3 Components**: Compose interfaces strictly from `MD3DesignSystem.swift` primitives — Expandable Navigation Rail (`primaryContainer` active pill starting from Overview), Top Search Bar (`MD3SearchBar`), Expressive Split Button (`MD3SplitButton` with native `NSMenu` dropdown), Cards (`.md3Card`), Expressive Segmented Rows (`MD3SegmentedRow`), Floating Toolbar (`MD3FloatingToolbar`), Filter Chips (`MD3FilterChip`), Segmented Buttons (`MD3SegmentedButtons`), Outlined Text Fields (`MD3OutlinedTextField`), Checkbox (`MD3Checkbox`), Wavy Linear Progress (`MD3LinearProgressIndicator`), Shape-Morphing Loading Indicator (`MD3LoadingIndicator`), and Snackbar (`MD3Snackbar`).
3. **Physics-Based Motion**: Use `MD3Motion` springs exclusively — Spatial springs for bounds, position, and corner-radius morphing; critically damped Effects springs for color, opacity, and state layers.
4. **Zero Redundancy**: Keep every action single-sourced (scan scopes & confirmation mode live in `MD3SplitButton`, Undo in Top App Bar, Theme switcher in Rail footer), keep labels and empty states crisp without verbose explanatory prose, and avoid dead tokens or boilerplate list-row wrappers.
5. **Data Safety**: Never run automated writes against the user's real Apple Music library during testing (use `--dry-run` or read-only fixtures), and never wipe `~/Library/Application Support/AppleMusicMetadataFixer/`.
