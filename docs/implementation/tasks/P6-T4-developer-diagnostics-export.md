# P6.T4 Developer Diagnostics Export

Owner: Planner / Integrator
Status: NOT_STARTED
Depends on: P6.T2, P6.T3
Parallel with: P6.T1

## Objective

Make bug reports reproducible by exporting enough monitor state to explain what the app saw and what it did.

## Scope

Export:

1. Current snapshot JSON
2. Current rules
3. Recent audit log
4. Environment summary

## Expected Outputs

1. Export command or UI flow
2. Structured export bundle
3. Sample exported bundle checked into diagnostics notes or fixtures

## Constraints

1. Keep the export format inspectable.
2. Include enough context to debug the monitor itself, not just the target system.
3. Avoid sensitive overcollection beyond what is needed for debugging.

## Work Plan

1. Define the export bundle format.
2. Gather snapshot, rules, audit, and environment summaries into one export action.
3. Add a sample export and a short note on how to use it for bug reproduction.

## Validation Loop

1. Create an export from a live session.
2. Confirm the bundle contains enough context to explain the current UI state and recent actions.
3. Review the bundle for clarity, completeness, and reasonable size.

## Artifact Requirement

One sample diagnostics export bundle and a usage note.

## Done When

1. Bug reports can attach a structured monitor-state bundle.
2. The export is easy to inspect and diff.
3. The feature is ready for PoC review and demos.

## Handoff

Update `progress.txt`, then notify P6.T5 owners.
