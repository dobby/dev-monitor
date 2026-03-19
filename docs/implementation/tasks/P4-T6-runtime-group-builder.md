# P4.T6 Runtime-Group Builder

Owner: Grouping / Heuristics
Status: NOT_STARTED
Depends on: P4.T1, P4.T2, P4.T3, P4.T4
Parallel with: P4.T5

## Objective

Turn runtime classification and naming outputs into a first-class grouping strategy that reflects developer-meaningful ownership instead of raw ancestry.

## Scope

Build a grouping strategy that can cluster runtime processes by:

1. Inferred project root
2. Launched artifact
3. Runtime-specific family rules
4. Explicit user overrides if present later

## Expected Outputs

1. Runtime-group builder in `MonitorCore`
2. Stable runtime group IDs
3. Golden JSON for expected runtime-group membership

## Constraints

1. Keep runtime grouping separate from app-family grouping and parent-tree logic.
2. Prefer low false-merge rates over aggressive collapsing.
3. Every group should be explainable from captured facts or runtime heuristics.

## Work Plan

1. Define the runtime-group identity model and membership rules.
2. Use runtime kind, normalized names, project roots, and launch context to assign groups.
3. Keep singletons where confidence is too low to merge safely.
4. Add fixture-backed golden outputs for Java, Node, and generic CLI cases.

## Validation Loop

1. Run the builder across the naming corpus and live fixture matrix.
2. Confirm JVM and Node families group by project or launched artifact where justified.
3. Review ambiguous cases and split groups rather than overmerge.

## Artifact Requirement

Runtime-group golden JSON fixtures or equivalent regression tests.

## Done When

1. Runtime groups exist as a separate strategy.
2. Developer workflows can be inspected by project or launched artifact.
3. Group IDs are stable enough for UI selection and rules.

## Handoff

Update `progress.txt`, then notify P4.T7, P5.T2, and P6.T5 owners.
