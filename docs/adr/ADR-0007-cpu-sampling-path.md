# ADR-0007: CPU Sampling Path

Status: Accepted
Date: 2026-03-19

Related spec:
- [`docs/spec/monitor-app-spec.md`](../spec/monitor-app-spec.md), Public API stack
- [`docs/spec/monitor-app-spec.md`](../spec/monitor-app-spec.md), Metrics
- [`docs/spec/monitor-app-spec.md`](../spec/monitor-app-spec.md), Data Collection Pipeline
- [`docs/spec/monitor-app-spec.md`](../spec/monitor-app-spec.md), Performance Rules

## Decision

Use `PROC_PIDTASKINFO.pti_total_user + pti_total_system` as the primary CPU sampling path for the Phase 1 bridge and snapshot pipeline.

Keep `proc_pid_rusage(..., RUSAGE_INFO_CURRENT, ...)` as the richer metrics call for later memory, disk, and energy collection, but do not make it the primary CPU formula on the hot path.

## Rationale

The live benchmark run on the fixture matrix showed that both formulas tracked the same busy processes well enough for this phase, but `PROC_PIDTASKINFO` was materially cheaper on this machine:

- `PROC_PIDTASKINFO`: `4.18` micros/call
- `proc_pid_rusage`: `8.71` micros/call
- Top-1 agreement: `1.00`
- Top-5 overlap: `0.80`

That is close enough ranking behavior to keep the cheaper call. The spec already treats CPU as delta-based over a fixed interval, so the right tradeoff is to preserve responsiveness and keep the sampler simple rather than pay for richer per-process data that the CPU path does not need yet.

## Rejected Alternatives

- `proc_pid_rusage` as the primary CPU source. Rejected because the benchmark did not show a ranking advantage large enough to justify the extra cost on the CPU path.
- Private or Activity Monitor-derived APIs. Rejected by the public-API-only correction in the spec.
- A hybrid path that switches formulas based on process type. Rejected because the added branching would make the CPU path harder to reason about without clear evidence of benefit.

## Consequences

- The CPU sampler stays on the cheapest public API that still tracked the same top busy processes during the benchmark.
- `proc_pid_rusage` remains available for the later Phase 1 metrics sampler where footprint, disk I/O, and energy are the primary reasons to call it.
- If the CPU path later needs richer diagnostics, that change should come with a fresh benchmark instead of being justified by intuition.

## Known Inaccuracies

- The benchmark is wall-clock based, so scheduler noise and fixture churn can move the microseconds-per-call numbers.
- The kernel headers do not document the exact UI normalization used by Activity Monitor, so this ADR treats the benchmark as comparison evidence rather than parity proof.
- Host normalization uses `host_statistics64(HOST_CPU_LOAD_INFO)` ticks, which is suitable for comparing formulas but not for claiming exact display equivalence.
- The process-time counters are only as good as the current sample window; a PID that exits mid-sample is dropped instead of being coerced to zero.

## Reversal Conditions

Revisit this ADR if later measurements on target hardware show `proc_pid_rusage` is effectively equal or cheaper, or if the CPU path starts needing the richer `rusage` payload often enough that a single call becomes the clearer choice.
