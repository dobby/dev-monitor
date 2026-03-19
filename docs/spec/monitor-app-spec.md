# Dev Monitor Specification

Status: Draft for implementation
Last updated: 2026-03-19

## 1. Overview

Dev Monitor is a native macOS process monitor built for developer workflows. It must be more useful than Activity Monitor for high-churn developer machines by showing meaningful process ownership, strong Java and Node naming, selected-group totals, safe reusable kill rules, and diagnostic snapshot diffs.

The app is AppKit-first. SwiftUI may be used for low-density secondary surfaces such as settings panes, inspector cards, and rule editors, but the main process list and hierarchy views must use AppKit controls designed for dense, sortable, outline-heavy data.

## 2. Locked Corrections

These corrections are part of the spec and are not optional implementation details.

1. Parent PID is not the primary grouping model. The product is built on raw process facts first, then multiple grouping strategies are layered on top.
2. The first shipping PoC is a native macOS AppKit app, not a UIKit or Catalyst app.
3. The first PoC is unsandboxed and helper-free.
4. The first PoC uses public APIs only and does not scrape Activity Monitor or depend on private system-monitoring APIs.
5. `task_for_pid` is not a v1 foundation because SIP and entitlement constraints make it unsuitable for a general shipping path.
6. Memory footprint is the primary memory metric; resident memory is secondary diagnostic context.
7. Actions must be routed through a central action layer. UI callbacks never signal processes directly.

## 3. Goals

1. Show a live process inventory with stable identity under heavy process churn.
2. Present four usable views: flat list, parent tree, application groups, and runtime groups.
3. Make Java and Node workloads display developer-meaningful names instead of raw runtime binaries.
4. Support multi-selection totals for footprint, resident memory, and CPU.
5. Support safe manual actions and reusable kill rules with dry-run previews and audit trails.
6. Provide diagnostics that help users and developers explain why a process appears, how it is grouped, and what changed over time.
7. Stay responsive on noisy developer desktops with adaptive sampling and bounded history.

## 4. Non-Goals For The PoC

1. Browser tab-level visibility.
2. Privileged cross-user introspection.
3. App Sandbox support.
4. Private API parity with Activity Monitor.
5. Arbitrary shell-command execution as a product feature.
6. A privileged helper before missing visibility or action gaps are proven with evidence.

## 5. Target Users And Core Workflows

### Primary users

1. Developers running browsers, IDEs, local servers, JVMs, Node-based tools, Electron apps, databases, and build daemons on the same machine.
2. Power users diagnosing memory growth, runaway CPU, noisy disk I/O, or process-family sprawl.

### Core workflows

1. Find the process or group consuming the most memory, CPU, or I/O.
2. Understand which helpers belong to a browser, IDE, Electron app, or runtime-driven project.
3. Select several rows or a group and view trustworthy totals.
4. Inspect a process to see path, bundle metadata, ancestry, command line, and naming confidence.
5. Dry-run a rule before enabling it.
6. Take a snapshot, compare it to a later snapshot, and identify growth or churn.

## 6. Product Decisions

### 6.1 Distribution

The recommended v1 distribution is an unsandboxed Developer ID app with no helper. If the team later insists on sandboxing, the exact required metrics and actions must be revalidated under sandbox constraints before architecture changes are approved.

### 6.2 Platform and UI stack

1. Use AppKit for the main window shell, process table, hierarchy views, and menus.
2. Use `NSSplitViewController` for the three-pane layout.
3. Use `NSTableView` for dense flat lists and `NSOutlineView` for hierarchical modes.
4. Use controller-driven AppKit architecture. View code must not own sampling, grouping, or action logic.

### 6.3 Public API stack

Use public APIs first:

1. `NSWorkspace.runningApplications`, launch notifications, terminate notifications, and KVO-compatible metadata for application lifecycle and app metadata.
2. `libproc` and `proc_pidinfo`-style public process APIs for PID enumeration and process facts.
3. `rusage_info_current` for memory, I/O, and energy metrics where available.
4. Mach host APIs such as `host_processor_info` and `host_statistics64` for machine-wide CPU context.
5. `DispatchSourceProcess`, memory-pressure dispatch sources, and thermal notifications after the core monitor is stable.

### 6.4 Optional future helper

If a helper becomes necessary after the PoC, macOS 13+ should use `SMAppService` for helper registration and management. Older systems may require `SMJobBless` patterns. Helper work is explicitly out of scope for the first PoC.

## 7. Repository And Module Shape

### PoC targets

1. `MonitorApp`
   Native macOS GUI target. AppKit-first shell and interaction layer.
2. `MonitorCore`
   Pure Swift domain layer for snapshots, grouping, naming, rules, diffing, selection totals, and action planning.
3. `MonitorBridge`
   Thin C or Objective-C shim around public low-level APIs such as `libproc`, Mach host APIs, and BSD signal APIs.
4. `MonitorFixtures`
   Fixture launchers, corpus builders, and repeatable sample workloads.
5. `MonitorTests`
   Unit, snapshot, regression, and integration-style test target.

### Reserved post-PoC targets

1. `MonitorXPCProtocol`
   Shared protocol layer for a future helper if helper work is approved.
2. `MonitorHelper`
   Optional privileged helper for post-PoC needs only.

## 8. Core Design Rules

1. Snapshots are immutable once published.
2. Stable process identity is `pid + startTime`.
3. Raw process facts are collected separately from naming and grouping.
4. Group rows expose inclusive totals. Exclusive root totals are optional inspector detail.
5. Every inferred name carries a confidence level.
6. Unavailable metrics are represented as `nil`, never coerced to zero.
7. Every destructive action leaves an inspectable audit trail.
8. Expensive enrichments must stay off the hot sampling path.
9. Blocked work must produce an ADR or issue note instead of silently changing architecture.

## 9. Core Runtime Model

### `ProcessIdentity`

- `pid`
- `startTime`
- `uid`
- `ppid`
- `pgid`
- `sessionId`
- `executablePath`
- `basename`
- `bundleIdentifier?`

### `ProcessMetrics`

- `cpuPercent`
- `cpuUserTime`
- `cpuSystemTime`
- `footprintBytes`
- `residentBytes?`
- `virtualBytes?`
- `diskReadBytes?`
- `diskWriteBytes?`
- `energyNanojoules?`
- `threadCount?`
- `fdCount?`

### `ProcessPresentation`

- `displayName`
- `subtitle?`
- `runtimeKind`
- `namingConfidence`
- `projectName?`
- `iconToken?`
- `groupHints`

### `ProcessSnapshot`

- `identity`
- `metrics`
- `presentation`
- `parent`
- `children`
- `tags`

### `GroupSnapshot`

- `groupId`
- `groupKind`
- `displayName`
- `memberIdentities`
- `inclusiveMetrics`
- `exclusiveMetrics?`
- `rootIdentity?`

### `KillRule`

- `id`
- `enabled`
- `matcher`
- `action`
- `safeguards`
- `trigger`

### `AppSnapshot`

- `timestamp`
- `processesByStableKey`
- `groups`
- `systemMetrics`

## 10. Data Collection Pipeline

The sampling system must be built as a staged pipeline rather than one large, stateful function.

### Stage A: app metadata stream

1. Seed GUI app metadata from `NSWorkspace.runningApplications`.
2. Subscribe to application launch and terminate notifications.
3. Cache localized app name, bundle identifier, bundle URL, executable URL, and icon load tokens.
4. Do not resolve icons on the hot sampling path.

### Stage B: raw PID inventory

1. Enumerate PIDs with public `libproc` APIs.
2. Derive parent-child edges from public process information.
3. Capture stable identity inputs and race-safe process facts.
4. Gracefully handle processes that disappear during sampling.

### Stage C: system denominator

1. Sample host CPU counters using public Mach host APIs.
2. Use the machine-wide counters as the denominator for process CPU percentages.
3. Record any known inaccuracies in the CPU ADR rather than hiding them.

### Stage D: event stream

1. Add `DispatchSourceProcess` only for watched or selected PIDs.
2. Add memory-pressure dispatch sources for low-memory triggers.
3. Add thermal-state observation after core monitoring is stable.

### Stage E: adaptive sampling

1. Fast cadence for visible rows and watched items.
2. Slower cadence for collapsed or background content.
3. Back off enrichment work when the app is not frontmost.

## 11. Metrics

### Memory

1. `footprintBytes` is the primary memory metric and default sort column.
2. `residentBytes` is a secondary diagnostic metric.
3. `virtualBytes` is optional advanced context.

### CPU

1. CPU is delta-based over a fixed interval.
2. Use cumulative time counters sampled repeatedly rather than claiming an exact instantaneous truth.
3. Apply light smoothing so the UI remains readable.
4. If visible totals do not reconcile with host totals, the UI may expose an `Unknown / restricted` bucket instead of pretending the math is exact.

### Disk I/O

1. Show read and write byte totals where available.
2. Sortable disk metrics are a first-class v1 feature because they help identify build storms, sync loops, and noisy helpers.

### Energy

1. Expose energy as an optional advanced column where the OS supports it.
2. Hide energy by default in the PoC UI.

## 12. Views

Ship four top-level data views.

1. Flat process list
   Best for sorting, searching, and bulk selection.
2. Parent tree
   Literal process ancestry derived from public process facts.
3. Application groups
   App-family ownership based on bundle metadata and helper relationships.
4. Runtime groups
   Developer-centric grouping for JVM, Node, Python, and similar runtime-launched workloads.

## 13. Grouping Engine

Grouping is a pluggable strategy system ordered by confidence and intent.

### Strategy precedence

1. Explicit user rule
2. Application bundle group
3. Runtime-specific group
4. Parent tree
5. Singleton fallback

### Grouping requirements

1. Parent tree remains simple and deterministic.
2. Application grouping must prioritize low false-merge rates over aggressive collapsing.
3. Runtime grouping may use executable path, command-line hints, and project-root inference.
4. Group rows must use inclusive totals without double counting.

## 14. Naming Strategy

### Confidence levels

1. `exact`
2. `inferred`
3. `weak`
4. `unknown`

### App-backed processes

1. Use `NSRunningApplication.localizedName` first.
2. Fall back to bundle name.
3. Fall back to executable basename.

### Java naming pipeline

1. Detect `-jar` launches and display the jar basename.
2. Detect main-class launches and display the final class segment when helpful.
3. Detect Gradle daemon patterns and label them explicitly.
4. Detect Spring Boot launch styles and show jar or project identity.
5. Fall back to project or folder name when command lines are generic.
6. Preserve confidence per inference.

### Node naming pipeline

1. Detect the first non-runtime script path.
2. Detect wrapper tools such as `npm run`, `pnpm`, `yarn`, `tsx`, `ts-node`, `nodemon`, `vite`, `next`, and similar launchers.
3. Prefer repo or task context over the raw `node` binary name.
4. Treat Electron helpers as app-family processes, not plain Node jobs.

## 15. Selection Totals And Metrics Semantics

1. Multi-selection must support selected footprint sum, selected resident sum, and selected CPU sum.
2. Totals must be derived from the underlying snapshot model, not from visible rows only.
3. Group rows default to inclusive totals.
4. Inspector may expose exclusive metrics for root processes or groups when useful.

## 16. Action Engine

### Supported actions

1. Quit application
2. Force quit application
3. Terminate process
4. Kill process tree
5. Send `SIGTERM`
6. Send `SIGKILL`
7. Kill a process group for disposable CLI families where the policy explicitly allows it

### Action ladder

For GUI apps:

1. `terminate()`
2. Grace window
3. `forceTerminate()`
4. Final fallback to `SIGKILL` only if policy allows it

For CLI tools:

1. `SIGTERM`
2. Grace window
3. `SIGKILL`

For trees:

1. Collect descendants first.
2. Kill leaves before roots in PID-by-PID mode.
3. Only use PGID-wide actions when the target family is clearly disposable and user-created.

### Safeguards

1. Internal denylist for system-critical targets.
2. Dry-run preview before enabling rules.
3. Per-rule cooldown.
4. Foreground-app protection.
5. Audit log with timestamp, reason, target identity, action, and result.
6. Future-only safeguards such as active media detection remain out of v1 scope.

## 17. Rule Engine

### Matchers

1. Exact name
2. Regex name
3. Bundle identifier
4. Executable path contains
5. Command line contains or regex
6. Runtime kind
7. User ID
8. Parent or ancestor name
9. Minimum footprint
10. Minimum idle duration
11. Hidden-only
12. Not recently launched

### Actions

1. Notify only
2. Quit
3. Force quit
4. Kill tree
5. Kill PGID
6. Tag only

### Triggers

1. Manual run
2. App launch
3. Memory pressure warning
4. Memory pressure critical
5. Thermal serious
6. Thermal critical
7. Login

The PoC must default to conservative behavior. Automatic destructive triggers are opt-in and never enabled by default.

## 18. Diagnostics And Power Features

1. Snapshot diff showing new processes, exited processes, biggest footprint growth, biggest CPU growth, and biggest I/O growth.
2. Watch list with bounded sample history.
3. Recent launches feed based on the app lifecycle stream.
4. Growth mode sorted by delta footprint rather than current footprint.
5. Project view based on inferred repo root for runtime-driven workloads.
6. Noise filters for system processes, daemons, helpers, and low-signal rows.
7. Optional advanced socket and file-descriptor inspection later, outside the hot path.

## 19. UI Structure

### Left sidebar

1. Processes
2. Parent Tree
3. App Groups
4. Runtime Groups
5. Watch List
6. Rules
7. Snapshots

### Center list / outline

Suggested columns:

1. Icon
2. Display name
3. Runtime label
4. PID
5. Parent
6. CPU
7. Footprint
8. Resident
9. Disk read
10. Disk write
11. Energy
12. User
13. Launch time

### Right inspector

1. Executable path
2. Bundle information
3. Command line
4. Ancestry
5. Children
6. Recent samples
7. Matched rules
8. Available actions

### Row badges

Use compact badges such as `JAVA`, `NODE`, `GRADLE`, `SPRING`, `HELPER`, `SYSTEM`, and `RULED` to keep dense tables readable.

## 20. Performance Rules

1. Never resolve icons in the hot sampling loop.
2. Cache app metadata by stable identity.
3. Cache parsed command lines and only reparse when start time changes.
4. Keep low-level collection work inside `MonitorBridge`.
5. Publish immutable snapshots to the UI.
6. Diff snapshots off the main thread.
7. Use separate cadences for visible rows, watched rows, and background rows.
8. Attach `DispatchSourceProcess` only to watched processes, not every PID.
9. Keep bounded retained history.

## 21. Test Matrix

### Java workloads

1. Gradle daemon
2. Gradle wrapper
3. Spring Boot fat jar
4. Spring Boot exploded classpath
5. Maven app
6. IntelliJ

### Node workloads

1. Plain `node`
2. `npm run dev`
3. `pnpm`
4. `yarn`
5. `tsx`
6. `ts-node`
7. `vite`
8. `next`
9. Electron

### Desktop app families

1. Chrome
2. Safari
3. Firefox
4. Arc
5. Slack
6. VS Code
7. Docker Desktop

### Services and edge cases

1. Postgres
2. Redis
3. Local web servers
4. Launch agents
5. Launch daemons
6. PID reuse
7. Zombie exit race
8. Inaccessible command line
9. Missing helper
10. Rule overmatch
11. Group member reparenting

## 22. Phase Acceptance Requirements

The implementation plan defines the execution order, but the PoC is only acceptable if it reaches these end-state capabilities:

1. Live process list with stable identity.
2. Parent tree mode.
3. App group mode.
4. Runtime group mode.
5. Java naming good enough for Gradle and Spring Boot.
6. Node naming good enough for direct runtime and package-manager launches.
7. Multi-select totals for footprint and CPU.
8. Safe manual terminate and quit actions.
9. Dry-run rule engine with audit log.
10. Snapshot diff and watch list.
11. Stability through a noisy desktop session.

## 23. Main Trap To Avoid

Do not build a clever UI on top of weak raw process facts. The order of importance is:

1. Stable identity model
2. Snapshot model
3. Process fact collection
4. Naming corpus
5. Grouping correctness
6. UI polish

If the first four are weak, the rest of the app becomes a polished source of wrong answers.
