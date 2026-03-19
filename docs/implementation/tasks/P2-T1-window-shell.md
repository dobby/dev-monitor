# P2.T1 Window Shell

Owner: AppKit UI
Status: NOT_STARTED
Depends on: P0.T2, P1.T6
Parallel with: P2.T2, P2.T3

## Objective

Create the stable three-pane AppKit shell that all later UI work plugs into.

## Scope

1. Left sidebar
2. Main list area
3. Right inspector
4. Controller-driven AppKit composition using `NSSplitViewController`

## Expected Outputs

1. Launchable multi-pane shell
2. Data flow from mock or live snapshots into the shell
3. Basic navigation structure for planned views

## Constraints

1. Keep sampler work off the main thread.
2. Keep UI updates on the main thread.
3. Do not let view classes own grouping or sampling logic.

## Work Plan

1. Build the split-view shell and navigation wiring.
2. Create controller boundaries for sidebar selection, list presentation, and inspector state.
3. Connect mock snapshot data first, then confirm the shell can accept live data.

## Validation Loop

1. Launch the app and verify pane layout stability on window resize.
2. Switch between placeholder sections and confirm selection state is routed centrally.
3. Confirm no background sampling work blocks the UI thread.

## Artifact Requirement

A screenshot of the three-pane shell.

## Done When

1. The app launches into a stable multi-pane shell.
2. The shell can host either mock or live data.
3. Later UI tasks can extend it without architectural churn.

## Handoff

Update `progress.txt`, then notify P2.T2, P2.T3, P3.T4, and P5.T3 owners.
