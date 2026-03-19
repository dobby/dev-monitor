# P5.T3 Rule Editor And Dry-Run UI

Owner: AppKit UI
Status: NOT_STARTED
Depends on: P5.T2, P2.T1
Parallel with: P5.T4

## Objective

Expose rules in a way that lets users understand impact before they enable any destructive behavior.

## Scope

1. Rule editor surface in the app
2. Dry-run preview showing current matches
3. Match reason display
4. Intended action display
5. Projected footprint reclaim where possible

## Expected Outputs

1. Rule editor UI
2. Dry-run preview UI
3. Wiring to the pure evaluation engine

## Constraints

1. The preview must be the default interaction path.
2. Do not hide match reasons.
3. Keep the UI conservative: clear, inspectable, and not action-happy.

## Work Plan

1. Build a rule editor form or pane.
2. Connect it to the backend rule schema.
3. Add live dry-run preview using the current snapshot.
4. Render match reasons and intended actions clearly.

## Validation Loop

1. Create rules against fixture processes and confirm the preview matches expectations.
2. Try intentionally broad rules and ensure overmatch is visible before save or enable.
3. Confirm the UI does not execute actions while in dry-run mode.

## Artifact Requirement

A screenshot of the rule editor with dry-run matches visible.

## Done When

1. A human can create a rule without blind overmatch risk.
2. Dry-run previews show exact targets and reasons.
3. The UI stays tied to the pure evaluation engine.

## Handoff

Update `progress.txt`, then attach the screenshot to the Phase 5 review.
