# P2.T3 Inspector Panel

Owner: AppKit UI
Status: NOT_STARTED
Depends on: P2.T1, P1.T6
Parallel with: P2.T2, P2.T4

## Objective

Make row selection useful by exposing forensic detail for the selected process or group.

## Scope

Show at least:

1. Executable path
2. Bundle identifier
3. Parent PID
4. Launch time
5. Raw name
6. Naming confidence
7. Copy-to-clipboard for path and command line

## Expected Outputs

1. Inspector controller and view
2. Lazy rendering for expensive fields
3. Clipboard actions

## Constraints

1. Inspector rendering must not block table refresh.
2. Use the snapshot model as the source of truth.
3. Make missing fields explicit rather than blank and ambiguous.

## Work Plan

1. Build inspector view models from the selected snapshot item.
2. Render the required fields and action buttons.
3. Add copy actions and empty-state behavior.

## Validation Loop

1. Select several different row types and confirm the inspector updates correctly.
2. Verify expensive data is loaded lazily or cheaply enough for smooth selection changes.
3. Confirm copy actions provide the expected strings.

## Artifact Requirement

An inspector screenshot showing a populated selection.

## Done When

1. A human can inspect a process from the UI alone.
2. Confidence and raw-path data are visible.
3. The inspector remains responsive while the table updates.

## Handoff

Update `progress.txt`, then notify P5.T1 and P5.T3 owners.
