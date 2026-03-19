# ADR-0002: Unsandboxed PoC Distribution

Status: Accepted
Date: 2026-03-19

Related spec:
- [`docs/spec/monitor-app-spec.md`](../spec/monitor-app-spec.md), Locked Corrections
- [`docs/spec/monitor-app-spec.md`](../spec/monitor-app-spec.md), Non-Goals For The PoC
- [`docs/spec/monitor-app-spec.md`](../spec/monitor-app-spec.md), Distribution

## Decision

The first PoC is built and validated as an unsandboxed macOS app. Sandbox support is explicitly deferred.

## Rationale

The PoC is intended to validate usefulness and feasibility on a noisy developer machine. Sandboxing introduces visibility and action constraints that would change the architecture before the team has evidence about which gaps matter. Running unsandboxed keeps the first build aligned with the spec and lowers the risk of solving the wrong constraint too early.

## Rejected Alternatives

- App Sandbox in the first PoC. Rejected because it changes the sampling and action surface before missing capabilities are proven.
- Designing the first PoC around future sandbox compatibility. Rejected because it adds constraints and indirection without evidence that the first release needs them.

## Consequences

- Phase 0 and Phase 1 work may assume unsandboxed access to the public process APIs described in the spec.
- Later tasks must not quietly shape interfaces around sandbox limitations unless a new ADR approves that change.
- Distribution notes should describe the PoC as an unsandboxed Developer ID app rather than a Mac App Store path.

## Reversal Conditions

Revisit this ADR only if the team commits to a sandboxed distribution path or if PoC findings show that the needed process visibility and safe actions are achievable under sandbox constraints without losing core workflows.
