# P1.T2 App Metadata Note

## Implemented
- `MonitorApp` now owns `WorkspaceAppMetadataCache` and keeps `NSWorkspace` observation in the app layer.
- The cache seeds itself from `NSWorkspace.shared.runningApplications` and listens for `NSWorkspace.didLaunchApplicationNotification` and `NSWorkspace.didTerminateApplicationNotification`.
- The cache stores only app metadata fields needed for Phase 1: localized name, bundle identifier, bundle URL, executable URL, and an icon token string.
- Stable-identity reconciliation happens by matching process snapshots from the sampler by PID and retaining the corresponding workspace metadata under `ProcessIdentity` once those identities are available.

## Notes
- No low-level process collection was moved into AppKit.
- `MonitorBridge`, `docs/progress`, and `docs/adr` were left untouched.
- The placeholder window now surfaces workspace metadata counts and a small name preview so the Phase 1 seam is visible in the app shell.

## Validation
- Focused app build was run against the existing `DevMonitor.xcodeproj`
- A dedicated unit test target was not added for this cluster because the workspace already had concurrent bridge edits and the change was kept scoped to `MonitorApp`
