Phase 3 Regression Pack

Date: 2026-03-19

Coverage
- Parent-tree structure and export determinism: `Tests/MonitorTests/MonitorSnapshotBuilderTests.swift`
- Conservative application grouping and helper inheritance: `Tests/MonitorTests/MonitorSnapshotBuilderTests.swift`
- Group/member overlap deduplication, hidden-selection persistence, and hierarchical search retention: `Tests/MonitorTests/WorkspaceAppMetadataCacheTests.swift`
- Golden exports:
  - `docs/implementation/artifacts/p3-parent-tree-golden.json`
  - `docs/implementation/artifacts/p3-app-groups-golden.json`

Intentional conservative cases
- Helper processes inside an anchored app family inherit the nearest anchored ancestor so renderer-style children do not split away from the app root.
- Processes that only share a basename, such as unrelated `node` CLIs, remain separate singleton application groups.
- Parent-tree orphan roots are explicit and derived from missing or unsampled parents; the UI does not repair ancestry on its own.
