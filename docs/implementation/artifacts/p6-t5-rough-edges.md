# Phase 6 Known Rough Edges and Limitations

Date: 2026-03-22

## UI / UX

1. **No persistent watch list storage**: Watch list lives in memory only. Restarting the app clears watched processes. Could persist to UserDefaults or a JSON file.

2. **No visual watch indicator in process list**: Watched processes show "Watch/Unwatch" toggle in inspector but have no badge or icon in the process list rows themselves.

3. **Diff summary is text-only**: The snapshot diff view in the inspector is a plain text field. A richer view with colored add/remove indicators would be more informative.

4. **No toolbar or menu for diagnostics export**: Export is available via CLI flag (`--export-diagnostics`) and programmatically, but there is no File menu item or toolbar button for interactive export.

5. **Sidebar doesn't visually update during programmatic mode switch**: The `setMode()` method updates the process list but doesn't highlight the corresponding sidebar item.

## Performance

6. **No process list virtualization**: All processes are rendered as NSOutlineView rows. With 500+ processes, scrolling performance may degrade. NSOutlineView handles this reasonably well but a virtual list would be better for extreme counts.

7. **Background sampling still enumerates all PIDs**: The 3x interval reduction helps, but the C bridge still walks all PIDs each cycle. A more aggressive optimization would skip sampling entirely when backgrounded and rely on the last snapshot.

## Architecture

8. **Single-file MonitorCore**: `MonitorCore.swift` is ~4200 lines. Should be split into focused files (snapshot, diff, rules, diagnostics, etc.) for maintainability.

9. **Single-file PlaceholderViewController**: ~3500+ lines covering the entire UI. Should be decomposed into focused view controllers.

10. **No undo for manual actions**: Terminate/kill actions are irreversible. The audit log records them but there's no way to undo.

11. **No snapshot persistence**: Snapshot history is in-memory only (ring buffer of 60). Crash or restart loses all history.

## Testing

12. **No UI tests**: All tests are unit tests against domain models. No XCUITest coverage for the actual UI interactions.

13. **No integration test for diagnostics export file contents**: The test verifies files exist but doesn't validate JSON schema correctness.
