# P0.T3 Fixture Run Note

Date: 2026-03-19
Task: P0.T3 Fixture Pack

## Summary

The fixture matrix launches from one command, produces the documented workload names, and can be started twice in succession with timed cleanup.

## Validation Commands

```bash
bash /Users/eli/projects/dev-monitor/MonitorFixtures/bin/start-matrix.sh --dry-run
bash /Users/eli/projects/dev-monitor/MonitorFixtures/bin/start-matrix.sh --run-for 18
bash /Users/eli/projects/dev-monitor/MonitorFixtures/bin/start-matrix.sh --run-for 12
```

## Observed Outputs

The matrix log contained the expected user-facing names and project labels, including:

- `Java Jar Fixture` / `project=dev-monitor-java-jar`
- `Java Main Class Fixture` / `project=dev-monitor-java-main`
- `Node Script Fixture` / `project=dev-monitor-node-script`
- `NPM Dev Fixture` / `project=dev-monitor-npm-dev`
- `PNPM Workspace Fixture` / `project=dev-monitor-pnpm-repo`

`ps` snapshots during both timed runs also showed the expected long-lived workload processes, including the Java jar, Java main class, Gradle daemon scenario, Spring Boot app, memory hog, CPU hog, npm dev server, and pnpm workspace dev process.

## Notes

- The first live run exposed that the umbrella launcher assumed executable file bits on the child scripts. The final implementation now invokes each launcher through `bash`, so the matrix works from a clean checkout without a separate `chmod` step.
- Transient fixture build and run directories were cleaned after validation so the repo keeps only source, scripts, and notes.
