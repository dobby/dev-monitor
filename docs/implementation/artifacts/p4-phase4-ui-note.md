Phase 4 UI Verification

Date: 2026-03-19

Artifacts
- `docs/implementation/artifacts/p4-phase4-runtime-groups.png`
- `docs/implementation/artifacts/p4-runtime-groups-golden.json`

Validation summary
- Launched the AppKit shell in `Runtime Groups` mode with `--initial-view-mode runtime-groups`.
- Verified the sidebar now enables `Flat`, `Parent Tree`, `Applications`, and `Runtime Groups`.
- Verified runtime groups render through the shared outline path with inclusive CPU and memory totals, stable group ids, and representative-root inspector data.
- Verified the inspector shows runtime-group explanation text, member counts, inclusive and exclusive totals, representative root, and root-process launch facts.
- Verified Node and Java workloads are grouped by inferred project root or launched artifact instead of raw parent ancestry where reliable.

Capture command
```bash
/Users/eli/Library/Developer/Xcode/DerivedData/DevMonitor-gchchsqpfpdtwngqboucyvnibyof/Build/Products/Debug/MonitorApp.app/Contents/MacOS/MonitorApp \
  --export-ui-screenshot /Users/eli/projects/dev-monitor/docs/implementation/artifacts/p4-phase4-runtime-groups.png \
  --initial-view-mode runtime-groups
```

Notes
- The screenshot was exported from inside AppKit through the existing `--export-ui-screenshot` debug path.
- The single capture shows live desktop data, so some runtime-group names are real local workloads rather than fixture-only names.
