# P2.T5 Search, Sort, And Refresh Discipline

Owner: AppKit UI
Status: NOT_STARTED
Depends on: P2.T2
Parallel with: P2.T3, P2.T4

## Objective

Make the flat table practical under live sampling by adding the control surfaces users expect and the refresh behavior they need.

## Scope

1. Free-text search
2. Sort descriptors for CPU, footprint, name, and PID
3. Throttled UI refresh
4. Paused refresh mode

## Expected Outputs

1. Search field wired to the row presentation layer
2. Sort state model
3. Refresh scheduler or throttling policy
4. Pause/resume control

## Constraints

1. Refresh throttling must preserve readability without hiding important changes.
2. Sorting must remain stable across new samples.
3. Search must not mutate the underlying snapshot model.

## Work Plan

1. Add search filtering over row view models.
2. Add stable sort descriptors and default ordering.
3. Introduce refresh throttling and a paused inspection mode.
4. Verify that search, sort, and refresh logic compose cleanly.

## Validation Loop

1. Search while the sampler is active and confirm results remain coherent.
2. Sort by CPU and footprint and confirm the table remains readable under churn.
3. Pause refresh, inspect a row, then resume and confirm state recovery is sane.

## Artifact Requirement

A screenshot, short demo note, or UI test covering search and paused refresh behavior.

## Done When

1. The table is searchable and sortable.
2. The UI stays responsive during live updates.
3. Pause mode enables inspection without fighting the sampler.

## Handoff

Update `progress.txt`, then notify P6.T1 owners.
