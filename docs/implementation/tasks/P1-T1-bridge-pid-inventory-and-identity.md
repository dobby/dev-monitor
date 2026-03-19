# P1.T1 Bridge: PID Inventory And Identity

Owner: Bridge / Sampling
Status: NOT_STARTED
Depends on: P0.T1, P0.T2
Parallel with: P1.T2, P1.T4, P1.T5

## Objective

Build the raw public-process backbone and stable identity model that every later feature depends on.

## Scope

Expose Swift-friendly bridge APIs that capture at least:

1. `pid`
2. `ppid`
3. `uid`
4. Executable path
5. Basename
6. Start time

## Expected Outputs

1. Thin C or Objective-C wrapper around public process APIs
2. Swift-facing POD structs or equivalent bridge-safe models
3. Regression test for PID reuse
4. CLI or debug dump of current processes

## Constraints

1. Use public APIs only.
2. Handle process-exit races gracefully.
3. Keep the bridge surface narrow and explicit.

## Work Plan

1. Implement PID enumeration and per-process fact collection in `MonitorBridge`.
2. Convert the low-level data into bridge-safe structs and result codes.
3. Build stable identity as `pid + startTime`.
4. Add a test that proves stale PID reuse does not collapse two different processes.

## Validation Loop

1. Dump current processes repeatedly while launching and stopping short-lived test processes.
2. Confirm there are no crashes when a process exits during sampling.
3. Confirm the identity model distinguishes PID reuse cases.
4. If the bridge leaks too many low-level details into Swift, refactor the boundary before continuing.

## Artifact Requirement

A CLI dump sample plus the PID reuse regression test.

## Done When

1. The bridge enumerates live PIDs reliably.
2. Stable identity is implemented and tested.
3. Churn does not crash the collector.

## Handoff

Update `progress.txt`, then notify P1.T3, P1.T4, P1.T5, and P1.T6 owners.
