# Phase 6 PoC Acceptance Demo Checklist

Date: 2026-03-22

## Prerequisites
- [ ] Fixture matrix running (Node, Java/Gradle, Python scripts)
- [ ] Dev Monitor launched

## Acceptance Criteria

### 1. Live Process List
- [ ] Flat list shows live processes updating in real-time
- [ ] Search filters by process name
- [ ] Sort by name, PID, CPU, memory works

### 2. Parent Tree View
- [ ] Switch to Parent Tree mode via sidebar
- [ ] Parent-child relationships visible with expand/collapse
- [ ] Inclusive metrics aggregate correctly up the tree

### 3. Application Groups
- [ ] Switch to Application Groups mode
- [ ] Browser helpers grouped under their parent application
- [ ] Singleton groups for unanchored processes

### 4. Runtime Groups
- [ ] Switch to Runtime Groups mode
- [ ] Java fixture shows Gradle/Spring Boot display name
- [ ] Node fixture shows package.json project name
- [ ] Python fixture shows script name

### 5. Multi-Select
- [ ] Select 3+ processes (Cmd+Click or Shift+Click)
- [ ] Totals bar shows aggregated CPU, memory, process count
- [ ] Inspector shows "N Items Selected" with combined metrics

### 6. Manual Action
- [ ] Select a fixture process
- [ ] Click Terminate in inspector
- [ ] Confirmation dialog appears with action preview
- [ ] After confirming, audit log records the action

### 7. Kill Rules
- [ ] Open Rules window
- [ ] Create a dry-run rule matching a fixture name
- [ ] Verify rule preview shows matching processes

### 8. Watch List
- [ ] Select a fixture process
- [ ] Click "Watch" in inspector
- [ ] Button toggles to "Unwatch"
- [ ] Watch state persists across snapshot refreshes

### 9. Snapshot Diff
- [ ] With no selection, inspector shows "Snapshot Diff" field
- [ ] Kill a fixture process, restart it
- [ ] Diff shows +1 new, -1 exited (or similar)
- [ ] Top footprint growth shows processes with increasing memory

### 10. Diagnostics Export
- [ ] Select a process
- [ ] Trigger export (via `--export-diagnostics` flag or UI button)
- [ ] Verify directory contains: snapshot.json, rules.json, audit-log.json, watch-list.json, environment.json

### 11. Background Adaptive Sampling
- [ ] Switch to another application
- [ ] Verify CPU usage of Dev Monitor drops (check Activity Monitor)
- [ ] Switch back to Dev Monitor
- [ ] Verify immediate UI refresh and sampling resumes at 1s interval

### 12. Stability Soak (5 minutes)
- [ ] Leave app running for 5 minutes
- [ ] Rapidly switch between all 4 view modes
- [ ] Search, select, deselect during refreshes
- [ ] Toggle watch on/off during refreshes
- [ ] No crashes, no stale state, no UI freezes

## Result

- [ ] All 12 criteria pass
- [ ] All unit tests pass (`xcodebuild test`)
