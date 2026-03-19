# P4.T3 Node Naming Extractor

Owner: Grouping / Heuristics
Status: NOT_STARTED
Depends on: P4.T1
Parallel with: P4.T2, P4.T4

## Objective

Turn runtime-launched Node workloads into project or task names that developers can act on immediately.

## Scope

Support detection for:

1. Direct script path
2. `npm run`
3. `pnpm`
4. `yarn`
5. `tsx`
6. `ts-node`
7. `nodemon`
8. `vite`
9. `next`
10. Electron helper separation

## Expected Outputs

1. Node naming extractor
2. Fixture-backed tests
3. Confidence-aware display outputs

## Constraints

1. Prefer repo or task context over raw `node`.
2. Do not misclassify Electron helpers as plain Node jobs.
3. Keep wrapper detection easy to extend.

## Work Plan

1. Parse Node launch context from the command-line corpus.
2. Build extractor stages for direct scripts, package-manager wrappers, and common dev servers.
3. Handle Electron as an app-family case.
4. Add tests for each supported wrapper or launcher type.

## Validation Loop

1. Run the extractor across the Node fixture matrix.
2. Confirm repo or task names appear where expected.
3. Review ambiguous wrappers and lower confidence instead of overfitting.

## Artifact Requirement

Node specimen tests and a note for unresolved ambiguous wrappers.

## Done When

1. Supported Node workloads display meaningful names.
2. Electron helpers stay in app families.
3. Confidence reflects the actual inference strength.

## Handoff

Update `progress.txt`, then notify P4.T5 owners.
