# ADR-0004: No Helper In The First PoC

Status: Accepted
Date: 2026-03-19

Related spec:
- [`docs/spec/monitor-app-spec.md`](../spec/monitor-app-spec.md), Locked Corrections
- [`docs/spec/monitor-app-spec.md`](../spec/monitor-app-spec.md), Non-Goals For The PoC
- [`docs/spec/monitor-app-spec.md`](../spec/monitor-app-spec.md), Optional future helper

## Decision

The first PoC ships helper-free. No XPC service, privileged helper, or helper protocol target is added in Phase 0 through Phase 6.

## Rationale

The project does not yet have evidence that a helper is necessary for the core developer workflows. Adding one now would widen the build, signing, and privilege surface before the team has proven the product value or documented the actual visibility gaps. The spec already defines helper work as a post-PoC option only.

## Rejected Alternatives

- Adding a helper target preemptively in the initial repo skeleton. Rejected because it creates architectural drag and implies requirements that have not been proven.
- Defining XPC protocol layers in Phase 0. Rejected because the PoC contract surface is already large enough without speculative helper interfaces.

## Consequences

- The Phase 0 project skeleton includes only `MonitorApp`, `MonitorCore`, `MonitorBridge`, `MonitorFixtures`, and `MonitorTests`.
- Safe action work in later phases must operate within the capabilities of the unsandboxed app process.
- If action or visibility gaps appear, they must be documented as evidence for a later ADR rather than patched with an unplanned helper.

## Reversal Conditions

Revisit this ADR only after the PoC demonstrates a concrete missing capability that materially blocks the product and cannot be solved with the approved public API stack inside the main app.
