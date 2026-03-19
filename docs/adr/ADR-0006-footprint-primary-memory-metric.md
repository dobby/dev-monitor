# ADR-0006: Footprint As The Primary Memory Metric

Status: Accepted
Date: 2026-03-19

Related spec:
- [`docs/spec/monitor-app-spec.md`](../spec/monitor-app-spec.md), Locked Corrections
- [`docs/spec/monitor-app-spec.md`](../spec/monitor-app-spec.md), Core Runtime Model
- [`docs/spec/monitor-app-spec.md`](../spec/monitor-app-spec.md), Metrics

## Decision

Use memory footprint as the primary memory metric throughout the PoC. Resident memory remains available as a secondary diagnostic field when the data is available.

## Rationale

The monitor is aimed at developers diagnosing real machine pressure on high-churn desktops. Footprint is the best primary signal for that goal and matches the explicit spec correction. Keeping resident memory as secondary context preserves useful diagnostics without letting an easier but less representative number dominate sorting, grouping, or evaluation.

## Rejected Alternatives

- Resident memory as the primary number. Rejected because the spec explicitly prefers footprint.
- Collapsing missing memory values to zero. Rejected because unavailable metrics must remain `nil` rather than implying false precision.

## Consequences

- The initial models and mock data should represent `footprintBytes` as first-class and `residentBytes` as optional context.
- Evaluation notes and later UI defaults should treat footprint as the default memory column and sort.
- Sampling ADRs and tests should call out gaps in footprint collection explicitly instead of silently promoting another metric.

## Reversal Conditions

Revisit this ADR only if public APIs prove footprint cannot be collected reliably enough for the PoC, or if user testing shows that another memory metric better supports the core workflows without weakening diagnostic value.
