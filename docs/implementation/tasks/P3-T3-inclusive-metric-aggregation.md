# P3.T3 Inclusive Metric Aggregation

Owner: Planner / Integrator
Status: NOT_STARTED
Depends on: P3.T1 or P3.T2
Parallel with: P3.T4

## Objective

Define and implement the metric semantics for group rows so totals are trustworthy and consistent across views.

## Scope

1. Inclusive totals for groups
2. Optional exclusive root totals where useful
3. Double-count prevention

## Expected Outputs

1. Aggregation logic in `MonitorCore`
2. Tests for leaf, root, and grouped totals
3. Clear documented semantics for inclusive vs exclusive metrics

## Constraints

1. Group totals must equal the sum of unique member processes.
2. A process must not be counted twice because it appears in multiple presentation paths.
3. Nil metrics must be handled consistently.

## Work Plan

1. Define aggregation rules for parent-tree groups and app-family groups.
2. Implement inclusive totals using unique stable identities.
3. Add optional exclusive root totals for inspector use only.
4. Write regression tests for double-counting cases.

## Validation Loop

1. Compare group totals against manual sums from fixture snapshots.
2. Test mixed-availability metrics and exited-process edges.
3. Fail the task if any aggregation rule is ambiguous or inconsistent across group kinds.

## Artifact Requirement

Aggregation tests are the required artifact.

## Done When

1. Group totals are mathematically correct.
2. Inclusive and exclusive semantics are documented.
3. UI tasks can present totals without inventing their own math.

## Handoff

Update `progress.txt`, then notify P3.T5 and P2.T4 owners.
