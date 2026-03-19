# P1.T4 CPU Benchmark

Date: 2026-03-19
Task: P1.T4 CPU spike

## Summary

The benchmark compared the two public-API CPU formulas from the plan while the fixture matrix was running.

Chosen path: Use `PROC_PIDTASKINFO` because the microbenchmark showed it was materially cheaper, and the ranking behavior was not different enough to justify the richer call on the CPU path alone.

## Method

- Sampled `2612` frames from the live process table.
- Used `10` candidate PIDs for the overhead microbenchmark.
- Normalized process CPU deltas against `host_statistics64(HOST_CPU_LOAD_INFO)` ticks and the active processor count.
- Compared top-process ordering stability across consecutive samples.

## Formula Comparison

| Formula | Micros / call | Misses | Top-1 agreement | Top-5 overlap | Fixture hits |
| --- | --- | --- | --- | --- | --- |
| `PROC_PIDTASKINFO.pti_total_user + pti_total_system` | `4.18` | `0` | `1.00` | `0.80` | CPU hog top hits: `0`; memory hog top hits: `0` |
| `proc_pid_rusage(...).ri_user_ptime + ri_system_ptime` | `8.71` | `0` | `1.00` | `0.80` | CPU hog top hits: `0`; memory hog top hits: `0` |

## Top Process Snapshots

### `PROC_PIDTASKINFO`

- PID `88673`: `96035300.88` (`88673-1773911466-997576`)
- PID `88673`: `57914231.88` (`88673-1773911466-997576`)
- PID `83169`: `54371705.88` (`83169-1773911153-288236`)
- PID `88670`: `38461735.29` (`88670-1773911466-395454`)
- PID `88671`: `37505735.29` (`88671-1773911466-399078`)
- PID `83169`: `33718899.53` (`83169-1773911153-288236`)
- PID `83169`: `28814873.16` (`83169-1773911153-288236`)
- PID `88670`: `27616353.62` (`88670-1773911466-395454`)

### `proc_pid_rusage`

- PID `88673`: `82914864.31` (`88673-1773911466-997576`)
- PID `88673`: `53208104.35` (`88673-1773911466-997576`)
- PID `83169`: `47495196.08` (`83169-1773911153-288236`)
- PID `88671`: `33908836.60` (`88671-1773911466-399078`)
- PID `88670`: `33685382.35` (`88670-1773911466-395454`)
- PID `83169`: `31953831.78` (`83169-1773911153-288236`)
- PID `88671`: `26420524.64` (`88671-1773911466-399078`)
- PID `88670`: `26360805.80` (`88670-1773911466-395454`)

## Decision

- Use `PROC_PIDTASKINFO` because it was cheaper in the microbenchmark and the ranking behavior stayed close enough for this phase.

## Known Inaccuracies

- The benchmark is wall-clock based, so fixture churn and scheduler noise can move the microseconds-per-call numbers by a few percent.
- The kernel headers expose the process CPU counters but do not document the exact UI normalization used by Activity Monitor.
- Host normalization uses `host_statistics64(HOST_CPU_LOAD_INFO)` ticks, so the result is a stable comparison metric rather than a claim of exact UI parity.
- Any PID that exits between the read and the score calculation is dropped from that sample, which slightly favors longer-lived fixtures.

## Formula Notes

### `PROC_PIDTASKINFO`

- Uses `PROC_PIDTASKINFO` with `pti_total_user + pti_total_system`.
- Time is normalized against `host_statistics64(HOST_CPU_LOAD_INFO)` so the numbers are comparable across intervals.
- Benchmark loop recorded `40` successful reads and `0` misses.

### `proc_pid_rusage`

- Uses `proc_pid_rusage(..., RUSAGE_INFO_CURRENT, ...)` with `ri_user_ptime + ri_system_ptime`.
- The same host denominator was used for stability comparison, but the raw counter unit is not documented in the headers.
- Benchmark loop recorded `40` successful reads and `0` misses.

## Validation Notes

- The benchmark only uses public APIs (`proc_pidinfo`, `proc_pid_rusage`, and `host_statistics64`).
- Any PID that exits mid-sample is omitted instead of being coerced into a zero value.
- The host denominator is a comparison baseline, not a claim of exact Activity Monitor parity.
