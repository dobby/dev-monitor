# ADR-0003: Public APIs Only

Status: Accepted
Date: 2026-03-19

Related spec:
- [`docs/spec/monitor-app-spec.md`](../spec/monitor-app-spec.md), Locked Corrections
- [`docs/spec/monitor-app-spec.md`](../spec/monitor-app-spec.md), Public API stack

## Decision

The PoC uses public macOS APIs only. It must not scrape Activity Monitor, rely on private system-monitoring APIs, or treat `task_for_pid` as the default foundation.

## Rationale

The product goal is a shippable developer-focused monitor, not a lab-only system inspector. Public APIs give the project a stable path for collection, naming, and actions while keeping the implementation explainable and testable. Using private APIs or scraping another app would undermine that goal and make future validation misleading.

## Rejected Alternatives

- Private API parity with Activity Monitor. Rejected because the spec explicitly excludes it from the PoC.
- Activity Monitor scraping or reverse engineering. Rejected because the PoC must produce its own observable model.
- Building around `task_for_pid`. Rejected because SIP and entitlement constraints make it unreliable as a general shipping foundation.

## Consequences

- `MonitorBridge` must stay constrained to public interfaces such as `NSWorkspace`, `libproc`, public `proc_pidinfo` data, `rusage_info_current`, and Mach host APIs.
- Any gap discovered in the public stack must be recorded as evidence, not hidden behind speculative unsupported code.
- Evaluation steps may use Activity Monitor only as a sanity reference, never as a parity contract.

## Reversal Conditions

Revisit this ADR only if a new product requirement explicitly accepts a non-shipping research path or if Apple exposes new public APIs that meaningfully change the implementation choices.
