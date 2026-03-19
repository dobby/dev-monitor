# P2.T2 Flat Process Table

Owner: AppKit UI
Status: NOT_STARTED
Depends on: P2.T1, P1.T6
Parallel with: P2.T3, P2.T4

## Objective

Deliver the first useful process list: dense, sortable, live-updating, and stable under refresh.

## Scope

Support these columns first:

1. Icon
2. Display name
3. PID
4. CPU
5. Footprint
6. Disk read
7. Disk write

## Expected Outputs

1. `NSTableView`-backed process list
2. Stable row identity
3. Row view models separate from snapshot models

## Constraints

1. Do not rebuild the whole table on every sample.
2. Keep scroll position and selection stable across refreshes.
3. Keep row identity based on stable process identity, not table position.

## Work Plan

1. Build row view models from immutable snapshots.
2. Render the first dense process table with the required columns.
3. Add diff-aware refresh behavior that updates without visible flicker.

## Validation Loop

1. Run the live sampler and watch the table through several refresh cycles.
2. Confirm rows do not reorder unexpectedly without a sort change.
3. Launch and kill test processes while keeping scroll position and selection stable.

## Artifact Requirement

A screenshot or UI test proving the live table updates without severe flicker.

## Done When

1. The flat table is usable with live data.
2. Refreshes do not constantly reset the table.
3. The row model boundary is ready for sorting, selection totals, and grouped modes.

## Handoff

Update `progress.txt`, then notify P2.T4, P2.T5, and P3.T4 owners.
