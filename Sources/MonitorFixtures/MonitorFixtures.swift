import Foundation
import MonitorCore

public struct FixtureDescriptor: Codable, Hashable, Sendable {
    public var name: String
    public var expectedDisplayName: String
    public var expectedProjectName: String
    public var expectedGrouping: String

    public init(
        name: String,
        expectedDisplayName: String,
        expectedProjectName: String,
        expectedGrouping: String
    ) {
        self.name = name
        self.expectedDisplayName = expectedDisplayName
        self.expectedProjectName = expectedProjectName
        self.expectedGrouping = expectedGrouping
    }
}

public enum MockSnapshotCatalog {
    private static let baseDate = Date(timeIntervalSince1970: 1_700_000_000)

    public static let placeholderProcesses: [ProcessSnapshot] = {
        let root = ProcessIdentity(
            pid: 1_001,
            startTime: baseDate,
            uid: 501,
            ppid: 1,
            pgid: 1_001,
            sessionId: 501,
            executablePath: "/Applications/Dev Monitor.app/Contents/MacOS/Dev Monitor",
            basename: "Dev Monitor",
            bundleIdentifier: "com.eli.devmonitor"
        )

        let child = ProcessIdentity(
            pid: 1_002,
            startTime: baseDate.addingTimeInterval(4),
            uid: 501,
            ppid: 1_001,
            pgid: 1_001,
            sessionId: 501,
            executablePath: "/usr/bin/swift",
            basename: "swift"
        )

        let helper = ProcessIdentity(
            pid: 1_003,
            startTime: baseDate.addingTimeInterval(8),
            uid: 501,
            ppid: 1_001,
            pgid: 1_001,
            sessionId: 501,
            executablePath: "/usr/bin/node",
            basename: "node"
        )

        return [
            ProcessSnapshot(
                identity: root,
                metrics: ProcessMetrics(
                    cpuPercent: 1.2,
                    cpuUserTime: 12.5,
                    cpuSystemTime: 4.1,
                    footprintBytes: 178_257_920,
                    residentBytes: 145_000_000,
                    virtualBytes: 490_000_000,
                    threadCount: 18,
                    fdCount: 41
                ),
                presentation: ProcessPresentation(
                    displayName: "Dev Monitor",
                    subtitle: "Phase 0 placeholder",
                    runtimeKind: .app,
                    namingConfidence: .certain,
                    projectName: "Dev Monitor",
                    iconToken: "app.devmonitor",
                    groupHints: ["application", "developer-tools"]
                ),
                children: [child, helper],
                tags: ["placeholder", "ui"]
            ),
            ProcessSnapshot(
                identity: child,
                metrics: ProcessMetrics(
                    cpuPercent: 0.4,
                    cpuUserTime: 7.2,
                    cpuSystemTime: 1.0,
                    footprintBytes: 34_603_008,
                    residentBytes: 28_000_000,
                    threadCount: 6,
                    fdCount: 12
                ),
                presentation: ProcessPresentation(
                    displayName: "swift",
                    subtitle: "Mock bridge sample",
                    runtimeKind: .unknown,
                    namingConfidence: .medium,
                    projectName: "Fixtures",
                    iconToken: "runtime.swift",
                    groupHints: ["runtime", "child"]
                ),
                parent: root,
                tags: ["sample"]
            ),
            ProcessSnapshot(
                identity: helper,
                metrics: ProcessMetrics(
                    cpuPercent: 0.2,
                    cpuUserTime: 3.8,
                    cpuSystemTime: 0.7,
                    footprintBytes: 22_020_096,
                    residentBytes: 18_900_000,
                    threadCount: 4,
                    fdCount: 8
                ),
                presentation: ProcessPresentation(
                    displayName: "node",
                    subtitle: "Mock fixture helper",
                    runtimeKind: .node,
                    namingConfidence: .high,
                    projectName: "Fixtures",
                    iconToken: "runtime.node",
                    groupHints: ["runtime", "helper"]
                ),
                parent: root,
                tags: ["sample"]
            )
        ]
    }()

    public static let placeholderSnapshot: AppSnapshot = {
        let processMap = Dictionary(uniqueKeysWithValues: placeholderProcesses.map { ($0.identity, $0) })
        let root = placeholderProcesses[0].identity
        let group = GroupSnapshot(
            groupId: "app:dev-monitor",
            groupKind: .application,
            displayName: "Dev Monitor",
            memberIdentities: placeholderProcesses.map(\.identity),
            inclusiveMetrics: ProcessMetrics(
                cpuPercent: 1.8,
                footprintBytes: 234_881_024,
                residentBytes: 191_900_000
            ),
            exclusiveMetrics: ProcessMetrics(
                cpuPercent: 1.2,
                footprintBytes: 178_257_920,
                residentBytes: 145_000_000
            ),
            rootIdentity: root
        )

        return AppSnapshot(
            timestamp: baseDate,
            processesByStableKey: processMap,
            groups: [group],
            systemMetrics: SystemMetrics(
                cpuLoadAverage: 0.67,
                memoryPressureState: "nominal",
                thermalState: "nominal",
                notes: ["mock fixture payload"]
            )
        )
    }()

    public static let expectedFixtures: [FixtureDescriptor] = [
        FixtureDescriptor(
            name: "java-jar",
            expectedDisplayName: "Java Jar Fixture",
            expectedProjectName: "dev-monitor-java-jar",
            expectedGrouping: "Group as Java with a jar-style launch context."
        ),
        FixtureDescriptor(
            name: "java-main",
            expectedDisplayName: "Java Main Class Fixture",
            expectedProjectName: "dev-monitor-java-main",
            expectedGrouping: "Group as Java with a direct main-class launch context."
        ),
        FixtureDescriptor(
            name: "gradle-daemon",
            expectedDisplayName: "Gradle Daemon Fixture",
            expectedProjectName: "dev-monitor-gradle-daemon",
            expectedGrouping: "Group as Java/Gradle, with the daemon as the primary long-lived runtime."
        ),
        FixtureDescriptor(
            name: "spring-boot",
            expectedDisplayName: "Spring Boot Fixture",
            expectedProjectName: "dev-monitor-spring-boot",
            expectedGrouping: "Group as a Spring Boot Java app, distinct from the daemon-only scenario."
        ),
        FixtureDescriptor(
            name: "node-script",
            expectedDisplayName: "Node Script Fixture",
            expectedProjectName: "dev-monitor-node-script",
            expectedGrouping: "Group as Node with a direct script launch context."
        ),
        FixtureDescriptor(
            name: "npm-dev",
            expectedDisplayName: "NPM Dev Fixture",
            expectedProjectName: "dev-monitor-npm-dev",
            expectedGrouping: "Group as Node with an npm project root and `dev` script context."
        ),
        FixtureDescriptor(
            name: "pnpm-repo",
            expectedDisplayName: "PNPM Workspace Fixture",
            expectedProjectName: "dev-monitor-pnpm-repo",
            expectedGrouping: "Group as a Node workspace/repo rooted under `pnpm`."
        ),
        FixtureDescriptor(
            name: "memory-hog",
            expectedDisplayName: "Memory Hog Fixture",
            expectedProjectName: "dev-monitor-memory-hog",
            expectedGrouping: "Group as a standalone CLI and show it as a high-footprint process."
        ),
        FixtureDescriptor(
            name: "cpu-hog",
            expectedDisplayName: "CPU Hog Fixture",
            expectedProjectName: "dev-monitor-cpu-hog",
            expectedGrouping: "Group as a standalone CLI and show it as a high-CPU process."
        )
    ]
}

public struct RuntimeNamingSpecimenExpectation: Codable, Hashable, Sendable {
    public var runtimeKind: RuntimeKind
    public var displayName: String
    public var projectName: String?
    public var minimumConfidence: NamingConfidence

    public init(
        runtimeKind: RuntimeKind,
        displayName: String,
        projectName: String?,
        minimumConfidence: NamingConfidence
    ) {
        self.runtimeKind = runtimeKind
        self.displayName = displayName
        self.projectName = projectName
        self.minimumConfidence = minimumConfidence
    }
}

public struct RuntimeNamingSpecimen: Codable, Hashable, Sendable {
    public var id: String
    public var process: ProcessSnapshot
    public var launchContext: ProcessLaunchContext
    public var expectation: RuntimeNamingSpecimenExpectation

    public init(
        id: String,
        process: ProcessSnapshot,
        launchContext: ProcessLaunchContext,
        expectation: RuntimeNamingSpecimenExpectation
    ) {
        self.id = id
        self.process = process
        self.launchContext = launchContext
        self.expectation = expectation
    }
}

public enum RuntimeNamingSpecimenCatalog {
    private static let specimenBaseDate = Date(timeIntervalSince1970: 1_800_000_000)
    private static let repositoryRoot = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent()
        .deletingLastPathComponent()
        .deletingLastPathComponent()
    private static let fixturesRoot = repositoryRoot.appendingPathComponent("MonitorFixtures/fixtures")
    private static let buildRoot = repositoryRoot.appendingPathComponent("MonitorFixtures/.build")

    public static let phase4: [RuntimeNamingSpecimen] = {
        let javaJarProject = fixturesRoot.appendingPathComponent("java-jar")
        let javaJarArtifact = buildRoot.appendingPathComponent("java-jar/dev-monitor-java-jar.jar")
        let javaMainProject = fixturesRoot.appendingPathComponent("java-main")
        let javaMainClasses = buildRoot.appendingPathComponent("java-main/classes")
        let gradleProject = fixturesRoot.appendingPathComponent("gradle-daemon")
        let springProject = fixturesRoot.appendingPathComponent("spring-boot")
        let nodeScriptProject = fixturesRoot.appendingPathComponent("node-script")
        let npmProject = fixturesRoot.appendingPathComponent("npm-dev")
        let pnpmProject = fixturesRoot.appendingPathComponent("pnpm-repo")
        let memoryHogProject = fixturesRoot.appendingPathComponent("memory-hog")
        let cpuHogProject = fixturesRoot.appendingPathComponent("cpu-hog")

        let javaJar = RuntimeNamingSpecimen(
            id: "java-jar",
            process: makeProcess(
                pid: 2_001,
                startOffset: 0,
                ppid: 1,
                executablePath: "/usr/bin/java",
                basename: "java"
            ),
            launchContext: makeLaunchContext(
                commandLine: "\"/usr/bin/java\" -jar \"\(javaJarArtifact.path)\"",
                currentWorkingDirectory: javaJarProject.path
            ),
            expectation: RuntimeNamingSpecimenExpectation(
                runtimeKind: .java,
                displayName: "Java Jar",
                projectName: "java-jar",
                minimumConfidence: .medium
            )
        )

        let javaMain = RuntimeNamingSpecimen(
            id: "java-main",
            process: makeProcess(
                pid: 2_002,
                startOffset: 5,
                ppid: 1,
                executablePath: "/usr/bin/java",
                basename: "java"
            ),
            launchContext: makeLaunchContext(
                commandLine: "\"/usr/bin/java\" -cp \"\(javaMainClasses.path)\" com.devmonitor.fixtures.MainClassFixtureMain",
                currentWorkingDirectory: javaMainProject.path
            ),
            expectation: RuntimeNamingSpecimenExpectation(
                runtimeKind: .java,
                displayName: "Java Main",
                projectName: "java-main",
                minimumConfidence: .medium
            )
        )

        let gradleDaemon = RuntimeNamingSpecimen(
            id: "gradle-daemon",
            process: makeProcess(
                pid: 2_003,
                startOffset: 10,
                ppid: 1,
                executablePath: "/usr/bin/java",
                basename: "java"
            ),
            launchContext: makeLaunchContext(
                commandLine: "\"/usr/bin/java\" -Dorg.gradle.appname=gradle org.gradle.launcher.daemon.bootstrap.GradleDaemon 8.6",
                currentWorkingDirectory: gradleProject.path
            ),
            expectation: RuntimeNamingSpecimenExpectation(
                runtimeKind: .java,
                displayName: "Gradle Daemon",
                projectName: "gradle-daemon",
                minimumConfidence: .high
            )
        )

        let springBoot = RuntimeNamingSpecimen(
            id: "spring-boot",
            process: makeProcess(
                pid: 2_004,
                startOffset: 15,
                ppid: 1,
                executablePath: "/usr/bin/java",
                basename: "java"
            ),
            launchContext: makeLaunchContext(
                commandLine: "\"/usr/bin/java\" -cp \"\(springProject.appendingPathComponent("build/classes/java/main").path)\" com.devmonitor.fixtures.Application",
                currentWorkingDirectory: springProject.path
            ),
            expectation: RuntimeNamingSpecimenExpectation(
                runtimeKind: .java,
                displayName: "Spring Boot",
                projectName: "spring-boot",
                minimumConfidence: .high
            )
        )

        let nodeScript = RuntimeNamingSpecimen(
            id: "node-script",
            process: makeProcess(
                pid: 2_005,
                startOffset: 20,
                ppid: 1,
                executablePath: "/opt/homebrew/bin/node",
                basename: "node"
            ),
            launchContext: makeLaunchContext(
                commandLine: "\"/opt/homebrew/bin/node\" \"\(nodeScriptProject.appendingPathComponent("index.mjs").path)\"",
                currentWorkingDirectory: nodeScriptProject.path
            ),
            expectation: RuntimeNamingSpecimenExpectation(
                runtimeKind: .node,
                displayName: "Node Script",
                projectName: "node-script",
                minimumConfidence: .medium
            )
        )

        let npmRunDev = RuntimeNamingSpecimen(
            id: "npm-run-dev",
            process: makeProcess(
                pid: 2_006,
                startOffset: 25,
                ppid: 1,
                executablePath: "/opt/homebrew/bin/node",
                basename: "node"
            ),
            launchContext: makeLaunchContext(
                commandLine: "\"/opt/homebrew/bin/node\" \"/opt/homebrew/lib/node_modules/npm/bin/npm-cli.js\" run dev --prefix \"\(npmProject.path)\"",
                currentWorkingDirectory: npmProject.path
            ),
            expectation: RuntimeNamingSpecimenExpectation(
                runtimeKind: .node,
                displayName: "NPM Dev",
                projectName: "npm-dev",
                minimumConfidence: .high
            )
        )

        let npmNodeChild = RuntimeNamingSpecimen(
            id: "npm-node-child",
            process: makeProcess(
                pid: 2_007,
                startOffset: 26,
                ppid: 2_006,
                executablePath: "/opt/homebrew/bin/node",
                basename: "node"
            ),
            launchContext: makeLaunchContext(
                commandLine: "\"/opt/homebrew/bin/node\" dev-server.mjs",
                currentWorkingDirectory: npmProject.path
            ),
            expectation: RuntimeNamingSpecimenExpectation(
                runtimeKind: .node,
                displayName: "NPM Dev",
                projectName: "npm-dev",
                minimumConfidence: .medium
            )
        )

        let pnpmWorkspace = RuntimeNamingSpecimen(
            id: "pnpm-workspace",
            process: makeProcess(
                pid: 2_008,
                startOffset: 30,
                ppid: 1,
                executablePath: "/opt/homebrew/bin/node",
                basename: "node"
            ),
            launchContext: makeLaunchContext(
                commandLine: "\"/opt/homebrew/bin/node\" \"/opt/homebrew/lib/node_modules/pnpm/bin/pnpm.cjs\" --dir \"\(pnpmProject.path)\" dev",
                currentWorkingDirectory: pnpmProject.path
            ),
            expectation: RuntimeNamingSpecimenExpectation(
                runtimeKind: .node,
                displayName: "PNPM Dev",
                projectName: "pnpm-repo",
                minimumConfidence: .high
            )
        )

        let pnpmNodeChild = RuntimeNamingSpecimen(
            id: "pnpm-node-child",
            process: makeProcess(
                pid: 2_009,
                startOffset: 31,
                ppid: 2_008,
                executablePath: "/opt/homebrew/bin/node",
                basename: "node"
            ),
            launchContext: makeLaunchContext(
                commandLine: "\"/opt/homebrew/bin/node\" apps/web/dev.mjs",
                currentWorkingDirectory: pnpmProject.path
            ),
            expectation: RuntimeNamingSpecimenExpectation(
                runtimeKind: .node,
                displayName: "PNPM Repo",
                projectName: "pnpm-repo",
                minimumConfidence: .medium
            )
        )

        let memoryHog = RuntimeNamingSpecimen(
            id: "memory-hog",
            process: makeProcess(
                pid: 2_010,
                startOffset: 35,
                ppid: 1,
                executablePath: "/usr/bin/ruby",
                basename: "ruby"
            ),
            launchContext: makeLaunchContext(
                commandLine: "\"/usr/bin/ruby\" \"\(memoryHogProject.appendingPathComponent("memory-hog.rb").path)\"",
                currentWorkingDirectory: memoryHogProject.path
            ),
            expectation: RuntimeNamingSpecimenExpectation(
                runtimeKind: .genericCLI,
                displayName: "Memory Hog",
                projectName: "memory-hog",
                minimumConfidence: .medium
            )
        )

        let cpuHog = RuntimeNamingSpecimen(
            id: "cpu-hog",
            process: makeProcess(
                pid: 2_011,
                startOffset: 40,
                ppid: 1,
                executablePath: "/usr/bin/ruby",
                basename: "ruby"
            ),
            launchContext: makeLaunchContext(
                commandLine: "\"/usr/bin/ruby\" \"\(cpuHogProject.appendingPathComponent("cpu-hog.rb").path)\"",
                currentWorkingDirectory: cpuHogProject.path
            ),
            expectation: RuntimeNamingSpecimenExpectation(
                runtimeKind: .genericCLI,
                displayName: "CPU Hog",
                projectName: "cpu-hog",
                minimumConfidence: .medium
            )
        )

        return [
            javaJar,
            javaMain,
            gradleDaemon,
            springBoot,
            nodeScript,
            npmRunDev,
            npmNodeChild,
            pnpmWorkspace,
            pnpmNodeChild,
            memoryHog,
            cpuHog
        ]
    }()

    private static func makeProcess(
        pid: Int32,
        startOffset: TimeInterval,
        ppid: Int32,
        executablePath: String,
        basename: String
    ) -> ProcessSnapshot {
        let identity = ProcessIdentity(
            pid: pid,
            startTime: specimenBaseDate.addingTimeInterval(startOffset),
            uid: 501,
            ppid: ppid,
            pgid: pid,
            sessionId: pid,
            executablePath: executablePath,
            basename: basename
        )

        return ProcessSnapshot(
            identity: identity,
            metrics: ProcessMetrics(
                cpuPercent: Double(pid % 7) * 3.5,
                footprintBytes: Int64(50_000_000 + (Int(pid) * 1_000)),
                residentBytes: Int64(30_000_000 + (Int(pid) * 500))
            ),
            presentation: ProcessPresentation(
                displayName: basename,
                subtitle: executablePath,
                runtimeKind: .unknown,
                namingConfidence: .low,
                projectName: nil,
                iconToken: nil,
                groupHints: []
            ),
            tags: ["phase4-specimen"]
        )
    }

    private static func makeLaunchContext(
        commandLine: String,
        currentWorkingDirectory: String
    ) -> ProcessLaunchContext {
        ProcessLaunchContext(
            commandLine: .available(commandLine),
            currentWorkingDirectory: .available(currentWorkingDirectory)
        )
    }
}
