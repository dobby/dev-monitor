# P5.T1 Safe Action Backend

Owner: Rules / Actions
Status: NOT_STARTED
Depends on: P2.T3, P3.T1
Parallel with: P5.T2, P5.T4

## Objective

Implement a single action layer that can safely quit or terminate targets without letting UI code signal processes directly.

## Scope

Support:

1. Quit app
2. Force quit app
3. Terminate process
4. Kill process tree

## Expected Outputs

1. Central action service in `MonitorCore`
2. Bridge or platform adapters for app quit and signal delivery
3. Action-planning tests and fixture-backed manual action checks

## Constraints

1. Prefer app-level quit APIs for app-backed targets.
2. For trees, collect descendants first and kill leaves before roots.
3. Add an internal denylist for obviously unsafe targets.
4. UI code must call the action layer, not low-level APIs directly.

## Work Plan

1. Define action request and action plan models.
2. Implement app-backed and process-backed strategies separately.
3. Add tree planning logic and denylist checks.
4. Verify the flow against safe fixtures first.

## Validation Loop

1. Dry-run action planning on fixtures and system apps.
2. Execute safe manual actions on fixtures only and confirm expected outcomes.
3. Confirm UI code paths cannot bypass the central action layer.

## Artifact Requirement

Action-planning tests and a markdown or demo note proving fixture actions worked.

## Done When

1. Manual actions work on fixtures.
2. The action layer owns policy and execution.
3. Direct UI-to-signal coupling is eliminated.

## Handoff

Update `progress.txt`, then notify P5.T2, P5.T4, and P5.T3 owners.
