# Dev Monitor

Dev Monitor is a native macOS process monitor built for developer machines. It focuses on the cases where Activity Monitor is usually too generic: unstable process churn, Java and Node workloads with poor default names, grouped ownership views, trustworthy selection totals, and safe reusable process rules.

The project is AppKit-first, unsandboxed for the PoC, and uses public APIs only. The UI is backed by a staged snapshot pipeline, with raw process facts collected separately from naming, grouping, rule evaluation, and action planning.

## Current Status

Phases 0 through 5 are implemented.

Available in the current build:

- Live process inventory with stable identity (`pid + startTime`)
- Flat, Parent Tree, Applications, and Runtime Groups views
- Search, sort, multi-selection totals, and a detailed inspector
- Java and Node naming heuristics aimed at developer workflows
- Safe manual actions and reusable kill rules with dry-run preview
- Centralized audit logging plus memory-pressure and thermal trigger wiring

Phase 6 hardening work is still pending.

## Repository Layout

- `Sources/MonitorApp`: AppKit shell, controllers, process views, rules UI
- `Sources/MonitorCore`: snapshot models, grouping, naming, rule engine, action planning
- `Sources/MonitorBridge`: public-process API bridge and sampling code
- `Sources/MonitorFixtures`: fixture workloads and specimen generators
- `Tests/MonitorTests`: unit and integration-style coverage
- `docs/spec`: product specification
- `docs/implementation`: task graph, progress board, and implementation artifacts

## Requirements

- macOS 14.0+
- Xcode with the macOS 14 SDK

## Build And Run

Open the project in Xcode:

```bash
open DevMonitor.xcodeproj
```

Or build and test from the command line:

```bash
xcodebuild test -project DevMonitor.xcodeproj -scheme DevMonitor -destination 'platform=macOS'
```

The main app target is `MonitorApp`.

## Notes

- This PoC is intentionally unsandboxed because the first version prioritizes visibility and public-API feasibility over distribution constraints.
- Actions are routed through a central action layer; UI callbacks do not signal processes directly.
- The repository includes implementation artifacts under `docs/implementation/artifacts` to make each phase reviewable.
