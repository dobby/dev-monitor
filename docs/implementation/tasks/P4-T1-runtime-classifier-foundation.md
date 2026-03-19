# P4.T1 Runtime Classifier Foundation

Owner: Grouping / Heuristics
Status: NOT_STARTED
Depends on: P1.T5, P1.T6
Parallel with: P4.T2, P4.T3

## Objective

Introduce a small, composable runtime classifier that all developer-centric naming and grouping can build on.

## Scope

Classify every process into one of:

1. `app`
2. `java`
3. `node`
4. `python`
5. `browserHelper`
6. `genericCLI`
7. `system`
8. `unknown`

## Expected Outputs

1. Runtime kind enum and classifier implementation
2. Tests covering representative process signatures
3. Integration into process presentation

## Constraints

1. Keep rules small and explainable.
2. Use executable path, argv markers, bundle metadata, and known wrappers only.
3. Do not let runtime classification override app-family grouping improperly.

## Work Plan

1. Define the runtime kind model and confidence hooks.
2. Build classifier rules from the command-line corpus and app metadata.
3. Add tests for obvious and ambiguous cases.

## Validation Loop

1. Run the classifier across fixture data and common desktop apps.
2. Confirm every process gets a runtime kind, even if it is `unknown`.
3. Review ambiguous cases and downgrade confidence rather than forcing precision.

## Artifact Requirement

Runtime classifier tests or a corpus-backed markdown note.

## Done When

1. Runtime kinds exist for all processes.
2. The classifier is explainable and testable.
3. Java and Node naming tasks can build on a stable base.

## Handoff

Update `progress.txt`, then notify P4.T2, P4.T3, P4.T4, and P5.T2 owners.
