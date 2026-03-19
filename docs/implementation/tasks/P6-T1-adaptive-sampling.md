# P6.T1 Adaptive Sampling

Owner: Performance / Stability
Status: NOT_STARTED
Depends on: P2.T5, P3.T4, P5.T5
Parallel with: P6.T2, P6.T3

## Objective

Reduce wasted work and keep the app responsive under high process counts by sampling based on visibility and importance.

## Scope

Split sampling tiers into:

1. Visible rows
2. Pinned or watched rows
3. Background rows

## Expected Outputs

1. Adaptive refresh policy
2. Tiered sampling implementation
3. Profiling note showing responsiveness improvement

## Constraints

1. Keep offscreen or collapsed content on a slower cadence.
2. Pause or reduce enrichments when the app is not frontmost.
3. Avoid starving watched items of updates.

## Work Plan

1. Define visibility and importance signals from the UI layer.
2. Add tier-aware scheduling to the sampler.
3. Measure CPU cost and UI responsiveness before and after the change.
4. Document any tradeoffs introduced by slower background refresh.

## Validation Loop

1. Profile the app with a large live process set.
2. Compare UI responsiveness before and after adaptive scheduling.
3. Verify watched rows remain fresh while background work backs off.

## Artifact Requirement

A profiling note with before-and-after metrics.

## Done When

1. The UI stays responsive under larger process counts.
2. Sampling cost drops for offscreen or low-priority content.
3. Watched and visible items still update acceptably.

## Handoff

Update `progress.txt`, then attach the profiling note to the Phase 6 checkpoint.
