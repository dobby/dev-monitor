Phase 3 UI Verification

Date: 2026-03-19

Artifact
- `docs/implementation/artifacts/p3-phase3-mode-switch.png`

Validation summary
- Launched the AppKit shell in `Parent Tree` mode with `--initial-view-mode parent-tree`.
- Launched the AppKit shell in `Applications` mode with `--initial-view-mode applications` for a grouped-view spot check.
- Verified the sidebar enables `Flat`, `Parent Tree`, and `Applications`, with `Runtime Groups` still disabled.
- Verified hierarchical rows render through `NSOutlineView`, including disclosure triangles, inclusive CPU and memory totals, and selection-preserving refresh.
- Verified the inspector shows subtree/process aggregation for parent-tree selections: member count, inclusive totals, exclusive totals, representative root, and explanatory text.
- Verified the application-group inspector shows group membership counts, inclusive totals, exclusive root totals, representative root, and bundle-based explanation text.
- Verified the search field remains shared across modes and grouped rows retain their ancestor chain when filtered.

Capture command
```bash
/Users/eli/Library/Developer/Xcode/DerivedData/DevMonitor-gchchsqpfpdtwngqboucyvnibyof/Build/Products/Debug/MonitorApp.app/Contents/MacOS/MonitorApp \
  --export-ui-screenshot /Users/eli/projects/dev-monitor/docs/implementation/artifacts/p3-phase3-mode-switch.png \
  --initial-view-mode parent-tree
```
