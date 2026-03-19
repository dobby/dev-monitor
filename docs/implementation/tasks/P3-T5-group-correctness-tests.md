# P3.T5 Group Correctness Tests

Owner: Fixtures / QA
Status: NOT_STARTED
Depends on: P3.T1, P3.T2, P3.T3
Parallel with: P3.T4

## Objective

Lock grouping behavior down with regression tests before runtime heuristics make the system more complex.

## Scope

1. Snapshot-based tests using fixture launches
2. Browser-family and multi-process app coverage
3. Golden JSON for expected group membership

## Expected Outputs

1. Golden group-membership fixtures
2. Regression tests
3. Notes for any intentionally unresolved ambiguous cases

## Constraints

1. Test what the app promises, not private internal helper trivia.
2. Avoid brittle goldens that fail on harmless reordering.
3. Keep test cases representative of real workloads.

## Work Plan

1. Capture fixture snapshots for parent-tree and app-family views.
2. Generate expected membership goldens with stable ordering.
3. Add tests that compare actual membership and totals to the goldens.

## Validation Loop

1. Re-run the fixture matrix and confirm the goldens still reflect intended behavior.
2. Review failures for real regressions versus harmless representation changes.
3. If a case remains ambiguous, write it down instead of hiding it in fragile assertions.

## Artifact Requirement

The regression test pack and golden JSON files.

## Done When

1. Group structure is regression-testable.
2. App-family and parent-tree behavior can be refactored safely.
3. Ambiguous cases are documented.

## Handoff

Update `progress.txt` and attach failures or ambiguity notes to the phase checkpoint if needed.
