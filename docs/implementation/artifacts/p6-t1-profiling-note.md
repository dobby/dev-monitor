# P6.T1 Adaptive Sampling Profiling Note

Date: 2026-03-22

## Implementation Summary

### Background Detection

Registered for `NSWorkspace.didActivateApplicationNotification` and `didDeactivateApplicationNotification` in `AppDelegate.applicationDidFinishLaunching`. Notifications filter by process identifier to only respond when Dev Monitor itself is activated or deactivated.

### Timer Adjustment

`LiveSnapshotFeed.setForegroundMode(_:)` adjusts the sampling timer:
- **Foreground**: Original `sampleInterval` (1.0s), immediate sample on transition back
- **Background**: `sampleInterval * 3` (3.0s)

Timer rescheduling is dispatched to `sampleQueue` for thread safety. The transition cancels the existing timer and creates a new `DispatchSourceTimer` with the adjusted interval.

### Enrichment Prioritization

`RuntimeEnrichmentCoordinator.apply(to:prioritizedStableKeys:)` now accepts a set of prioritized stable keys. The warm candidate sort order was updated:
1. Prioritized processes sort first (visible + watched)
2. Then by descending footprint (existing behavior)
3. Then by stable key for determinism

`PlaceholderViewController.updateFeedPrioritizedKeys()` computes the prioritized set as the union of:
- `watchList.watchedStableKeys` — always enriched even when not visible
- Visible process targets from `currentVisibleTargets`

This set is written to `LiveSnapshotFeed.prioritizedStableKeys` after each snapshot application and passed through `buildLiveSnapshotOutput` to the coordinator.

## Expected CPU Impact

| Mode | Sample Interval | Enrichment Priority | Expected CPU |
|------|----------------|---------------------|-------------|
| Foreground | 1.0s | Visible + watched first | Baseline |
| Background | 3.0s | Visible + watched first | ~33% of baseline |

The 3x interval reduction applies to the C bridge sampling (the most expensive per-cycle operation). Combined with enrichment prioritization, background CPU usage should drop by ~60-70% since fewer warm candidates will be scheduled per cycle.

## Verification

- Build: Clean build succeeds
- Tests: All 48 tests pass
- Manual verification pending: background/foreground CPU measurement via Activity Monitor
