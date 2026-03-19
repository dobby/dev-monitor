# Monitor Fixtures

This directory holds the phase 0 workload pack used for naming, grouping, and action-safety validation.

## Prerequisites

- `java`, `javac`, `jar`, and `jps`
- `gradle`
- `node`
- `npm`
- `pnpm`
- `ruby`

The Java and Gradle fixtures will build on first launch. The Node and Ruby fixtures are self-contained.

## Start The Matrix

```bash
bash /Users/eli/projects/dev-monitor/MonitorFixtures/bin/start-matrix.sh
```

Use `--run-for <seconds>` for a timed launch during validation:

```bash
bash /Users/eli/projects/dev-monitor/MonitorFixtures/bin/start-matrix.sh --run-for 20
```

Use `--dry-run` to print the launch commands without starting anything:

```bash
bash /Users/eli/projects/dev-monitor/MonitorFixtures/bin/start-matrix.sh --dry-run
```

## Fixture Expectations

| Fixture | Project / Repo Name | Expected Human-Readable Name | Grouping Expectation |
| --- | --- | --- | --- |
| Java `-jar` | `dev-monitor-java-jar` | `Java Jar Fixture` | Group as Java with a jar-style launch context. |
| Java main class | `dev-monitor-java-main` | `Java Main Class Fixture` | Group as Java with a direct main-class launch context. |
| Gradle daemon scenario | `dev-monitor-gradle-daemon` | `Gradle Daemon Fixture` | Group as Java/Gradle, with the daemon as the primary long-lived runtime. |
| Spring Boot app | `dev-monitor-spring-boot` | `Spring Boot Fixture` | Group as a Spring Boot Java app, distinct from the daemon-only scenario. |
| Node script | `dev-monitor-node-script` | `Node Script Fixture` | Group as Node with a direct script launch context. |
| `npm run dev` | `dev-monitor-npm-dev` | `NPM Dev Fixture` | Group as Node with an npm project root and `dev` script context. |
| `pnpm` repo scenario | `dev-monitor-pnpm-repo` | `PNPM Workspace Fixture` | Group as a Node workspace/repo rooted under `pnpm`. |
| Memory hog CLI | `dev-monitor-memory-hog` | `Memory Hog Fixture` | Group as a standalone CLI and show it as a high-footprint process. |
| CPU hog CLI | `dev-monitor-cpu-hog` | `CPU Hog Fixture` | Group as a standalone CLI and show it as a high-CPU process. |

## Notes For Later Phases

- The Java fixtures are intended to exercise `jar` versus direct main-class naming.
- The Gradle daemon fixture is intentionally separate from the Spring Boot app so later grouping work can distinguish build tooling from the app runtime.
- The Node fixtures cover a raw script, an `npm` dev server, and a `pnpm` workspace, which gives later naming and project-root inference tasks three distinct launch surfaces.
