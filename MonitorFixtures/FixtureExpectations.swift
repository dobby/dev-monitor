public struct FixtureExpectation: Sendable, Equatable {
    public let scenario: String
    public let projectName: String
    public let displayName: String
    public let groupingExpectation: String

    public init(
        scenario: String,
        projectName: String,
        displayName: String,
        groupingExpectation: String
    ) {
        self.scenario = scenario
        self.projectName = projectName
        self.displayName = displayName
        self.groupingExpectation = groupingExpectation
    }
}

public enum FixtureExpectations {
    public static let matrix: [FixtureExpectation] = [
        FixtureExpectation(
            scenario: "Java `-jar`",
            projectName: "dev-monitor-java-jar",
            displayName: "Java Jar Fixture",
            groupingExpectation: "Group as Java with a jar-style launch context."
        ),
        FixtureExpectation(
            scenario: "Java main class",
            projectName: "dev-monitor-java-main",
            displayName: "Java Main Class Fixture",
            groupingExpectation: "Group as Java with a direct main-class launch context."
        ),
        FixtureExpectation(
            scenario: "Gradle daemon scenario",
            projectName: "dev-monitor-gradle-daemon",
            displayName: "Gradle Daemon Fixture",
            groupingExpectation: "Group as Java/Gradle, with the daemon as the primary long-lived runtime."
        ),
        FixtureExpectation(
            scenario: "Spring Boot app",
            projectName: "dev-monitor-spring-boot",
            displayName: "Spring Boot Fixture",
            groupingExpectation: "Group as a Spring Boot Java app, distinct from the daemon-only scenario."
        ),
        FixtureExpectation(
            scenario: "Node script",
            projectName: "dev-monitor-node-script",
            displayName: "Node Script Fixture",
            groupingExpectation: "Group as Node with a direct script launch context."
        ),
        FixtureExpectation(
            scenario: "`npm run dev`",
            projectName: "dev-monitor-npm-dev",
            displayName: "NPM Dev Fixture",
            groupingExpectation: "Group as Node with an npm project root and `dev` script context."
        ),
        FixtureExpectation(
            scenario: "`pnpm` repo scenario",
            projectName: "dev-monitor-pnpm-repo",
            displayName: "PNPM Workspace Fixture",
            groupingExpectation: "Group as a Node workspace/repo rooted under `pnpm`."
        ),
        FixtureExpectation(
            scenario: "Memory hog CLI",
            projectName: "dev-monitor-memory-hog",
            displayName: "Memory Hog Fixture",
            groupingExpectation: "Group as a standalone CLI and show it as a high-footprint process."
        ),
        FixtureExpectation(
            scenario: "CPU hog CLI",
            projectName: "dev-monitor-cpu-hog",
            displayName: "CPU Hog Fixture",
            groupingExpectation: "Group as a standalone CLI and show it as a high-CPU process."
        )
    ]

    public static let byProjectName: [String: FixtureExpectation] = Dictionary(
        uniqueKeysWithValues: matrix.map { ($0.projectName, $0) }
    )
}
