# P5.T2 Rule Engine Backend

Owner: Rules / Actions
Status: NOT_STARTED
Depends on: P4.T1, P5.T1
Parallel with: P5.T3, P5.T4

## Objective

Build a safe, explainable rule engine that can evaluate snapshots without mutating the system.

## Scope

Matchers:

1. Exact name
2. Regex name
3. Bundle ID
4. Executable path contains
5. Runtime kind
6. Minimum footprint
7. Parent or ancestor match

Actions:

1. Notify only
2. Quit
3. Force quit
4. Kill tree

## Expected Outputs

1. Rule model and persistence format
2. Pure evaluation engine
3. Match-explanation surface for dry-run UI and audit logging

## Constraints

1. Rules must evaluate against a snapshot without side effects.
2. The PoC storage format should stay simple, such as JSON or plist.
3. Every match must be explainable to a human.

## Work Plan

1. Define rule schema, matcher types, and action types.
2. Build a pure evaluation engine that returns matches plus reasons.
3. Add persistence and load/save behavior.
4. Add tests for exact, regex, and threshold-based matching.

## Validation Loop

1. Evaluate rules against fixture snapshots and confirm matches are correct.
2. Confirm dry-run evaluation makes no system changes.
3. Review edge cases such as missing metrics and ambiguous names.

## Artifact Requirement

Rule-evaluation tests and sample rule fixtures.

## Done When

1. Rules can be evaluated safely against snapshots.
2. Match reasons are available for the UI and audit log.
3. Persistence is simple and inspectable.

## Handoff

Update `progress.txt`, then notify P5.T3, P5.T4, and P5.T5 owners.
