# P5.T4 Audit Log And Safeguards

Owner: Rules / Actions
Status: NOT_STARTED
Depends on: P5.T1, P5.T2
Parallel with: P5.T3, P5.T5

## Objective

Make every destructive or near-destructive action explainable after the fact and harder to misuse in the first place.

## Scope

Log:

1. Timestamp
2. Matched rule
3. Target identity
4. Action requested
5. Action result

Safeguards:

1. Cooldown
2. Foreground-app protection
3. Hidden-only option
4. Dry-run by default

## Expected Outputs

1. Audit-log storage and rendering model
2. Safeguard policy checks
3. Tests for cooldown and foreground protection

## Constraints

1. Every destructive action must leave a trail.
2. Safeguards must be enforced centrally, not by the UI only.
3. Keep the audit format easy to export later.

## Work Plan

1. Define the audit event model.
2. Add safeguard checks into the action and rule execution path.
3. Persist audit entries in a simple inspectable format.
4. Add tests for cooldown and protected-foreground cases.

## Validation Loop

1. Run safe fixture actions and confirm audit entries are complete.
2. Trigger a protected case and confirm the safeguard blocks it with a clear reason.
3. Review the audit output for clarity and completeness.

## Artifact Requirement

An audit-log sample plus tests for core safeguards.

## Done When

1. Every destructive action is explainable.
2. Safeguards are enforced centrally.
3. Audit data is ready for later export.

## Handoff

Update `progress.txt`, then notify P6.T4 owners.
