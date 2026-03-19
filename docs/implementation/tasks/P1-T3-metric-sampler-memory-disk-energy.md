# P1.T3 Metric Sampler: Memory, Disk, Energy

Owner: Bridge / Sampling
Status: NOT_STARTED
Depends on: P1.T1
Parallel with: P1.T2, P1.T4

## Objective

Add the first useful resource metrics using a public, supportable API path.

## Scope

Sample and surface:

1. `footprintBytes`
2. `residentBytes` when available
3. `virtualBytes` when available
4. Disk read bytes
5. Disk write bytes
6. Energy when available on the running OS

## Expected Outputs

1. Metrics sampler code
2. Formatting and overflow tests
3. Sample output or fixture-based plausibility note

## Constraints

1. Normalize unavailable values to `nil`, never zero.
2. Use footprint as the primary memory number.
3. Keep per-sample allocations modest.

## Work Plan

1. Implement `rusage_info_current` collection in the bridge.
2. Map the fields into core metrics models with clear availability semantics.
3. Add formatting helpers for bytes and optional values.
4. Validate with memory and I/O hog fixtures once available.

## Validation Loop

1. Compare top memory and disk rows across consecutive samples for stability.
2. Launch memory and I/O fixtures and confirm the expected rows rise.
3. Confirm unsupported metrics remain `nil` instead of polluting totals with zeroes.

## Artifact Requirement

Metrics tests plus sample output or comparison note.

## Done When

1. Memory and I/O metrics are plausible.
2. Unsupported metrics are represented correctly.
3. The sampler is stable across consecutive reads.

## Handoff

Update `progress.txt`, then notify P1.T6 and P2.T2 owners.
