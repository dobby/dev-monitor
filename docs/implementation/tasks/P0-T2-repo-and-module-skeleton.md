# P0.T2 Repo And Module Skeleton

Owner: Planner / Integrator or AppKit UI
Status: NOT_STARTED
Depends on: none
Parallel with: P0.T1, P0.T3

## Objective

Create the initial project structure so UI, core, and bridge work can begin independently without merge chaos.

## Scope

1. Create the Xcode project or workspace.
2. Create PoC targets: `MonitorApp`, `MonitorCore`, `MonitorBridge`, `MonitorFixtures`, and `MonitorTests`.
3. Define initial top-level protocols:
   - `ProcessSampler`
   - `SnapshotBuilder`
   - `GroupingStrategy`
   - `NamingStrategy`
   - `ActionExecutor`
4. Add mock implementations so the UI can compile before the real bridge exists.

## Expected Outputs

1. Buildable project structure
2. Empty or mock-backed module entry points
3. Placeholder app window
4. Protocol definitions in `MonitorCore`

## Constraints

1. Keep module boundaries clean from the start.
2. Do not pull low-level APIs directly into the UI target.
3. Do not add helper or XPC targets in the PoC skeleton.

## Work Plan

1. Create source and test folders that map cleanly to the planned targets.
2. Wire the project so `MonitorApp` depends on `MonitorCore` and `MonitorBridge` through stable interfaces.
3. Add mock sampler and snapshot data so the app can launch without real process access.
4. Create a simple placeholder window proving the shell target builds and runs.

## Validation Loop

1. Build each target independently.
2. Launch the app and confirm the placeholder window appears.
3. Confirm `MonitorCore` can compile without importing AppKit or low-level C APIs.
4. Confirm `MonitorBridge` can compile with a stub implementation even before real sampling lands.

## Artifact Requirement

A placeholder-window screenshot or short markdown launch note.

## Done When

1. The project builds.
2. The app launches.
3. The core and bridge modules compile independently.
4. Other agents can start against stable folder and target boundaries.

## Handoff

Update `progress.txt`, then inform P1.T1, P1.T2, and P2.T1 owners that the skeleton is ready.
