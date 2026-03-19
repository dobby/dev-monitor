# P1.T2 App Metadata Merge

Owner: Bridge / Sampling or AppKit UI
Status: NOT_STARTED
Depends on: P0.T2
Parallel with: P1.T1, P1.T4, P1.T5

## Objective

Merge app lifecycle and presentation metadata into raw process rows without polluting the hot sampling path.

## Scope

Build a metadata cache keyed by stable process identity that can expose:

1. Localized app name
2. Bundle identifier
3. Bundle path or URL
4. Icon token or lazy-loading handle
5. Optional activation-style metadata if useful later

## Expected Outputs

1. Metadata cache implementation
2. Lifecycle observation for launch and terminate notifications
3. Merge logic that enriches process rows

## Constraints

1. Do not resolve icons in the hot loop.
2. Do not key long-lived metadata on PID alone.
3. Keep merge behavior deterministic when app metadata is missing.

## Work Plan

1. Observe `NSWorkspace.runningApplications` and related notifications.
2. Build a stable-identity or best-available temporary cache entry model.
3. Merge metadata into process presentation fields after raw facts are collected.
4. Add tests or a debug view showing GUI apps display better names than raw executables.

## Validation Loop

1. Launch and quit GUI apps while process sampling runs.
2. Confirm the cache updates without UI-thread blocking.
3. Confirm ugly helper executable names are improved only when metadata confidence is justified.

## Artifact Requirement

A test, screenshot, or markdown note proving GUI app metadata merges correctly.

## Done When

1. GUI apps show app-level metadata.
2. The metadata cache stays coherent across launches and exits.
3. Icon loading is deferred out of the hot path.

## Handoff

Update `progress.txt`, then notify P1.T6 and P3.T2 owners.
