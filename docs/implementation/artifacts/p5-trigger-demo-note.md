# Phase 5 Trigger Demo

- Trigger: `Memory Pressure Critical`
- Default rule safeguards: dry-run on, confirmation on, foreground protection on, cooldown 30 seconds.
- Conservative behavior: trigger handling always executed with `allowExecution = false`, so matching rules become planned audit entries rather than live kills.
- Evidence: `p5-audit-sample.json` includes planned trigger outcomes alongside manual fixture checks.