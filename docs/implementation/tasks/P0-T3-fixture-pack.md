# P0.T3 Fixture Pack

Owner: Fixtures / QA
Status: NOT_STARTED
Depends on: none
Parallel with: P0.T1, P0.T2

## Objective

Create a repeatable workload matrix that future agents can use for naming, grouping, action safety, and regression testing.

## Scope

Provide launchable fixtures for:

1. Java `-jar`
2. Java main class
3. Gradle daemon scenario
4. Spring Boot app
5. Node script
6. `npm run dev`
7. `pnpm` or `yarn` repo
8. Memory hog CLI
9. CPU hog CLI

## Expected Outputs

1. Version-controlled fixture source and launch scripts
2. One command that starts the supported fixture matrix
3. A note that lists the expected human-readable names for each fixture

## Constraints

1. Keep fixtures lightweight enough to run on one developer machine.
2. Make fixture startup deterministic where possible.
3. Avoid hidden manual setup steps.

## Work Plan

1. Create fixture directories under a dedicated `Fixtures/` or `MonitorFixtures/` layout.
2. Add launch scripts for each workload and a single umbrella launcher.
3. Document prerequisites for Java, Node, and package managers.
4. Record the expected process names, project names, and grouping outcomes for each fixture.

## Validation Loop

1. Start the fixture matrix from a clean machine state.
2. Confirm each fixture launches and can be observed by standard macOS process tools.
3. Stop and relaunch the matrix to ensure the scripts are repeatable.
4. If a fixture is flaky, simplify it before expanding coverage.

## Artifact Requirement

A markdown run note or screenshot showing the fixture matrix launch command and expected outputs.

## Done When

1. A human can run one command to start the fixture matrix.
2. Fixture expectations are written down.
3. Later naming and grouping tasks have stable workload references.

## Handoff

Update `progress.txt`, then notify the owners of P0.T4, P1.T5, P3.T5, and P4.T5.
