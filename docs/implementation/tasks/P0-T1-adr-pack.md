# P0.T1 ADR Pack

Owner: Planner / Integrator
Status: NOT_STARTED
Depends on: none
Parallel with: P0.T2, P0.T3

## Objective

Freeze the architectural decisions that must not drift while other agents start building.

## Scope

Create short ADRs for:

1. AppKit over UIKit / Catalyst
2. Unsandboxed PoC
3. Public APIs only
4. No helper before post-PoC
5. Snapshot-first architecture
6. Memory footprint as primary memory number

## Expected Outputs

1. `docs/adr/` directory
2. One ADR markdown file per decision
3. Cross-reference from each ADR back to `docs/spec/monitor-app-spec.md`

## Constraints

1. Each ADR must include rationale, rejected alternatives, and reversal conditions.
2. Do not write speculative helper architecture beyond a short deferred note.
3. Keep ADRs short enough that future agents will actually read them.

## Work Plan

1. Create the ADR directory and naming convention.
2. Draft each ADR with decision, context, consequences, rejected alternatives, and reversal trigger.
3. Ensure every decision matches the current spec and does not conflict with later tasks.
4. Add a short `README.md` to the ADR folder explaining status labels.

## Validation Loop

1. Read the spec and confirm every locked correction is represented by an ADR.
2. Review the ADRs for contradictions, missing reversal conditions, and helper creep.
3. Ask whether any later task would need to reinterpret the decision; if yes, fix the ADR now.
4. If a decision remains unclear, write that ambiguity explicitly instead of burying it.

## Artifact Requirement

The visible artifact is the ADR pack itself.

## Done When

1. `docs/adr/` exists with the ADR set above.
2. The ADRs are internally consistent.
3. Future task files can reference stable architecture decisions without re-litigating them.

## Handoff

Update `progress.txt`, then notify the owners of P0.T2 and P1.T1 that architecture-heavy work can proceed.
