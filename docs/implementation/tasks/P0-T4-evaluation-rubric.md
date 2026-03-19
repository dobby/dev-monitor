# P0.T4 Evaluation Rubric

Owner: Fixtures / QA
Status: NOT_STARTED
Depends on: P0.T3
Parallel with: P0.T2

## Objective

Define how each phase will be judged so the project does not drift into subjective or moving-goal acceptance.

## Scope

Create `docs/evaluation.md` with pass criteria for:

1. Correctness
2. Responsiveness
3. Crash resistance
4. Naming quality
5. Action safety

## Expected Outputs

1. A phase-by-phase checklist
2. Side-by-side Activity Monitor sanity-comparison steps
3. Clear human checkpoint instructions for each phase

## Constraints

1. Use Activity Monitor as a sanity reference only, not a parity contract.
2. Keep the rubric observable and verifiable.
3. Avoid vague acceptance language such as "looks good" or "feels stable."

## Work Plan

1. Define pass and fail examples for each evaluation category.
2. Add the human review steps for each phase gate.
3. Include the fixture matrix where phase validation depends on real workloads.

## Validation Loop

1. Re-read each phase in the implementation plan and confirm the rubric covers it.
2. Remove checks that cannot be observed or repeated.
3. Ensure every phase ends with an actionable human decision.

## Artifact Requirement

The visible artifact is `docs/evaluation.md`.

## Done When

1. Every phase has explicit pass criteria.
2. Humans can review work without guessing what success means.
3. Future agents can validate against the same rubric.

## Handoff

Update `progress.txt` and link the rubric in future phase checkpoint notes.
