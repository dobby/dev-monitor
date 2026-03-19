# P3.T2 App-Family Grouping

Owner: Grouping / Heuristics
Status: NOT_STARTED
Depends on: P1.T2, P1.T6
Parallel with: P3.T1, P3.T3

## Objective

Group multi-process apps into meaningful families so browsers, IDEs, Electron apps, and helper-heavy tools stop appearing as noise.

## Scope

Use a separate grouping strategy based on:

1. Bundle identifier
2. Bundle path
3. Executable ancestry
4. Helper naming patterns

## Expected Outputs

1. App-family grouping strategy
2. Group identity model
3. Golden outputs for representative app families

## Constraints

1. Keep false merges lower than false splits.
2. Do not mutate the parent tree to create app groups.
3. Prefer explainable grouping logic over opaque heuristics.

## Work Plan

1. Define the signals that justify app-family membership.
2. Build the grouping strategy as a separate pipeline stage.
3. Capture examples from browsers, IDEs, Electron apps, and helpers.
4. Add membership explanations for debugging and future UI inspection.

## Validation Loop

1. Run the grouping against helper-heavy desktop apps.
2. Confirm obvious app families collapse into meaningful groups.
3. Inspect ambiguous helpers and tune rules to avoid false merges.

## Artifact Requirement

Golden JSON fixtures for app-family membership.

## Done When

1. App-family grouping is separate from parent ancestry.
2. Major helper-heavy apps group meaningfully.
3. False merges stay acceptably low.

## Handoff

Update `progress.txt`, then notify P3.T4 and P3.T5 owners.
