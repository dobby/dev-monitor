# P6.T2 Watch List And Snapshot Diff

Owner: Planner / Integrator or AppKit UI
Status: NOT_STARTED
Depends on: P1.T6, P2.T4
Parallel with: P6.T1, P6.T3

## Objective

Add the diagnostic views that make the monitor useful for spotting growth and churn instead of only showing the current moment.

## Scope

1. Watch list for selected processes or groups
2. Bounded snapshot history
3. Diff view showing:
   - New processes
   - Exited processes
   - Biggest footprint growth
   - Biggest CPU growth

## Expected Outputs

1. Watch-list model
2. Snapshot-history retention logic
3. Diagnostic diff UI or export surface

## Constraints

1. Keep history bounded.
2. Make the diff view diagnostic, not decorative.
3. Use stable identity when comparing snapshots.

## Work Plan

1. Add watch-list state keyed by stable identities or group IDs.
2. Retain a bounded snapshot history in core.
3. Compute diffs between successive or chosen snapshots.
4. Render the diff view and watch-list surfaces in the UI.

## Validation Loop

1. Watch a set of fixture processes through restart and churn.
2. Confirm growth deltas and exits are surfaced accurately.
3. Verify history retention does not grow unbounded.

## Artifact Requirement

A screenshot or test showing watch-list and diff output.

## Done When

1. A human can catch runaway growth quickly.
2. Snapshot diffing is identity-aware and stable.
3. History remains bounded.

## Handoff

Update `progress.txt`, then notify P6.T4 and P6.T5 owners.
