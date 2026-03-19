# Phase 2 UI Prototype Note

Date: 2026-03-19

Artifacts
- `docs/implementation/artifacts/p2-phase2-shell.png`

Implemented
- Replaced the placeholder window with a three-pane AppKit shell: custom left sidebar, flat-process table in the center, and an inspector on the right.
- Added a controller-owned `SnapshotFeed` with a 1 second background sampling cadence, CPU delta calculation, workspace metadata reconciliation, and main-thread publish coalescing.
- Added stable-key row models, stable selection, lazy launch-context loading for command line and current working directory, plus copy actions in the inspector.
- Added search, sort, pause/resume refresh handling, and selection totals with `Partial` and `Unavailable` semantics.
- Added a debug-only `--export-ui-screenshot` launch path so the app can render a deterministic PNG artifact from inside AppKit when external screen capture is unavailable.

Verification
- `xcodebuild test -project DevMonitor.xcodeproj -scheme DevMonitor -destination 'platform=macOS'`
- Result: `15` tests executed, `0` failures.

Test Coverage Added
- CPU delta calculation for first-sample, stable-process, and new-process behavior.
- Launch-context caching by stable identity.
- Selection persistence across filtering and refresh.
- Totals semantics for complete, partial, and unavailable metrics.
- Paused refresh behavior that replays only the latest pending snapshot.

Notes
- The artifact PNG was exported via `MonitorApp --export-ui-screenshot ...` because external `screencapture` calls in this environment could not read this window.
- The screenshot shows the live shell, CPU column, sidebar modes, and inspector. Totals, pause, and filter semantics are covered by the added tests even when they are not simultaneously visible in the single screenshot.
