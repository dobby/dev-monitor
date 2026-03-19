# Evaluation Rubric

This rubric defines what counts as success at each phase of Dev Monitor. It is intentionally observable, repeatable, and aligned to the locked corrections in the product spec.

## Global Rules

1. Use Activity Monitor only as a sanity reference, never as a parity target.
2. Prefer checks that can be repeated from a clean machine or a clean fixture launch.
3. If a phase cannot be judged from an observable artifact, the phase is not ready.
4. Every phase ends with a human checkpoint before the next phase starts.

## Phase 0: Architecture Lock And Test Harness

Pass when:

1. The ADR pack exists and locks the non-negotiable architecture decisions.
2. The project skeleton builds its five targets cleanly.
3. The fixture matrix launches from one command and the run note describes each fixture name and grouping expectation.
4. This rubric exists and the phase checkpoint is explicit.

Fail when:

1. Any phase-0 artifact is missing or only implied in prose.
2. The skeleton blurs module boundaries or introduces helper/XPC work.
3. The fixture pack depends on undocumented setup.

Human checkpoint:

1. Confirm the architecture decisions match the spec.
2. Confirm the fixture matrix names are the ones later grouping tasks will infer.
3. Approve the project shape before Phase 1 begins.

Activity Monitor sanity check:

1. Launch the same fixture workloads in Activity Monitor.
2. Compare only the visible process presence and rough process families, not exact metrics or UI layout.

## Phase 1: Raw Sampler Prototype

Pass when:

1. Raw process identity is stable across short-lived churn.
2. Public APIs are used first and the implementation does not rely on private system-monitoring behavior.
3. Memory footprint and CPU sampling are present as process facts.

Fail when:

1. Identity changes for the same process without a real process restart.
2. Sampling logic is merged into the UI or depends on helper work.

Human checkpoint:

1. Verify the raw process list matches the fixture matrix and the running desktop state.
2. Confirm the CPU and memory numbers are plausible relative to the fixtures.

Activity Monitor sanity check:

1. Compare a handful of rows against Activity Monitor to catch obvious omissions.
2. Do not require exact numeric parity.

## Phase 2: First AppKit UI Prototype

Pass when:

1. The main window loads through AppKit.
2. The flat list, selection, and inspector surfaces are usable at developer density.
3. The UI remains responsive while the fixture matrix runs.

Fail when:

1. UI code owns sampling or action logic.
2. The window is only a mock shell with no usable data flow.

Human checkpoint:

1. Confirm the window is navigable and the list can be read quickly.
2. Confirm the UI does not block during launch or refresh.

Activity Monitor sanity check:

1. Compare the visible process list for basic coverage and launch timing.

## Phase 3: Grouping Prototype

Pass when:

1. Parent tree, application groups, and inclusive totals work on the fixture matrix.
2. Group identity is deterministic enough to explain why a row belongs where it does.

Fail when:

1. Parent PID is treated as the only grouping model.
2. Inclusive totals drift from their member rows in a way the UI cannot explain.

Human checkpoint:

1. Verify that the tree and group views agree with the fixture launch shapes.
2. Confirm totals roll up correctly for selected groups.

Activity Monitor sanity check:

1. Compare only high-level parent relationships and app grouping cues.

## Phase 4: Runtime Naming And Developer-Centric Grouping

Pass when:

1. Java and Node naming is meaningfully better than raw binaries.
2. Naming confidence is exposed instead of hidden.
3. The fixture corpus covers jar, main-class, Gradle, Spring Boot, script, npm, and pnpm cases.

Fail when:

1. All runtimes collapse into the same generic display name.
2. Project-root inference or naming heuristics are not reproducible against the fixture corpus.

Human checkpoint:

1. Review the names produced for each fixture scenario.
2. Confirm confidence levels make it clear where the inference is strong versus weak.

Activity Monitor sanity check:

1. Compare only whether the inferred project and runtime surface are better than the raw command line.

## Phase 5: Safe Actions And Kill Rules

Pass when:

1. Destructive actions route through the central action layer.
2. Dry-run previews and audit output are visible before any action is executed.
3. Kill rules cannot act outside their intended scope.

Fail when:

1. UI callbacks directly signal processes.
2. A destructive path lacks an inspectable audit trail.

Human checkpoint:

1. Confirm a dry-run explains what would happen before any action is taken.
2. Confirm the audit trail records the action intent and target identity.

Activity Monitor sanity check:

1. Use Activity Monitor only to confirm that the target process still exists after a dry run.

## Phase 6: Hardening Into A Useful PoC

Pass when:

1. The app survives noisy desktop churn and repeated fixture launches.
2. Snapshot diffs and watch-list behavior are stable enough for repeat review.
3. Diagnostics export enough evidence to explain the monitor's behavior.

Fail when:

1. The app crashes, hangs, or loses process identity under repeated churn.
2. The final demo requires hidden manual recovery steps.

Human checkpoint:

1. Review the recorded demo against the rubric and fixture matrix.
2. Approve only if the PoC is genuinely useful on a real developer desktop.

Activity Monitor sanity check:

1. Compare the same noisy session in Activity Monitor as a reference point for missing data, not product parity.
