# P6.T3 Race, Churn, And Soak Hardening

Owner: Performance / Stability
Status: NOT_STARTED
Depends on: all earlier core phases
Parallel with: P6.T1, P6.T2, P6.T4

## Objective

Prove the monitor remains stable under ugly real-world churn rather than only under calm happy-path conditions.

## Scope

Stress these cases:

1. Rapid process spawn and exit
2. Browser helper churn
3. Fixture restart loops
4. Selection during refresh
5. Action during process exit

Add focused crash-repro coverage for:

1. Stale PID
2. Missing parent
3. Invalid icon source
4. Nil command line

## Expected Outputs

1. Soak test plan and results
2. Focused crash-repro tests
3. Self-memory-growth observation note

## Constraints

1. Fix crashes with targeted tests, not vague confidence.
2. Track the monitor’s own resource growth during soak runs.
3. Escalate structural blockers with an ADR or issue note.

## Work Plan

1. Script churn-heavy fixture scenarios.
2. Add crash-repro tests for the known race conditions.
3. Run extended soak sessions and collect notes on stability and monitor self-growth.
4. Fix the highest-value race and memory issues uncovered.

## Validation Loop

1. Run repeated churn sessions until failures stop reproducing.
2. Confirm each fixed race has a regression test.
3. Review the monitor’s own memory growth and cap obvious retention leaks.

## Artifact Requirement

A soak-test note and the crash-repro regression tests.

## Done When

1. The monitor remains stable under churn-heavy sessions.
2. Known race conditions have focused regression coverage.
3. Self-memory growth is understood and acceptable for the PoC.

## Handoff

Update `progress.txt`, then notify P6.T4 and P6.T5 owners.
