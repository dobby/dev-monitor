# Dev Monitor Implementation Plan

Status: Active planning document
Last updated: 2026-03-19

This directory turns the product spec into an execution system for autonomous agents. Every task file is intended to be picked up by a single agent or agent cluster and driven to completion with a visible artifact, a validation loop, and a clear handoff.

## 1. Fixed Orchestration Rules

These rules apply to every task and phase.

1. One subagent per task cluster, not per tiny function.
2. The Planner / Integrator owns the dependency graph, ADRs, merge order, and cross-task contracts.
3. No private APIs, no scraping Activity Monitor, and no speculative privileged helper work in the PoC.
4. Every task must land with at least one visible artifact: test, screenshot, fixture, demo clip, or markdown note.
5. Every phase ends with a human checkpoint before the next phase starts.
6. Any blocked task must write an ADR or issue note instead of silently changing architecture.
7. All runtime naming must expose confidence, not false certainty.
8. All actions must route through the central action layer, never directly from UI callbacks.

## 2. Agent Clusters

1. Planner / Integrator
   Strongest reasoning and coding model. Owns ADRs, task graph, contracts, merge order, and final integration.
2. Bridge / Sampling agent
   Strong coding model. Owns `MonitorBridge`, public process collection, metrics sampling, and low-level error handling.
3. AppKit UI agent
   Strong coding model. Owns the window shell, table, outline, inspector, menus, and UI refresh discipline.
4. Grouping / Heuristics agent
   Strong reasoning and coding model. Owns grouping strategies, runtime classification, and naming heuristics.
5. Rules / Actions agent
   Strong coding model. Owns manual actions, rule evaluation, dry-run logic, and audit plumbing.
6. Fixtures / QA agent
   Medium coding model. Owns fixtures, corpus generation, golden outputs, regression checks, and evaluation rubrics.
7. Performance / Stability agent
   Strongest reasoning model. Owns adaptive sampling, soak tests, race hardening, and performance instrumentation.

## 3. Directory Map

1. `docs/spec/monitor-app-spec.md`
   Product specification and locked architectural decisions.
2. `docs/implementation/README.md`
   This plan index and orchestration contract.
3. `docs/implementation/progress.txt`
   Shared progress board and append-only activity log.
4. `docs/implementation/tasks/`
   One markdown file per task.

## 4. Phase Structure

1. Phase 0: architecture lock and test harness
2. Phase 1: raw sampler prototype
3. Phase 2: first AppKit UI prototype
4. Phase 3: grouping prototype
5. Phase 4: runtime naming and developer-centric grouping
6. Phase 5: actions and kill rules
7. Phase 6: hardening into a useful PoC

Every phase has:

1. A bounded set of task files.
2. An explicit dependency map.
3. A mandatory human checkpoint.
4. A visible artifact requirement.

## 5. Cross-Phase Merge Order

1. `P0.T1` must land before any architecture-heavy work.
2. `P1.T1` and `P1.T6` unlock almost everything else.
3. `P2.T1` can start once mock snapshots exist, even if the real sampler is incomplete.
4. `P3.T1` and `P3.T2` can run in parallel after `P1.T6`.
5. `P4.T2` and `P4.T3` can run in parallel after `P4.T1` and `P1.T5`.
6. `P4.T6` starts after the runtime classifier and extractors have stabilized.
7. `P4.T7` starts after `P3.T4` and `P4.T6`.
8. `P5.T2` starts only once runtime kinds and group identities are stable enough to target safely.
9. `P6.T1` waits until both the sampler and UI are real enough to profile.

## 6. How Agents Must Work A Task

Each task file follows the same operating contract.

1. Read the task file and the spec first.
2. Confirm dependencies are complete in `progress.txt`.
3. Work only inside the task’s owned scope unless the task explicitly allows cross-module edits.
4. Produce the required artifact before claiming completion.
5. Run the validation loop in the task file until all checks pass or a real blocker is discovered.
6. If blocked, write the required ADR or issue note and mark the task `BLOCKED`.
7. Update `progress.txt` when entering `IN_PROGRESS`, `BLOCKED`, `READY_FOR_REVIEW`, and `DONE`.

## 7. Human Checkpoints

Human review is required:

1. After Phase 0 to confirm architecture and fixtures.
2. After Phase 1 to confirm raw process facts and metrics plausibility.
3. After Phase 2 to confirm UI usability.
4. After Phase 3 to confirm grouping correctness.
5. After Phase 4 to confirm runtime naming quality.
6. After Phase 5 to confirm action safety.
7. After Phase 6 to confirm the PoC is genuinely useful.

## 8. Visible Artifact Rule

Each task must land with at least one artifact from this list:

1. Automated test or fixture.
2. Screenshot or demo clip.
3. Golden JSON or corpus file.
4. ADR or issue note.
5. Markdown summary note tied to the work.

No task is complete if the code changed but there is no artifact that proves or explains the change.

## 9. Progress Tracking Protocol

`progress.txt` is shared by planner, agents, and subagents. It has two sections:

1. `Current Board`
   One row per task with owner, status, dependencies, and artifact expectation.
2. `Activity Log`
   Append-only entries with timestamp, actor, task, status change, artifact path, and short note.

Status values:

1. `NOT_STARTED`
2. `IN_PROGRESS`
3. `BLOCKED`
4. `READY_FOR_REVIEW`
5. `DONE`

## 10. Task Index

### Phase 0

1. [P0-T1 ADR pack](./tasks/P0-T1-adr-pack.md)
2. [P0-T2 repo and module skeleton](./tasks/P0-T2-repo-and-module-skeleton.md)
3. [P0-T3 fixture pack](./tasks/P0-T3-fixture-pack.md)
4. [P0-T4 evaluation rubric](./tasks/P0-T4-evaluation-rubric.md)

### Phase 1

1. [P1-T1 bridge PID inventory and identity](./tasks/P1-T1-bridge-pid-inventory-and-identity.md)
2. [P1-T2 app metadata merge](./tasks/P1-T2-app-metadata-merge.md)
3. [P1-T3 metric sampler memory-disk-energy](./tasks/P1-T3-metric-sampler-memory-disk-energy.md)
4. [P1-T4 CPU sampling spike](./tasks/P1-T4-cpu-sampling-spike.md)
5. [P1-T5 command-line-and-cwd-acquisition-spike](./tasks/P1-T5-command-line-and-cwd-acquisition-spike.md)
6. [P1-T6 snapshot builder and export](./tasks/P1-T6-snapshot-builder-and-export.md)

### Phase 2

1. [P2-T1 window shell](./tasks/P2-T1-window-shell.md)
2. [P2-T2 flat process table](./tasks/P2-T2-flat-process-table.md)
3. [P2-T3 inspector panel](./tasks/P2-T3-inspector-panel.md)
4. [P2-T4 selection model and totals](./tasks/P2-T4-selection-model-and-totals.md)
5. [P2-T5 search sort and refresh discipline](./tasks/P2-T5-search-sort-and-refresh-discipline.md)

### Phase 3

1. [P3-T1 parent tree builder](./tasks/P3-T1-parent-tree-builder.md)
2. [P3-T2 app-family grouping](./tasks/P3-T2-app-family-grouping.md)
3. [P3-T3 inclusive metric aggregation](./tasks/P3-T3-inclusive-metric-aggregation.md)
4. [P3-T4 hierarchical UI modes](./tasks/P3-T4-hierarchical-ui-modes.md)
5. [P3-T5 group correctness tests](./tasks/P3-T5-group-correctness-tests.md)

### Phase 4

1. [P4-T1 runtime classifier foundation](./tasks/P4-T1-runtime-classifier-foundation.md)
2. [P4-T2 Java naming extractor](./tasks/P4-T2-java-naming-extractor.md)
3. [P4-T3 Node naming extractor](./tasks/P4-T3-node-naming-extractor.md)
4. [P4-T4 project-root inference](./tasks/P4-T4-project-root-inference.md)
5. [P4-T5 golden naming corpus](./tasks/P4-T5-golden-naming-corpus.md)
6. [P4-T6 runtime-group builder](./tasks/P4-T6-runtime-group-builder.md)
7. [P4-T7 runtime-group UI mode](./tasks/P4-T7-runtime-group-ui-mode.md)

### Phase 5

1. [P5-T1 safe action backend](./tasks/P5-T1-safe-action-backend.md)
2. [P5-T2 rule engine backend](./tasks/P5-T2-rule-engine-backend.md)
3. [P5-T3 rule editor and dry-run UI](./tasks/P5-T3-rule-editor-and-dry-run-ui.md)
4. [P5-T4 audit log and safeguards](./tasks/P5-T4-audit-log-and-safeguards.md)
5. [P5-T5 memory-pressure and thermal triggers](./tasks/P5-T5-memory-pressure-and-thermal-triggers.md)

### Phase 6

1. [P6-T1 adaptive sampling](./tasks/P6-T1-adaptive-sampling.md)
2. [P6-T2 watch list and snapshot diff](./tasks/P6-T2-watch-list-and-snapshot-diff.md)
3. [P6-T3 race churn and soak hardening](./tasks/P6-T3-race-churn-and-soak-hardening.md)
4. [P6-T4 developer diagnostics export](./tasks/P6-T4-developer-diagnostics-export.md)
5. [P6-T5 PoC acceptance demo](./tasks/P6-T5-poc-acceptance-demo.md)

## 11. Recommended Orchestrator Launch Order

Launch the work in this order:

1. Planner / Integrator for ADRs and interface contracts.
2. Bridge / Sampling for raw process sampling and identity.
3. Fixtures / QA for the launch corpus and evaluation rubric.
4. AppKit UI once mock snapshots exist.
5. Grouping / Heuristics once raw process facts and launch-context corpus exist.
6. Rules / Actions once grouping and runtime kinds are stable enough to target safely.
7. Performance / Stability continuously from Phase 1 onward, with deeper work in Phases 5 and 6.

## 12. Final PoC Acceptance Checklist

The project is not a successful PoC until all of the following are true:

1. Live process list with stable identity.
2. Parent-tree mode.
3. App-group mode.
4. Runtime-group mode.
5. Java naming good enough for Gradle and Spring Boot.
6. Node naming good enough for direct runtime and package-manager launches.
7. Multi-select totals for footprint and CPU.
8. Safe manual terminate or quit actions.
9. Dry-run rule engine with audit log.
10. Snapshot diff and watch list.
11. Stable enough to survive a noisy desktop session.
