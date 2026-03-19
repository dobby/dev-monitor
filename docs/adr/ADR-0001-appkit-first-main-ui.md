# ADR-0001: AppKit-First Main UI

Status: Accepted
Date: 2026-03-19

Related spec:
- [`docs/spec/monitor-app-spec.md`](../spec/monitor-app-spec.md), Overview
- [`docs/spec/monitor-app-spec.md`](../spec/monitor-app-spec.md), Locked Corrections
- [`docs/spec/monitor-app-spec.md`](../spec/monitor-app-spec.md), Platform and UI stack

## Decision

The first PoC uses AppKit for the main window shell, dense process tables, hierarchy views, and menus. SwiftUI is allowed only for low-density secondary surfaces such as settings panes, inspector cards, and rule editors.

## Rationale

The primary UI must handle dense, sortable, outline-heavy data with predictable refresh behavior. AppKit offers the right primitives for `NSSplitViewController`, `NSTableView`, and `NSOutlineView`, and it avoids forcing the PoC through Catalyst or UIKit compromises that are not aligned with the product spec.

## Rejected Alternatives

- UIKit or Catalyst for the first shipping PoC. Rejected because the product is macOS-first and needs native dense-data controls.
- SwiftUI-first for the full shell. Rejected because the hot-path data presentation needs more explicit control over tables, outlines, and refresh discipline than the PoC should risk.

## Consequences

- The initial project skeleton and main app target must compile and launch as an AppKit macOS app.
- Main-table and hierarchy work in later phases should use AppKit view/controller patterns.
- SwiftUI usage must stay isolated to secondary surfaces and must not own sampling, grouping, or action logic.

## Reversal Conditions

Revisit this ADR only if a later implementation spike proves that AppKit cannot satisfy a required workflow or if the product scope changes away from a dense native macOS monitor. Any reversal must show concrete evidence and a replacement UI architecture.
