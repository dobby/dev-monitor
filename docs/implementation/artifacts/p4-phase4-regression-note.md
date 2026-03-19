Phase 4 Regression Pack

Date: 2026-03-19

Coverage
- Runtime classifier, Java naming, Node naming, and project-root inference: `Tests/MonitorTests/MonitorSnapshotBuilderTests.swift`
- Runtime-group selection persistence and totals deduplication in the UI state model: `Tests/MonitorTests/WorkspaceAppMetadataCacheTests.swift`
- Golden exports:
  - `docs/implementation/artifacts/p4-naming-corpus.json`
  - `docs/implementation/artifacts/p4-runtime-groups-golden.json`

Intentional conservative cases
- Project-root inference now ranks all candidate paths before choosing a winner, so an unrelated toolchain `.git` root does not override a nearer package or working-directory signal.
- Ambiguous Java and Node launches without a trustworthy artifact, wrapper script, or project root stay low-confidence and keep singleton grouping.
- Runtime grouping prefers project-root anchors, then launched artifacts or wrapper facts, and leaves anything uncertain split rather than overmerging.

Verification
- `xcodebuild test -project /Users/eli/projects/dev-monitor/DevMonitor.xcodeproj -scheme DevMonitor -destination 'platform=macOS'`
- Result: `27` tests executed, `0` failures.
