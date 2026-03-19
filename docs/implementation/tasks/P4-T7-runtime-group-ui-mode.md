# P4.T7 Runtime-Group UI Mode

Owner: AppKit UI
Status: NOT_STARTED
Depends on: P3.T4, P4.T6
Parallel with: none

## Objective

Expose runtime groups as a first-class mode in the main UI so users can inspect developer workloads by project or launched artifact.

## Scope

1. Add runtime-group mode to the sidebar or toolbar mode switcher
2. Render runtime groups in the main list or outline
3. Preserve selection and sorting behavior where sensible

## Expected Outputs

1. Runtime-group presentation wiring
2. UI surface for switching into runtime groups
3. Screenshot or UI test proving the mode works

## Constraints

1. Reuse the shared presentation abstraction from `P3.T4`.
2. Preserve stable selection when a selected identity still exists in the new mode.
3. Do not fork the table implementation just for runtime groups.

## Work Plan

1. Plug the runtime-group builder into the existing mode system.
2. Render group rows with inclusive totals and runtime-relevant badges.
3. Verify mode switching, sorting, and inspector behavior in the new mode.

## Validation Loop

1. Switch between flat, parent-tree, app-group, and runtime-group modes on live data.
2. Confirm selection and inspector state remain coherent.
3. Validate that Java and Node fixtures are more understandable in runtime-group mode than in raw ancestry mode.

## Artifact Requirement

A screenshot or UI test showing runtime-group mode with real or fixture data.

## Done When

1. Runtime groups are available in the UI.
2. Mode switching remains coherent.
3. The acceptance demo can include runtime groups honestly.

## Handoff

Update `progress.txt`, then notify P6.T5 owners.
