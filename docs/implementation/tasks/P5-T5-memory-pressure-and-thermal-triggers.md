# P5.T5 Memory-Pressure And Thermal Triggers

Owner: Performance / Stability
Status: NOT_STARTED
Depends on: P5.T2
Parallel with: P5.T4

## Objective

Add conservative system-state triggers that reinforce the app’s "developer power tool" identity without creating surprising automation.

## Scope

Support optional triggers for:

1. Memory pressure warning
2. Memory pressure critical
3. Thermal serious
4. Thermal critical

## Expected Outputs

1. Trigger integration with the rule engine
2. Notify-only and manual-confirmation behavior
3. Tests or reproducible simulation notes

## Constraints

1. Never auto-enable destructive triggers by default.
2. Access thermal state correctly before registering for updates.
3. Keep the behavior conservative and explainable.

## Work Plan

1. Add memory-pressure and thermal-state observers.
2. Map trigger events into the rule engine without immediate destructive execution.
3. Add manual-confirmation and notify-only handling first.
4. Document any limits in trigger simulation or testing.

## Validation Loop

1. Simulate or otherwise exercise trigger handling.
2. Confirm rules fire in notify-only or confirm mode by default.
3. Verify no destructive trigger path is active without explicit opt-in.

## Artifact Requirement

A markdown trigger demo note, test, or screenshot of conservative trigger behavior.

## Done When

1. Trigger events can drive rule evaluation.
2. Default behavior remains conservative.
3. The feature is ready for adaptive sampling and hardening work.

## Handoff

Update `progress.txt`, then notify P6.T1 owners.
