# P6.T5 PoC Acceptance Demo

Owner: Planner / Integrator
Status: NOT_STARTED
Depends on: P4.T7, P6.T1, P6.T2, P6.T3, P6.T4
Parallel with: none

## Objective

Create one repeatable acceptance demo that proves the PoC is already useful without hand-waving.

## Scope

Script a demo that:

1. Launches fixtures
2. Shows flat list
3. Switches to parent tree
4. Switches to app groups
5. Switches to runtime groups
6. Selects a set and shows total footprint
7. Dry-runs a kill rule
8. Runs one safe manual action
9. Shows snapshot diff after fixture restart

## Expected Outputs

1. Demo script or checklist
2. Recorded failures and rough edges note
3. Optional demo clip or screenshot sequence

## Constraints

1. Do not hide failures; list them separately from nice-to-haves.
2. Keep the demo runnable on one machine with the fixture matrix.
3. Use the evaluation rubric for final signoff.
4. Do not claim runtime-group coverage unless `P4.T6` and `P4.T7` are complete.

## Work Plan

1. Turn the desired demo flow into a step-by-step script.
2. Rehearse it against the current build and fix the biggest blockers.
3. Record screenshots or a clip if helpful.
4. Write a short rough-edges note so the team knows what remains after PoC acceptance.

## Validation Loop

1. Run the full demo from a clean start more than once.
2. Confirm the demo does not rely on hidden manual cleanup.
3. Review the rough-edges note and make sure it is honest.

## Artifact Requirement

A recorded demo checklist, optionally backed by screenshots or a clip.

## Done When

1. A human can say the PoC is already useful.
2. The full demo runs start to finish on one machine.
3. Remaining gaps are documented separately from acceptance.

## Handoff

Update `progress.txt` and use the demo checklist as the final Phase 6 checkpoint artifact.
