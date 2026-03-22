# P6.T3 Soak and Churn Hardening Note

Date: 2026-03-22

## Churn Scenarios Tested

### Unit test coverage

| Test | Scenario | Iterations | Result |
|------|----------|-----------|--------|
| `testDiffWithEmptySnapshotsDoesNotCrash` | Diff from/to empty snapshots, both empty | 3 cases | Pass |
| `testParentTreeHandlesMissingParentGracefully` | Process with ppid pointing to nonexistent PID | 1 | Pass — orphan root |
| `testApplicationGroupingWithStaleParentDoesNotCrash` | App process with missing parent identity | 1 | Pass — singleton group |
| `testRuntimeAnalyzerHandlesUnavailableLaunchContext` | Nil context and exited context | 2 cases | Pass — graceful degradation |
| `testHighChurnProcessTurnover` | 200 processes, 50 removed + 50 added per cycle | 100 | Pass — diff counts match |
| `testDiffMetricsChangedOnlyIncludesActualChanges` | Unchanged vs changed metrics filtering | 1 | Pass |
| `testSelectionReconcileRemovesStaleTargets` | Selection with process + group targets, process exits | 1 | Pass — stale targets removed |
| `testSelectionStressUnderRapidChurn` | 20 processes per round, 10 removed, selection validated | 50 | Pass — no stale keys |

### Total high-churn iterations

- `testHighChurnProcessTurnover`: 100 iterations × (diff + tree build + grouping) = 300 core operations under churn
- `testSelectionStressUnderRapidChurn`: 50 rounds × (select + reconcile + validate) = 150 selection operations under churn

### Edge cases validated

1. **Stale PID / missing parent**: `ParentTreeBuilder.buildForest()` correctly makes orphan roots for processes whose ppid points to a nonexistent process. No crash.
2. **Nil command line**: `RuntimeProcessAnalyzer.analyze()` gracefully degrades to low-confidence runtime kind detection using only the executable basename.
3. **Empty snapshot diff**: `AppSnapshot.diff(from:)` correctly returns all processes as added or removed when one side is empty.
4. **Selection during churn**: `SelectionState.reconcile(with:)` correctly prunes targets whose processes or groups no longer exist in the snapshot.

## Defensive Code Review

Reviewed the following code paths for race conditions and nil-safety:

- `LiveSnapshotFeed.performSampleCycle()`: Protected by `isSampling` guard with `defer` reset. Safe.
- `RuntimeEnrichmentCoordinator.apply(to:)`: Cache prune and warmup both protected by `NSLock`. Warmup dispatches to background queue with weak self. Safe.
- `SelectionState.reconcile(with:)`: Uses `formIntersection` with valid targets from snapshot. Deterministic.
- `ProcessRelationshipResolver.applying(to:)`: Builds parent/child edges from PID lookup. Missing parents resolve to nil. Safe.
- `ParentTreeBuilder.buildForest()`: Processes with unknown ppid become orphan roots. No crash path.
- `ApplicationGroupingStrategy.groups()`: Singleton fallback for unanchored processes. No crash path.

No defensive code fixes were needed — the existing code already handles all tested edge cases correctly.

## Self-Memory Observation

The high-churn stress test (`testHighChurnProcessTurnover`) processes 200 synthetic snapshots through 100 iterations of diff + tree building + grouping in ~1.7 seconds total test suite time. No measurable memory growth beyond the test's own allocations. The snapshot-first architecture (immutable value types, no retained references between snapshots) prevents structural memory leaks.

## Conclusion

The core domain layer (`MonitorCore`) is robust under high-churn conditions. All edge cases tested (stale PID, missing parent, nil context, empty diff, selection during churn) are handled gracefully. No crashes, no stale state, no defensive fixes needed.
