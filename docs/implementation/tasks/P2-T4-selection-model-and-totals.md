# P2.T4 Selection Model And Totals

Owner: Planner / Integrator or AppKit UI
Status: NOT_STARTED
Depends on: P2.T2
Parallel with: P2.T3, P2.T5

## Objective

Provide trustworthy totals for multi-selection so the app can answer "how much is this set using?" without manual arithmetic.

## Scope

Support:

1. Multi-selection
2. Total footprint
3. Total resident memory
4. Total CPU

## Expected Outputs

1. Selection model decoupled from visible row state
2. Totals footer or equivalent summary surface
3. Tests that guard totals behavior

## Constraints

1. Totals must come from snapshot identities, not the visible filtered rows only.
2. Keep selection stable across refresh where identities persist.
3. Make nil metric semantics explicit.

## Work Plan

1. Introduce a selection model keyed by stable identity.
2. Aggregate totals from the current snapshot for the selected identities.
3. Render totals in the UI and add tests for basic aggregation cases.

## Validation Loop

1. Select multiple rows under live updates and confirm the set persists.
2. Cross-check the totals against manual arithmetic from the current sample.
3. Verify behavior when one selected process exits between samples.

## Artifact Requirement

A totals test and a screenshot of the multi-selection summary.

## Done When

1. A human can select several rows and trust the totals.
2. Totals survive refresh correctly.
3. Exited rows do not corrupt the selection state.

## Handoff

Update `progress.txt`, then notify P6.T2 owners.
