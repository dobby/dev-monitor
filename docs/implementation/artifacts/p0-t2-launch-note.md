# P0.T2 Launch Note

Date: 2026-03-19
Task: P0.T2 Repo And Module Skeleton

## Summary

The phase 0 skeleton builds as a single Xcode project and the placeholder AppKit app launches successfully.

## Validation Commands

```bash
xcodebuild -project /Users/eli/projects/dev-monitor/DevMonitor.xcodeproj -scheme DevMonitor -configuration Debug build
xcodebuild -project /Users/eli/projects/dev-monitor/DevMonitor.xcodeproj -target MonitorTests -configuration Debug build
xcodebuild -project /Users/eli/projects/dev-monitor/DevMonitor.xcodeproj -scheme DevMonitor -destination 'platform=macOS,arch=arm64' test
```

## Launch Check

- Built app bundle:
  `/Users/eli/Library/Developer/Xcode/DerivedData/DevMonitor-gchchsqpfpdtwngqboucyvnibyof/Build/Products/Debug/MonitorApp.app`
- Direct binary launch check:
  `/Users/eli/Library/Developer/Xcode/DerivedData/DevMonitor-gchchsqpfpdtwngqboucyvnibyof/Build/Products/Debug/MonitorApp.app/Contents/MacOS/MonitorApp`
- Observed process:
  `APP_PID=66219`
- The process stayed alive long enough for inspection and exited cleanly after termination.

## Result

- `MonitorApp`, `MonitorCore`, `MonitorBridge`, `MonitorFixtures`, and `MonitorTests` all build successfully.
- The placeholder AppKit window path is wired through the built app instead of only compiling as dead code.
- The test bundle executes 3 tests with 0 failures.
