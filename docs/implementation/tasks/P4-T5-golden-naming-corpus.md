# P4.T5 Golden Naming Corpus

Owner: Fixtures / QA
Status: NOT_STARTED
Depends on: P4.T2, P4.T3, P4.T4
Parallel with: none

## Objective

Create a durable naming corpus so future heuristic refactors can be made without fear or guesswork.

## Scope

1. Golden corpus of raw launch data and expected normalized names
2. Correct cases and ambiguous cases
3. Confidence downgrade behavior

## Expected Outputs

1. Naming corpus files
2. Golden tests
3. Notes for intentionally unresolved cases

## Constraints

1. Capture raw launch context alongside normalized output.
2. Include ambiguous cases instead of pretending the corpus is only clean inputs.
3. Keep corpus files human-readable enough for review.

## Work Plan

1. Export raw launch specimens from Java and Node fixtures.
2. Pair each specimen with expected display name, subtitle, runtime kind, and confidence.
3. Add tests that protect both correct naming and correct uncertainty.

## Validation Loop

1. Re-run the extractors against the corpus and inspect diffs.
2. Review naming regressions manually before updating any goldens.
3. Confirm ambiguity cases remain downgraded instead of drifting into false precision.

## Artifact Requirement

The golden naming corpus and associated regression tests.

## Done When

1. Naming changes can be refactored safely.
2. Confidence downgrade behavior is protected by tests.
3. The runtime naming phase has a clear acceptance artifact.

## Handoff

Update `progress.txt` and attach the corpus to the Phase 4 human checkpoint.
