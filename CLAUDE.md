# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## Commands

```bash
swift build                    # debug build
swift build -c release         # release build
swift test                     # run package tests
swift run MacCacheCleaner      # run app
./build_dmg.sh [version]       # package into .dmg; version is sourced from AppMetadata by default
```

`swift test` is supported again. The current test target uses `swift-testing` and explicit Command Line Tools framework/plugin search paths because this environment is running under `xcode-select` → `CommandLineTools`, not a full Xcode app bundle.

Full Disk Access may be required at runtime: `System Settings → Privacy & Security → Full Disk Access`.

## Architecture

Data flow: `MacCacheCleanerApp` → `ContentView` (owns `@StateObject CleanerViewModel`) → `CleanupEngine` (actor).

Layer responsibilities:
- **`Models.swift`** — domain types (`CleanupCategory`, `CleanupTarget`, `CategoryReport`, `CleanupIssue`) and all category metadata (title, icon, subtitle). The canonical list of what categories exist.
- **`CleanupEngine.swift`** — the safety boundary. Owns `resolveTargets(for:)`, `isSafePath(_:)`, size calculation, actual deletion, and structured filesystem diagnostics for `missing` / `inaccessible` / `unsafe` / `cleanupFailed`. All changes to which paths are cleaned must go through here.
- **`CleanerViewModel.swift`** — `@MainActor` orchestrator: runs scan/clean lifecycle, aggregates `CleanupIssue` values into user-facing warnings, holds scan progress and status text, writes pre-clean JSON operation reports to `~/Documents/MacCacheCleaner/`.
- **`ContentView.swift`** — UI only; sidebar, overview dashboard, cleanup table, confirmation modal, loading/empty/error states. Very large; extract subviews when making significant UI changes.
- **`AppTheme.swift`** — single source of truth for design tokens (colors, gradients, button styles, card modifiers). Change tokens here, not inline across ContentView.
- **`AppMetadata.swift`** — single source of truth for the marketing version and shared app-level metadata used by both Swift code and packaging scripts.
- **`Tests/MacCacheCleanerTests`** — smoke tests for warning formatting and related safety-adjacent behavior. If test infrastructure changes, preserve compatibility with the current CLT-based environment or document the new requirement explicitly.

## Safety Invariants (Non-negotiable)

1. Cleanup only inside whitelist paths — enforced by `CleanupEngine.isSafePath(_:)`.
2. Adding a new cleanup target requires a simultaneous update to `isSafePath(_:)`.
3. For root category directories, clear *contents*, never delete the root itself.
4. No `sudo`, no `log erase --all`, no `/var/...`, no root-only operations.
5. No expanding cleanup to all of `$HOME` by wildcard without a full safety audit.
6. External volumes only via `/.Trashes/<uid>` (user trash only).
7. Inaccessible paths → skip with warning, never silently count as success.
8. `missing` paths are normal and should not be surfaced as user-facing warnings by default.

## Adding a New Cleanup Category

Requires synchronized changes across:
1. `Models.swift` — add to `CleanupCategory`, add `title`/`subtitle`/`symbolName`/`recommendationTitle`
2. `CleanupEngine.swift` — add to `resolveTargets(for:)`, update `isSafePath(_:)` if new paths introduced
3. `CleanerViewModel.swift` — verify status texts and recommendations are still coherent
4. `ContentView.swift` — overview cards may need grouping/UX review

## UI Conventions

- Visual style derives from Stitch design export. Before large UI changes, consult `STITCH_ANALYSIS.md` and `stitch_import/stitch/*/screen.png`.
- All user-facing strings are in Russian; keep new UI text in the same locale and tone.
- Design tokens (primary blue `#137fec`, border radii, shadows, destructive gradient) live in `AppTheme.swift`.
- Minimum window size must be preserved for the desktop two-panel layout.

## Known Issues / Context

- `ContentView.swift` is intentionally large; the Settings screen is a stub; the States section is partly demonstrational.
- `CleanupRunResult.operationReportPath` is always `nil` from the engine — report file creation still happens in `CleanerViewModel`, not in `CleanupEngine`.
- Marketing version is now centralized in `AppMetadata.marketingVersion`, and `build_dmg.sh` validates its input against that source of truth.
- Warnings are now generated from structured `CleanupIssue` values. `missing` issues are intentionally hidden from the UI; `inaccessible`, `unsafe`, and `cleanupFailed` are surfaced.
- `isSafePath(_:)` is now intentionally narrower: it matches concrete cleanup roots, dynamic container cache/log paths, top-level `~/Library/Caches` entries owned by `userCaches`, and per-user external trash only. Do not reintroduce broad prefixes like all of `~/Library/Application Support` or all of `~/Library/Containers`.
- Remaining follow-up work after the first safety iterations: deeper test coverage for `CleanupEngine.isSafePath(_:)`, `resolveTargets(for:)`, and safety-policy regressions.

## Sources of Truth

| What | Where |
|------|-------|
| Cleanup paths & safety rules | `CleanupEngine.swift` |
| Category definitions | `Models.swift` |
| Visual tokens | `AppTheme.swift` |
| DMG packaging | `build_dmg.sh` |
| UX reference | `STITCH_ANALYSIS.md` + `stitch_import/` |

`dist/`, `.build/`, and `mac_cleanup.sh` are **not** sources of truth for product logic.
