# P3.T4 Hierarchical UI Modes

Owner: AppKit UI
Status: NOT_STARTED
Depends on: P2.T1, P2.T2, P3.T1, P3.T2
Parallel with: P3.T5

## Objective

Expose flat, tree, and group views in one consistent AppKit presentation system.

## Scope

Add view modes for:

1. Flat list
2. Parent tree
3. App groups

The runtime-group mode is added later by `P4.T7` after runtime naming work stabilizes.

## Expected Outputs

1. Shared presentation abstraction for list and hierarchy modes
2. `NSOutlineView` or equivalent hierarchical rendering
3. Mode-switch UI with stable selection preservation

## Constraints

1. Preserve selected stable identities when switching modes.
2. Keep sorting and selection behavior coherent across modes.
3. Do not duplicate table logic per mode.

## Work Plan

1. Define a presentation abstraction for flat rows and hierarchical rows.
2. Wire the parent-tree and app-group builders into the main UI shell.
3. Add mode switching from the sidebar or toolbar.
4. Preserve selection and scroll context as well as possible across mode changes.

## Validation Loop

1. Switch repeatedly between modes on live data.
2. Confirm selection survives when the selected identity still exists.
3. Confirm large helper families become more understandable in grouped modes.

## Artifact Requirement

A screenshot or short demo note showing mode switches with preserved context.

## Done When

1. Humans can switch between flat, tree, and app-group views.
2. Selection behavior stays coherent across modes.
3. The presentation layer is ready for the later runtime-group mode.

## Handoff

Update `progress.txt`, then notify P6.T1 owners.
