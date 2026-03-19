# ADR-0005: Snapshot-First Architecture

Status: Accepted
Date: 2026-03-19

Related spec:
- [`docs/spec/monitor-app-spec.md`](../spec/monitor-app-spec.md), Core Design Rules
- [`docs/spec/monitor-app-spec.md`](../spec/monitor-app-spec.md), Core Runtime Model
- [`docs/spec/monitor-app-spec.md`](../spec/monitor-app-spec.md), Data Collection Pipeline

## Decision

The monitoring pipeline is snapshot-first. Raw process facts are collected first, then transformed into immutable published snapshots that downstream grouping, naming, diffing, and UI layers consume.

## Rationale

The product has multiple derived views, naming strategies, and safety rules that all depend on the same process truth. A snapshot-first model keeps sampling isolated from presentation logic, makes the pipeline testable with fixtures, and lets later tasks compare or diff results without coupling the UI to live mutable bridge state.

## Rejected Alternatives

- UI-driven live sampling objects that mutate in place. Rejected because they blur the boundary between collection and presentation and make testing harder.
- Grouping or naming on the hot path before raw collection is stable. Rejected because it would mix inference with fact gathering and make failures harder to diagnose.

## Consequences

- `MonitorCore` must define snapshot-oriented models and protocols before real sampling exists.
- Mock snapshots are the correct Phase 0 artifact for unblocking the UI skeleton.
- Future diffing, grouping, and evaluation tasks should take snapshots as inputs and produce deterministic artifacts.

## Reversal Conditions

Revisit this ADR only if snapshot publication becomes a proven performance bottleneck that cannot be fixed while keeping the same external immutable snapshot contract.
