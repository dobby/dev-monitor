# P1.T6 Snapshot Builder And Export

Owner: Planner / Integrator
Status: NOT_STARTED
Depends on: P1.T1, P1.T2, P1.T3
Parallel with: P1.T4, P1.T5

## Objective

Turn raw process facts and metrics into immutable snapshots that other modules can consume without sharing mutable state.

## Scope

1. Build `ProcessSnapshot` and `AppSnapshot`.
2. Add helpers for added processes, removed processes, and changed metrics.
3. Add JSON export for debugging and golden-test capture.

## Expected Outputs

1. Snapshot models in `MonitorCore`
2. Snapshot builder implementation
3. JSON export command or debug hook

## Constraints

1. Snapshots must be immutable once published.
2. Stable identity must be the primary key.
3. The export format should be easy to diff in tests and bug reports.

## Work Plan

1. Define the snapshot model types and diff surfaces.
2. Build the assembler that consumes bridge output plus metadata enrichments.
3. Add timestamped JSON export with deterministic field ordering where practical.
4. Create one golden snapshot from live or fixture data.

## Validation Loop

1. Generate snapshots across several consecutive samples and diff them.
2. Confirm additions, removals, and metric changes are represented correctly.
3. Confirm export output can be used by tests and diagnostics without manual cleanup.

## Artifact Requirement

A snapshot JSON export and at least one golden snapshot fixture.

## Done When

1. A single command or debug path can emit a snapshot JSON file.
2. Snapshot diffs are available to later features.
3. UI and grouping tasks can consume snapshots without touching low-level bridge details.

## Handoff

Update `progress.txt`, then notify P2.T1, P2.T2, P3.T1, P3.T2, P4.T1, and P6.T2 owners.
