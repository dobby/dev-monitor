# P3.T1 Parent Tree Builder

Owner: Grouping / Heuristics
Status: NOT_STARTED
Depends on: P1.T1, P1.T6
Parallel with: P3.T2, P3.T3

## Objective

Build the first hierarchy view from objective process ancestry alone.

## Scope

1. Construct a tree from parent-child edges.
2. Handle missing parents and reparenting.
3. Mark orphan roots explicitly.

## Expected Outputs

1. Parent-tree builder in `MonitorCore`
2. Stable tree model keyed by process identity
3. Golden JSON or tests for tree structure

## Constraints

1. Keep this strategy deterministic and simple.
2. Do not mix runtime naming heuristics into the parent tree.
3. Make orphan and missing-parent behavior explicit.

## Work Plan

1. Build a tree assembler from the snapshot’s parent relationships.
2. Handle parents that are absent, exited, or unsampled.
3. Surface orphan roots as a first-class bucket or node kind.
4. Add tests for normal trees, missing parents, and parent death.

## Validation Loop

1. Run the builder against live data and fixture snapshots.
2. Confirm every process lands in exactly one tree path or orphan bucket.
3. Restart fixtures and confirm the tree recovers cleanly across churn.

## Artifact Requirement

A parent-tree golden JSON fixture or equivalent tests.

## Done When

1. Every process can be placed in a tree or orphan bucket.
2. Reparenting and missing-parent cases are handled without crashes.
3. Later UI work can render the tree without custom repair logic.

## Handoff

Update `progress.txt`, then notify P3.T3, P3.T4, and P5.T1 owners.
