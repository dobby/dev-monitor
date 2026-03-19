# Architecture Decision Records

This directory holds the Phase 0 architecture decisions that other tasks must treat as binding unless a later ADR supersedes them.

## Status Labels

- `Accepted`: Active decision for the current PoC.
- `Deferred`: Explicitly postponed for a later phase or post-PoC work.
- `Superseded`: Replaced by a newer ADR. Keep for history.

## ADR Index

1. [`ADR-0001`](./ADR-0001-appkit-first-main-ui.md) AppKit-first main UI
2. [`ADR-0002`](./ADR-0002-unsandboxed-poc.md) Unsandboxed PoC distribution
3. [`ADR-0003`](./ADR-0003-public-apis-only.md) Public APIs only
4. [`ADR-0004`](./ADR-0004-no-helper-in-poc.md) No helper in the first PoC
5. [`ADR-0005`](./ADR-0005-snapshot-first-architecture.md) Snapshot-first architecture
6. [`ADR-0006`](./ADR-0006-footprint-primary-memory-metric.md) Footprint as the primary memory metric
7. [`ADR-0007`](./ADR-0007-cpu-sampling-path.md) CPU sampling path

## Usage

Future task notes should reference the relevant ADR instead of reopening the same architecture decision. If implementation pressure reveals a real conflict, add a new ADR or issue note rather than silently drifting.
