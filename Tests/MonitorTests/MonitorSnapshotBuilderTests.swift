import Foundation
import XCTest
@testable import MonitorCore
@testable import MonitorFixtures

final class MonitorSnapshotBuilderTests: XCTestCase {
    func testSnapshotBuilderMergesMetadataAndExportsDeterministically() throws {
        let start = Date(timeIntervalSince1970: 2_000)
        let identity = ProcessIdentity(
            pid: 4242,
            startTime: start,
            uid: 501,
            ppid: 1,
            pgid: 4242,
            sessionId: 4242,
            executablePath: "/Applications/Fixture App.app/Contents/MacOS/Fixture App",
            basename: "Fixture App"
        )
        let process = ProcessSnapshot(
            identity: identity,
            metrics: ProcessMetrics(footprintBytes: 2_048),
            presentation: ProcessPresentation(displayName: "Fixture App")
        )
        let metadata = AppMetadataRecord(
            localizedName: "Fixture App UI",
            bundleIdentifier: "com.example.fixture",
            bundleURL: URL(fileURLWithPath: "/Applications/Fixture App.app"),
            executableURL: URL(fileURLWithPath: "/Applications/Fixture App.app/Contents/MacOS/Fixture App"),
            iconToken: "bundle-id:com.example.fixture"
        )

        let snapshot = DefaultSnapshotBuilder().buildSnapshot(
            timestamp: start,
            processes: [process],
            appMetadataByStableKey: [identity.stableKey: metadata],
            groups: [],
            systemMetrics: SystemMetrics(notes: ["snapshot-test"])
        )

        let merged = try XCTUnwrap(snapshot.sortedProcesses.first)
        XCTAssertEqual(merged.identity.bundleIdentifier, "com.example.fixture")
        XCTAssertEqual(merged.presentation.displayName, "Fixture App UI")
        XCTAssertEqual(merged.presentation.projectName, "Fixture App")
        XCTAssertEqual(merged.presentation.iconToken, "bundle-id:com.example.fixture")

        let exported = try XCTUnwrap(String(data: SnapshotExportEncoder.encode(snapshot: snapshot), encoding: .utf8))
        XCTAssertTrue(exported.contains("\"stableKey\""))
        XCTAssertTrue(exported.contains(identity.stableKey))
        XCTAssertTrue(exported.contains("Fixture App UI"))
    }

    func testSnapshotDiffTracksAddedRemovedAndMetricChanges() {
        let baseTime = Date(timeIntervalSince1970: 3_000)
        let processA = makeProcess(pid: 101, start: baseTime, footprint: 100)
        let processB = makeProcess(pid: 202, start: baseTime.addingTimeInterval(1), footprint: 200)
        let processAUpdated = makeProcess(pid: 101, start: baseTime, footprint: 300)

        let previous = DefaultSnapshotBuilder().buildSnapshot(
            timestamp: baseTime,
            processes: [processA],
            groups: [],
            systemMetrics: SystemMetrics()
        )
        let current = DefaultSnapshotBuilder().buildSnapshot(
            timestamp: baseTime.addingTimeInterval(1),
            processes: [processAUpdated, processB],
            groups: [],
            systemMetrics: SystemMetrics()
        )

        let diff = current.diff(from: previous)

        XCTAssertEqual(diff.added, [processB.identity.stableKey])
        XCTAssertEqual(diff.removed, [])
        XCTAssertEqual(diff.metricsChanged.count, 1)
        XCTAssertEqual(diff.metricsChanged.first?.stableKey, processA.identity.stableKey)
        XCTAssertEqual(diff.metricsChanged.first?.previous.footprintBytes, 100)
        XCTAssertEqual(diff.metricsChanged.first?.current.footprintBytes, 300)
    }

    func testCPUPercentCalculatorRequiresPreviousSample() {
        let timestamp = Date(timeIntervalSince1970: 5_000)
        let process = makeCPUProcess(
            pid: 111,
            start: timestamp,
            cpuUserTime: 0.4,
            cpuSystemTime: 0.1
        )

        let result = ProcessCPUPercentCalculator(activeProcessorCount: 8).applying(
            to: [process],
            sampledAt: timestamp,
            hostTotalTicks: 10_000,
            previous: nil
        )

        XCTAssertNil(result.processes.first?.metrics.cpuPercent)
        XCTAssertEqual(result.nextState.cpuTimeByStableKey[process.identity.stableKey], 0.5)
    }

    func testCPUPercentCalculatorUpdatesStableProcessesAndLeavesNewProcessesNil() throws {
        let start = Date(timeIntervalSince1970: 6_000)
        let previousProcess = makeCPUProcess(
            pid: 222,
            start: start,
            cpuUserTime: 0.3,
            cpuSystemTime: 0.2
        )
        let currentProcess = makeCPUProcess(
            pid: 222,
            start: start,
            cpuUserTime: 1.0,
            cpuSystemTime: 0.5
        )
        let newProcess = makeCPUProcess(
            pid: 333,
            start: start.addingTimeInterval(1),
            cpuUserTime: 0.2,
            cpuSystemTime: 0.1
        )

        let calculator = ProcessCPUPercentCalculator(activeProcessorCount: 8)
        let previous = calculator.applying(
            to: [previousProcess],
            sampledAt: start,
            hostTotalTicks: 10_000,
            previous: nil
        ).nextState

        let result = calculator.applying(
            to: [currentProcess, newProcess],
            sampledAt: start.addingTimeInterval(1),
            hostTotalTicks: 10_100,
            previous: previous
        )

        let updatedStableProcess = try XCTUnwrap(result.processes.first(where: { $0.identity.pid == 222 }))
        let newStableProcess = try XCTUnwrap(result.processes.first(where: { $0.identity.pid == 333 }))

        XCTAssertEqual(try XCTUnwrap(updatedStableProcess.metrics.cpuPercent), 100, accuracy: 0.01)
        XCTAssertNil(newStableProcess.metrics.cpuPercent)
    }

    func testParentTreeBuilderBuildsRootsChildrenAndOrphansDeterministically() throws {
        let start = Date(timeIntervalSince1970: 7_000)
        let root = makeProcess(pid: 100, start: start, ppid: 1, footprint: 500, name: "Root")
        let child = makeProcess(pid: 101, start: start.addingTimeInterval(1), ppid: 100, footprint: 200, name: "Child")
        let grandchild = makeProcess(pid: 102, start: start.addingTimeInterval(2), ppid: 101, footprint: 100, name: "Grandchild")
        let orphan = makeProcess(pid: 200, start: start.addingTimeInterval(3), ppid: 999, footprint: 300, name: "Orphan")

        let forest = ParentTreeBuilder().buildForest(from: [child, orphan, grandchild, root])

        XCTAssertEqual(forest.map(\.process.presentation.displayName), ["Root", "Orphan"])
        XCTAssertEqual(forest[0].nodeId, "parent-tree:root:\(root.identity.stableKey)")
        XCTAssertEqual(forest[0].disposition, .root)
        XCTAssertEqual(forest[0].memberStableKeys, [root.identity.stableKey, child.identity.stableKey, grandchild.identity.stableKey].sorted())
        XCTAssertEqual(forest[0].children.map(\.process.presentation.displayName), ["Child"])
        XCTAssertEqual(forest[0].children[0].children.map(\.process.presentation.displayName), ["Grandchild"])
        XCTAssertEqual(forest[1].nodeId, "parent-tree:orphan:\(orphan.identity.stableKey)")
        XCTAssertEqual(forest[1].disposition, .orphanRoot)

        let allStableKeys = forest.flatMap(flatten(node:))
        XCTAssertEqual(Set(allStableKeys), Set([root.identity.stableKey, child.identity.stableKey, grandchild.identity.stableKey, orphan.identity.stableKey]))
        XCTAssertEqual(allStableKeys.count, 4)

        let exported = try XCTUnwrap(String(data: ParentTreeExportEncoder.encode(forest: forest), encoding: .utf8))
        XCTAssertTrue(exported.contains("parent-tree:root:\(root.identity.stableKey)"))
        XCTAssertTrue(exported.contains("\"disposition\" : \"orphanRoot\""))
    }

    func testApplicationGroupingStrategyUsesBundleAnchorsAndHelperInheritance() throws {
        let start = Date(timeIntervalSince1970: 8_000)
        let browserRoot = makeAnchoredProcess(
            pid: 400,
            start: start,
            ppid: 1,
            executablePath: "/Applications/Browser.app/Contents/MacOS/Browser",
            basename: "Browser",
            bundleIdentifier: "com.example.browser",
            displayName: "Browser",
            runtimeKind: .app
        )
        let browserHelper = makeAnchoredProcess(
            pid: 401,
            start: start.addingTimeInterval(1),
            ppid: 400,
            executablePath: "/Applications/Browser.app/Contents/Frameworks/Browser Helper.app/Contents/MacOS/Browser Helper",
            basename: "Browser Helper",
            bundleIdentifier: nil,
            displayName: "Browser Helper",
            runtimeKind: .browserHelper,
            subtitle: "Browser helper renderer"
        )
        let ideRoot = makeAnchoredProcess(
            pid: 500,
            start: start.addingTimeInterval(2),
            ppid: 1,
            executablePath: "/Applications/IDE.app/Contents/MacOS/IDE",
            basename: "IDE",
            bundleIdentifier: nil,
            displayName: "IDE",
            runtimeKind: .app
        )
        let cliNode = makeAnchoredProcess(
            pid: 600,
            start: start.addingTimeInterval(3),
            ppid: 1,
            executablePath: "/usr/local/bin/node",
            basename: "node",
            bundleIdentifier: nil,
            displayName: "node",
            runtimeKind: .node
        )

        let groups = ApplicationGroupingStrategy().groups(for: [browserRoot, browserHelper, ideRoot, cliNode])

        XCTAssertEqual(groups.map(\.groupId), [
            "application:bundle-id:com.example.browser",
            "application:bundle-path:/Applications/IDE.app",
            "application:singleton:\(cliNode.identity.stableKey)"
        ])

        let browserGroup = try XCTUnwrap(groups.first(where: { $0.groupId == "application:bundle-id:com.example.browser" }))
        XCTAssertEqual(browserGroup.memberStableKeys, [browserHelper.identity.stableKey, browserRoot.identity.stableKey].sorted())
        XCTAssertEqual(browserGroup.rootIdentity, browserRoot.identity)
        XCTAssertEqual(browserGroup.groupingExplanation, "Grouped by shared bundle identifier com.example.browser.")

        let singletonGroup = groups.last
        XCTAssertEqual(singletonGroup?.memberStableKeys, [cliNode.identity.stableKey])
        XCTAssertEqual(singletonGroup?.groupingExplanation, "No shared application anchor was found, so this process stays a singleton.")
    }

    func testApplicationGroupingStrategyDoesNotMergeSameBasenameWithoutAnchor() {
        let start = Date(timeIntervalSince1970: 9_000)
        let nodeA = makeAnchoredProcess(
            pid: 700,
            start: start,
            ppid: 1,
            executablePath: "/usr/local/bin/node",
            basename: "node",
            bundleIdentifier: nil,
            displayName: "node",
            runtimeKind: .node
        )
        let nodeB = makeAnchoredProcess(
            pid: 701,
            start: start.addingTimeInterval(1),
            ppid: 1,
            executablePath: "/opt/homebrew/bin/node",
            basename: "node",
            bundleIdentifier: nil,
            displayName: "node",
            runtimeKind: .node
        )

        let groups = ApplicationGroupingStrategy().groups(for: [nodeA, nodeB])

        XCTAssertEqual(groups.count, 2)
        XCTAssertEqual(groups.map(\.groupId).sorted(), [
            "application:singleton:\(nodeA.identity.stableKey)",
            "application:singleton:\(nodeB.identity.stableKey)"
        ])
    }

    func testProjectRootInferrerFindsMarkersAndFallbacksAcrossPhase4Specimens() throws {
        let inferrer = phase4ProjectRootInferrer()

        let nodeSpecimen = try XCTUnwrap(RuntimeNamingSpecimenCatalog.phase4.first(where: { $0.id == "node-script" }))
        let nodeInference = try XCTUnwrap(
            inferrer.infer(from: [
                ProjectRootCandidate(path: nodeSpecimen.process.presentation.subtitle ?? "", source: .scriptPath),
                ProjectRootCandidate(path: availableWorkingDirectory(in: nodeSpecimen.launchContext), source: .workingDirectory)
            ])
        )
        XCTAssertEqual(nodeInference.projectName, "node-script")
        XCTAssertEqual(nodeInference.source, .packageJSON)

        let springSpecimen = try XCTUnwrap(RuntimeNamingSpecimenCatalog.phase4.first(where: { $0.id == "spring-boot" }))
        let springInference = try XCTUnwrap(
            inferrer.infer(from: [
                ProjectRootCandidate(path: availableWorkingDirectory(in: springSpecimen.launchContext), source: .workingDirectory)
            ])
        )
        XCTAssertEqual(springInference.projectName, "spring-boot")
        XCTAssertEqual(springInference.source, .gradleSettings)

        let javaMainSpecimen = try XCTUnwrap(RuntimeNamingSpecimenCatalog.phase4.first(where: { $0.id == "java-main" }))
        let javaMainInference = try XCTUnwrap(
            inferrer.infer(from: [
                ProjectRootCandidate(path: availableWorkingDirectory(in: javaMainSpecimen.launchContext), source: .workingDirectory)
            ])
        )
        XCTAssertEqual(javaMainInference.projectName, "java-main")
        XCTAssertEqual(javaMainInference.source, .workingDirectoryFallback)
    }

    func testRuntimeProcessAnalyzerMatchesPhase4Specimens() {
        let analyzer = RuntimeProcessAnalyzer()
        let inferrer = phase4ProjectRootInferrer()

        for specimen in RuntimeNamingSpecimenCatalog.phase4 {
            let analysis = analyzer.analyze(
                process: specimen.process,
                launchContext: specimen.launchContext,
                projectRootInferrer: inferrer
            )

            XCTAssertEqual(analysis.runtimeKind, specimen.expectation.runtimeKind, specimen.id)
            XCTAssertEqual(analysis.displayName, specimen.expectation.displayName, specimen.id)
            XCTAssertEqual(analysis.projectName, specimen.expectation.projectName, specimen.id)
            XCTAssertGreaterThanOrEqual(
                analysis.namingConfidence.value,
                specimen.expectation.minimumConfidence.value,
                specimen.id
            )
        }
    }

    func testRuntimeProcessAnalyzerKeepsAmbiguousLaunchesWeak() {
        let analyzer = RuntimeProcessAnalyzer()

        let ambiguousJava = ProcessSnapshot(
            identity: ProcessIdentity(
                pid: 900,
                startTime: Date(timeIntervalSince1970: 10_000),
                uid: 501,
                ppid: 1,
                pgid: 900,
                sessionId: 900,
                executablePath: "/usr/bin/java",
                basename: "java"
            ),
            presentation: ProcessPresentation(displayName: "java")
        )
        let ambiguousJavaAnalysis = analyzer.analyze(
            process: ambiguousJava,
            launchContext: ProcessLaunchContext(
                commandLine: .available("\"/usr/bin/java\""),
                currentWorkingDirectory: .unavailable(.unavailable)
            )
        )
        XCTAssertEqual(ambiguousJavaAnalysis.runtimeKind, .java)
        XCTAssertEqual(ambiguousJavaAnalysis.displayName, "Java")
        XCTAssertLessThanOrEqual(ambiguousJavaAnalysis.namingConfidence.value, NamingConfidence.low.value)

        let ambiguousNode = ProcessSnapshot(
            identity: ProcessIdentity(
                pid: 901,
                startTime: Date(timeIntervalSince1970: 10_001),
                uid: 501,
                ppid: 1,
                pgid: 901,
                sessionId: 901,
                executablePath: "/opt/homebrew/bin/node",
                basename: "node"
            ),
            presentation: ProcessPresentation(displayName: "node")
        )
        let ambiguousNodeAnalysis = analyzer.analyze(
            process: ambiguousNode,
            launchContext: ProcessLaunchContext(
                commandLine: .available("\"/opt/homebrew/bin/node\""),
                currentWorkingDirectory: .unavailable(.unavailable)
            )
        )
        XCTAssertEqual(ambiguousNodeAnalysis.runtimeKind, .node)
        XCTAssertEqual(ambiguousNodeAnalysis.displayName, "Node")
        XCTAssertLessThanOrEqual(ambiguousNodeAnalysis.namingConfidence.value, NamingConfidence.low.value)
    }

    func testRuntimeGroupingStrategyBuildsProjectAnchoredGroups() throws {
        let analyzer = RuntimeProcessAnalyzer()
        let inferrer = phase4ProjectRootInferrer()
        let analyses = Dictionary(uniqueKeysWithValues: RuntimeNamingSpecimenCatalog.phase4.map { specimen in
            (
                specimen.process.identity.stableKey,
                analyzer.analyze(
                    process: specimen.process,
                    launchContext: specimen.launchContext,
                    projectRootInferrer: inferrer
                )
            )
        })
        let enrichedProcesses = try RuntimeNamingSpecimenCatalog.phase4.map { specimen in
            try XCTUnwrap(analyses[specimen.process.identity.stableKey]).applying(to: specimen.process)
        }

        let groups = RuntimeGroupingStrategy().groups(
            for: enrichedProcesses,
            analysesByStableKey: analyses
        )

        let npmSpecimen = try XCTUnwrap(RuntimeNamingSpecimenCatalog.phase4.first(where: { $0.id == "npm-run-dev" }))
        let npmWorkingDirectory = availableWorkingDirectory(in: npmSpecimen.launchContext)
        let npmGroup = try XCTUnwrap(groups.first(where: { $0.groupId == "runtime:projectRoot:\(npmWorkingDirectory)" }))
        XCTAssertEqual(npmGroup.memberStableKeys.count, 2)
        XCTAssertEqual(npmGroup.displayName, "NPM Dev")

        let pnpmSpecimen = try XCTUnwrap(RuntimeNamingSpecimenCatalog.phase4.first(where: { $0.id == "pnpm-workspace" }))
        let pnpmWorkingDirectory = availableWorkingDirectory(in: pnpmSpecimen.launchContext)
        let pnpmGroup = try XCTUnwrap(groups.first(where: { $0.groupId == "runtime:projectRoot:\(pnpmWorkingDirectory)" }))
        XCTAssertEqual(pnpmGroup.memberStableKeys.count, 2)
        XCTAssertEqual(pnpmGroup.displayName, "PNPM Repo")

        let exported = try XCTUnwrap(String(data: SnapshotExportEncoder.encode(snapshot: DefaultSnapshotBuilder().buildSnapshot(
            timestamp: Date(timeIntervalSince1970: 11_000),
            processes: enrichedProcesses,
            groups: groups,
            systemMetrics: SystemMetrics()
        )), encoding: .utf8))
        XCTAssertTrue(exported.contains("runtime:projectRoot:"))
        XCTAssertTrue(exported.contains("\"groupKind\" : \"runtime\""))
    }

    func testRuleEngineExplainsExactRegexThresholdAndAncestorMatches() throws {
        let start = Date(timeIntervalSince1970: 13_000)
        let parent = makeAnchoredProcess(
            pid: 800,
            start: start,
            ppid: 1,
            executablePath: "/Applications/Terminal.app/Contents/MacOS/Terminal",
            basename: "Terminal",
            bundleIdentifier: "com.apple.terminal",
            displayName: "Terminal",
            runtimeKind: .app
        )
        let child = makeAnchoredProcess(
            pid: 801,
            start: start.addingTimeInterval(1),
            ppid: 800,
            executablePath: "/usr/local/bin/node",
            basename: "node",
            bundleIdentifier: nil,
            displayName: "Node Preview",
            runtimeKind: .node,
            subtitle: "preview.js"
        )

        let resolvedProcesses = ProcessRelationshipResolver().applying(to: [parent, child])
        let snapshot = DefaultSnapshotBuilder().buildSnapshot(
            timestamp: start.addingTimeInterval(2),
            processes: resolvedProcesses,
            groups: [],
            systemMetrics: SystemMetrics()
        )
        let ruleEngine = RuleEngine()

        let exactMatches = ruleEngine.matches(
            for: KillRule(name: "Exact", matcher: .exactName("Terminal"), action: .notify),
            in: snapshot
        )
        XCTAssertEqual(exactMatches.map(\.displayName), ["Terminal"])
        XCTAssertEqual(exactMatches.first?.reasons, ["Name exactly matched Terminal."])

        let regexMatches = ruleEngine.matches(
            for: KillRule(name: "Regex", matcher: .regexName("preview$"), action: .notify),
            in: snapshot
        )
        XCTAssertEqual(regexMatches.map(\.displayName), ["Node Preview"])
        XCTAssertEqual(regexMatches.first?.reasons, ["Name matched regex preview$."])

        let thresholdMatches = ruleEngine.matches(
            for: KillRule(name: "Threshold", matcher: .minimumFootprintBytes(8_000), action: .notify),
            in: snapshot
        )
        XCTAssertEqual(thresholdMatches.map(\.displayName), ["Terminal", "Node Preview"])
        XCTAssertTrue(try XCTUnwrap(thresholdMatches.first?.reasons.first).contains("met minimum threshold 8000 B"))

        let ancestorMatches = ruleEngine.matches(
            for: KillRule(name: "Ancestor", matcher: .ancestorNameContains("term"), action: .notify),
            in: snapshot
        )
        XCTAssertEqual(ancestorMatches.map(\.displayName), ["Node Preview"])
        XCTAssertEqual(ancestorMatches.first?.reasons, ["Ancestor Terminal matched term."])
    }

    func testActionPlanBuilderKillsTreeLeavesBeforeRoots() throws {
        let start = Date(timeIntervalSince1970: 14_000)
        let root = makeProcess(pid: 900, start: start, ppid: 1, footprint: 4_096, name: "root")
        let child = makeProcess(pid: 901, start: start.addingTimeInterval(1), ppid: 900, footprint: 2_048, name: "child")
        let grandchild = makeProcess(pid: 902, start: start.addingTimeInterval(2), ppid: 901, footprint: 1_024, name: "grandchild")
        let resolvedProcesses = ProcessRelationshipResolver().applying(to: [root, child, grandchild])
        let snapshot = DefaultSnapshotBuilder().buildSnapshot(
            timestamp: start.addingTimeInterval(3),
            processes: resolvedProcesses,
            groups: [],
            systemMetrics: SystemMetrics()
        )
        let target = try XCTUnwrap(snapshot.sortedProcesses.first(where: { $0.identity.pid == 900 }))

        let plan = ActionPlanBuilder().planManualAction(
            action: .killTree,
            targets: [target],
            snapshot: snapshot,
            safeguards: RuleSafeguards(
                confirmBeforeAction: false,
                dryRunOnly: false,
                requiresSelection: true,
                cooldownSeconds: 0,
                blockForegroundApp: false,
                hiddenOnly: false
            )
        )

        XCTAssertTrue(plan.blockedReasons.isEmpty)
        XCTAssertEqual(plan.steps.map { $0.pid }, [902, 901, 900])
        XCTAssertTrue(plan.steps.allSatisfy { $0.kind == ActionStepKind.killProcess })
        XCTAssertEqual(plan.steps.last?.reason, "Kill-tree root for root.")
    }

    func testActionPlanBuilderProtectsFrontmostFamiliesAndHonorsHiddenOnly() throws {
        let start = Date(timeIntervalSince1970: 15_000)
        let root = makeAnchoredProcess(
            pid: 950,
            start: start,
            ppid: 1,
            executablePath: "/Applications/Browser.app/Contents/MacOS/Browser",
            basename: "Browser",
            bundleIdentifier: "com.example.browser",
            displayName: "Browser",
            runtimeKind: .app
        )
        let helper = makeAnchoredProcess(
            pid: 951,
            start: start.addingTimeInterval(1),
            ppid: 950,
            executablePath: "/Applications/Browser.app/Contents/Frameworks/Browser Helper.app/Contents/MacOS/Browser Helper",
            basename: "Browser Helper",
            bundleIdentifier: nil,
            displayName: "Browser Helper",
            runtimeKind: .browserHelper
        )
        let resolvedProcesses = ProcessRelationshipResolver().applying(to: [root, helper])
        let snapshot = DefaultSnapshotBuilder().buildSnapshot(
            timestamp: start.addingTimeInterval(2),
            processes: resolvedProcesses,
            groups: [],
            systemMetrics: SystemMetrics()
        )
        let target = try XCTUnwrap(snapshot.sortedProcesses.first(where: { $0.identity.pid == 950 }))
        let helperTarget = try XCTUnwrap(snapshot.sortedProcesses.first(where: { $0.identity.pid == 951 }))

        let frontmostPlan = ActionPlanBuilder().planManualAction(
            action: .killTree,
            targets: [target],
            snapshot: snapshot,
            safeguards: RuleSafeguards(
                confirmBeforeAction: false,
                dryRunOnly: false,
                requiresSelection: true,
                cooldownSeconds: 0,
                blockForegroundApp: true,
                hiddenOnly: false
            ),
            frontmostPID: 950,
            frontmostBundleIdentifier: "com.example.browser",
            frontmostAppBundlePath: "/Applications/Browser.app"
        )

        XCTAssertTrue(frontmostPlan.steps.isEmpty)
        XCTAssertEqual(frontmostPlan.blockedReasons.count, 2)
        XCTAssertTrue(frontmostPlan.blockedReasons.allSatisfy { $0.contains("frontmost application") })

        let unhiddenPlan = ActionPlanBuilder().planManualAction(
            action: .forceQuit,
            targets: [helperTarget],
            snapshot: snapshot,
            safeguards: RuleSafeguards(
                confirmBeforeAction: false,
                dryRunOnly: false,
                requiresSelection: true,
                cooldownSeconds: 0,
                blockForegroundApp: false,
                hiddenOnly: true
            )
        )
        XCTAssertEqual(unhiddenPlan.steps.count, 0)
        XCTAssertEqual(unhiddenPlan.blockedReasons, ["Blocked Browser Helper because the hidden-only safeguard requires a hidden application target."])

        let hiddenPlan = ActionPlanBuilder().planManualAction(
            action: .forceQuit,
            targets: [helperTarget],
            snapshot: snapshot,
            safeguards: RuleSafeguards(
                confirmBeforeAction: false,
                dryRunOnly: false,
                requiresSelection: true,
                cooldownSeconds: 0,
                blockForegroundApp: false,
                hiddenOnly: true
            ),
            hiddenAppBundlePaths: ["/Applications/Browser.app"]
        )
        XCTAssertTrue(hiddenPlan.blockedReasons.isEmpty)
        XCTAssertEqual(hiddenPlan.steps.map { $0.kind }, [ActionStepKind.forceQuitApplication])
    }

    func testMonitorActionServiceHonorsCooldownAndPersistsAuditTrail() throws {
        let start = Date(timeIntervalSince1970: 16_000)
        let process = makeProcess(pid: 999, start: start, ppid: 1, footprint: 4_096, name: "worker")
        let snapshot = DefaultSnapshotBuilder().buildSnapshot(
            timestamp: start.addingTimeInterval(1),
            processes: [process],
            groups: [],
            systemMetrics: SystemMetrics()
        )
        let rule = KillRule(
            name: "Cooldown Rule",
            matcher: .exactName("worker"),
            action: .notify,
            safeguards: RuleSafeguards(
                confirmBeforeAction: false,
                dryRunOnly: false,
                requiresSelection: true,
                cooldownSeconds: 30,
                blockForegroundApp: false,
                hiddenOnly: false
            ),
            trigger: RuleTrigger(kind: .manual)
        )
        let plan = ActionPlanBuilder().plan(
            rule: rule,
            matches: RuleEngine().matches(for: rule, in: snapshot),
            snapshot: snapshot
        )

        let temporaryDirectory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: temporaryDirectory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: temporaryDirectory) }

        let auditStore = JSONAuditStore(url: temporaryDirectory.appendingPathComponent("audit.json"))
        let executor = RecordingActionExecutor()
        let clock = TestClock(start: Date(timeIntervalSince1970: 20_000))
        let service = MonitorActionService(
            executor: executor,
            auditStore: auditStore,
            dateProvider: clock.now
        )

        let firstReport = service.execute(plan: plan, rule: rule, source: "manual", trigger: .manual, allowExecution: true)
        XCTAssertEqual(firstReport.outcomes.map(\.status), [.executed])
        XCTAssertEqual(executor.executedSteps.map(\.pid), [999])

        clock.advance(by: 10)
        let secondReport = service.execute(plan: plan, rule: rule, source: "manual", trigger: .manual, allowExecution: true)
        XCTAssertEqual(secondReport.outcomes.map(\.status), [.skipped])
        XCTAssertEqual(executor.executedSteps.map(\.pid), [999])

        let entries = try auditStore.loadEntries()
        XCTAssertEqual(entries.map(\.result), [.executed, .skipped])
        XCTAssertEqual(entries.map(\.requestedAction), [.notify, .notify])
    }

    // MARK: - Phase 6 Race/Churn Hardening Tests

    func testDiffWithEmptySnapshotsDoesNotCrash() {
        let baseTime = Date(timeIntervalSince1970: 20_000)
        let builder = DefaultSnapshotBuilder()
        let empty = builder.buildSnapshot(
            timestamp: baseTime,
            processes: [],
            groups: [],
            systemMetrics: SystemMetrics()
        )
        let withProcess = builder.buildSnapshot(
            timestamp: baseTime.addingTimeInterval(1),
            processes: [makeProcess(pid: 1, start: baseTime, footprint: 100)],
            groups: [],
            systemMetrics: SystemMetrics()
        )

        let diffFromEmpty = withProcess.diff(from: empty)
        XCTAssertEqual(diffFromEmpty.added.count, 1)
        XCTAssertEqual(diffFromEmpty.removed.count, 0)

        let diffToEmpty = empty.diff(from: withProcess)
        XCTAssertEqual(diffToEmpty.added.count, 0)
        XCTAssertEqual(diffToEmpty.removed.count, 1)

        let diffBothEmpty = empty.diff(from: empty)
        XCTAssertEqual(diffBothEmpty.added.count, 0)
        XCTAssertEqual(diffBothEmpty.removed.count, 0)
        XCTAssertEqual(diffBothEmpty.metricsChanged.count, 0)
    }

    func testParentTreeHandlesMissingParentGracefully() {
        let start = Date(timeIntervalSince1970: 21_000)
        let orphanWithBadParent = makeProcess(pid: 50, start: start, ppid: 9999, footprint: 100, name: "OrphanChild")
        let normalRoot = makeProcess(pid: 60, start: start.addingTimeInterval(1), ppid: 1, footprint: 200, name: "Normal")

        let forest = ParentTreeBuilder().buildForest(from: [orphanWithBadParent, normalRoot])

        XCTAssertEqual(forest.count, 2)
        let orphanNode = forest.first(where: { $0.process.identity.pid == 50 })
        XCTAssertNotNil(orphanNode)
        XCTAssertEqual(orphanNode?.disposition, .orphanRoot)
        XCTAssertTrue(orphanNode?.children.isEmpty ?? false)
    }

    func testApplicationGroupingWithStaleParentDoesNotCrash() {
        let start = Date(timeIntervalSince1970: 22_000)
        let processWithMissingParent = makeAnchoredProcess(
            pid: 70,
            start: start,
            ppid: 8888,
            executablePath: "/Applications/SomeApp.app/Contents/MacOS/SomeApp",
            basename: "SomeApp",
            bundleIdentifier: "com.example.someapp",
            displayName: "SomeApp",
            runtimeKind: .app
        )

        let groups = ApplicationGroupingStrategy().groups(for: [processWithMissingParent])
        XCTAssertFalse(groups.isEmpty)
        XCTAssertEqual(groups.first?.memberStableKeys, [processWithMissingParent.identity.stableKey])
    }

    func testRuntimeAnalyzerHandlesUnavailableLaunchContext() {
        let analyzer = RuntimeProcessAnalyzer()
        let process = ProcessSnapshot(
            identity: ProcessIdentity(
                pid: 80,
                startTime: Date(timeIntervalSince1970: 23_000),
                uid: 501,
                ppid: 1,
                pgid: 80,
                sessionId: 80,
                executablePath: "/usr/bin/java",
                basename: "java"
            ),
            presentation: ProcessPresentation(displayName: "java")
        )

        let analysisWithNilContext = analyzer.analyze(process: process, launchContext: nil)
        XCTAssertEqual(analysisWithNilContext.runtimeKind, .java)

        let analysisWithUnavailableContext = analyzer.analyze(
            process: process,
            launchContext: ProcessLaunchContext(
                commandLine: .unavailable(.exited),
                currentWorkingDirectory: .unavailable(.exited)
            )
        )
        XCTAssertEqual(analysisWithUnavailableContext.runtimeKind, .java)
        XCTAssertLessThanOrEqual(analysisWithUnavailableContext.namingConfidence.value, NamingConfidence.low.value)
    }

    func testHighChurnProcessTurnover() {
        let baseTime = Date(timeIntervalSince1970: 24_000)
        let builder = DefaultSnapshotBuilder()

        func makeChurnBatch(offset: Int, count: Int, time: Date) -> [ProcessSnapshot] {
            (0..<count).map { i in
                let pid = Int32(offset + i)
                return makeProcess(
                    pid: pid,
                    start: time.addingTimeInterval(Double(offset + i)),
                    ppid: 1,
                    footprint: Int64((offset + i) * 100),
                    name: "churn-\(offset + i)"
                )
            }
        }

        var currentProcesses = makeChurnBatch(offset: 1000, count: 200, time: baseTime)
        var previousSnapshot = builder.buildSnapshot(
            timestamp: baseTime,
            processes: currentProcesses,
            groups: [],
            systemMetrics: SystemMetrics()
        )

        for iteration in 0..<100 {
            let removeCount = 50
            let addOffset = 2000 + iteration * removeCount
            let time = baseTime.addingTimeInterval(Double(iteration + 1))

            currentProcesses.removeFirst(removeCount)
            currentProcesses.append(contentsOf: makeChurnBatch(offset: addOffset, count: removeCount, time: time))

            let currentSnapshot = builder.buildSnapshot(
                timestamp: time,
                processes: currentProcesses,
                groups: [],
                systemMetrics: SystemMetrics()
            )

            let diff = currentSnapshot.diff(from: previousSnapshot)
            XCTAssertEqual(diff.added.count, removeCount, "Iteration \(iteration)")
            XCTAssertEqual(diff.removed.count, removeCount, "Iteration \(iteration)")

            let forest = ParentTreeBuilder().buildForest(from: currentProcesses)
            XCTAssertEqual(forest.count, currentProcesses.count, "Iteration \(iteration)")

            let groups = ApplicationGroupingStrategy().groups(for: currentProcesses)
            XCTAssertEqual(groups.count, currentProcesses.count, "Iteration \(iteration)")

            previousSnapshot = currentSnapshot
        }
    }

    // MARK: - Phase 6 Watch List and Snapshot History Tests

    func testWatchListAddRemoveAndReconcile() {
        let baseTime = Date(timeIntervalSince1970: 28_000)
        let builder = DefaultSnapshotBuilder()
        let p1 = makeProcess(pid: 1, start: baseTime, footprint: 100)
        let p2 = makeProcess(pid: 2, start: baseTime.addingTimeInterval(1), footprint: 200)

        var watchList = WatchList()
        XCTAssertTrue(watchList.isEmpty)

        watchList.watch(stableKey: p1.identity.stableKey)
        watchList.watch(stableKey: p2.identity.stableKey)
        XCTAssertTrue(watchList.isWatched(stableKey: p1.identity.stableKey))
        XCTAssertTrue(watchList.isWatched(stableKey: p2.identity.stableKey))
        XCTAssertEqual(watchList.watchedStableKeys.count, 2)

        watchList.unwatch(stableKey: p1.identity.stableKey)
        XCTAssertFalse(watchList.isWatched(stableKey: p1.identity.stableKey))
        XCTAssertTrue(watchList.isWatched(stableKey: p2.identity.stableKey))

        let snapshotWithoutP2 = builder.buildSnapshot(
            timestamp: baseTime.addingTimeInterval(2),
            processes: [p1],
            groups: [],
            systemMetrics: SystemMetrics()
        )
        watchList.reconcile(with: snapshotWithoutP2)
        XCTAssertTrue(watchList.isEmpty)
    }

    func testSnapshotHistoryBufferPushAndAccess() {
        let baseTime = Date(timeIntervalSince1970: 29_000)
        let builder = DefaultSnapshotBuilder()

        var buffer = SnapshotHistoryBuffer(capacity: 3)
        XCTAssertNil(buffer.oldest)
        XCTAssertNil(buffer.newest)
        XCTAssertEqual(buffer.count, 0)

        let s1 = builder.buildSnapshot(timestamp: baseTime, processes: [], groups: [], systemMetrics: SystemMetrics(notes: ["s1"]))
        buffer.push(s1)
        XCTAssertEqual(buffer.count, 1)
        XCTAssertEqual(buffer.oldest?.systemMetrics.notes, ["s1"])
        XCTAssertEqual(buffer.newest?.systemMetrics.notes, ["s1"])

        let s2 = builder.buildSnapshot(timestamp: baseTime.addingTimeInterval(1), processes: [], groups: [], systemMetrics: SystemMetrics(notes: ["s2"]))
        buffer.push(s2)
        XCTAssertEqual(buffer.count, 2)
        XCTAssertEqual(buffer.oldest?.systemMetrics.notes, ["s1"])
        XCTAssertEqual(buffer.newest?.systemMetrics.notes, ["s2"])

        let s3 = builder.buildSnapshot(timestamp: baseTime.addingTimeInterval(2), processes: [], groups: [], systemMetrics: SystemMetrics(notes: ["s3"]))
        buffer.push(s3)
        XCTAssertEqual(buffer.count, 3)

        let s4 = builder.buildSnapshot(timestamp: baseTime.addingTimeInterval(3), processes: [], groups: [], systemMetrics: SystemMetrics(notes: ["s4"]))
        buffer.push(s4)
        XCTAssertEqual(buffer.count, 3)
        XCTAssertEqual(buffer.oldest?.systemMetrics.notes, ["s2"])
        XCTAssertEqual(buffer.newest?.systemMetrics.notes, ["s4"])
    }

    func testSnapshotHistoryBufferDiffFromOldest() {
        let baseTime = Date(timeIntervalSince1970: 30_000)
        let builder = DefaultSnapshotBuilder()

        var buffer = SnapshotHistoryBuffer(capacity: 10)
        XCTAssertNil(buffer.diffFromOldest())

        let p1 = makeProcess(pid: 1, start: baseTime, footprint: 100)
        buffer.push(builder.buildSnapshot(timestamp: baseTime, processes: [p1], groups: [], systemMetrics: SystemMetrics()))
        XCTAssertNil(buffer.diffFromOldest())

        let p2 = makeProcess(pid: 2, start: baseTime.addingTimeInterval(1), footprint: 200)
        let p1Updated = makeProcess(pid: 1, start: baseTime, footprint: 500)
        buffer.push(builder.buildSnapshot(timestamp: baseTime.addingTimeInterval(1), processes: [p1Updated, p2], groups: [], systemMetrics: SystemMetrics()))

        let diff = buffer.diffFromOldest()
        XCTAssertNotNil(diff)
        XCTAssertEqual(diff?.added.count, 1)
        XCTAssertEqual(diff?.removed.count, 0)
        XCTAssertEqual(diff?.metricsChanged.count, 1)
    }

    func testAppSnapshotDiffBiggestGrowthRanking() {
        let baseTime = Date(timeIntervalSince1970: 31_000)
        let builder = DefaultSnapshotBuilder()

        let p1 = makeProcess(pid: 1, start: baseTime, footprint: 100)
        let p2 = makeProcess(pid: 2, start: baseTime.addingTimeInterval(1), footprint: 200)
        let p3 = makeProcess(pid: 3, start: baseTime.addingTimeInterval(2), footprint: 300)

        let p1Grown = makeProcess(pid: 1, start: baseTime, footprint: 150)
        let p2Grown = makeProcess(pid: 2, start: baseTime.addingTimeInterval(1), footprint: 900)
        let p3Grown = makeProcess(pid: 3, start: baseTime.addingTimeInterval(2), footprint: 500)

        let previous = builder.buildSnapshot(timestamp: baseTime, processes: [p1, p2, p3], groups: [], systemMetrics: SystemMetrics())
        let current = builder.buildSnapshot(timestamp: baseTime.addingTimeInterval(3), processes: [p1Grown, p2Grown, p3Grown], groups: [], systemMetrics: SystemMetrics())

        let diff = current.diff(from: previous)
        let ranked = diff.biggestFootprintGrowth
        XCTAssertEqual(ranked.count, 3)
        XCTAssertEqual(ranked[0].stableKey, p2.identity.stableKey)
        XCTAssertEqual(ranked[1].stableKey, p3.identity.stableKey)
        XCTAssertEqual(ranked[2].stableKey, p1.identity.stableKey)
    }

    func testDiffMetricsChangedOnlyIncludesActualChanges() {
        let baseTime = Date(timeIntervalSince1970: 27_000)
        let builder = DefaultSnapshotBuilder()

        let p1 = makeProcess(pid: 1, start: baseTime, footprint: 100)
        let p2 = makeProcess(pid: 2, start: baseTime.addingTimeInterval(1), footprint: 200)
        let p1Same = makeProcess(pid: 1, start: baseTime, footprint: 100)
        let p2Changed = makeProcess(pid: 2, start: baseTime.addingTimeInterval(1), footprint: 999)

        let previous = builder.buildSnapshot(timestamp: baseTime, processes: [p1, p2], groups: [], systemMetrics: SystemMetrics())
        let current = builder.buildSnapshot(timestamp: baseTime.addingTimeInterval(2), processes: [p1Same, p2Changed], groups: [], systemMetrics: SystemMetrics())

        let diff = current.diff(from: previous)
        XCTAssertEqual(diff.added.count, 0)
        XCTAssertEqual(diff.removed.count, 0)
        XCTAssertEqual(diff.metricsChanged.count, 1)
        XCTAssertEqual(diff.metricsChanged.first?.current.footprintBytes, 999)
    }

    private func makeProcess(
        pid: Int32,
        start: Date,
        ppid: Int32 = 1,
        footprint: Int64,
        name: String? = nil
    ) -> ProcessSnapshot {
        let resolvedName = name ?? "process-\(pid)"
        return ProcessSnapshot(
            identity: ProcessIdentity(
                pid: pid,
                startTime: start,
                uid: 501,
                ppid: ppid,
                pgid: pid,
                sessionId: pid,
                executablePath: "/usr/bin/process-\(pid)",
                basename: resolvedName
            ),
            metrics: ProcessMetrics(footprintBytes: footprint),
            presentation: ProcessPresentation(displayName: resolvedName)
        )
    }

    private func makeCPUProcess(
        pid: Int32,
        start: Date,
        cpuUserTime: TimeInterval,
        cpuSystemTime: TimeInterval
    ) -> ProcessSnapshot {
        ProcessSnapshot(
            identity: ProcessIdentity(
                pid: pid,
                startTime: start,
                uid: 501,
                ppid: 1,
                pgid: pid,
                sessionId: pid,
                executablePath: "/usr/bin/process-\(pid)",
                basename: "process-\(pid)"
            ),
            metrics: ProcessMetrics(
                cpuUserTime: cpuUserTime,
                cpuSystemTime: cpuSystemTime
            ),
            presentation: ProcessPresentation(displayName: "process-\(pid)")
        )
    }

    private func makeAnchoredProcess(
        pid: Int32,
        start: Date,
        ppid: Int32,
        executablePath: String,
        basename: String,
        bundleIdentifier: String?,
        displayName: String,
        runtimeKind: RuntimeKind,
        subtitle: String? = nil
    ) -> ProcessSnapshot {
        ProcessSnapshot(
            identity: ProcessIdentity(
                pid: pid,
                startTime: start,
                uid: 501,
                ppid: ppid,
                pgid: pid,
                sessionId: pid,
                executablePath: executablePath,
                basename: basename,
                bundleIdentifier: bundleIdentifier
            ),
            metrics: ProcessMetrics(footprintBytes: Int64(pid * 10)),
            presentation: ProcessPresentation(
                displayName: displayName,
                subtitle: subtitle,
                runtimeKind: runtimeKind
            )
        )
    }

    private func flatten(node: ParentTreeNode) -> [String] {
        [node.process.identity.stableKey] + node.children.flatMap(flatten(node:))
    }

    private func availableWorkingDirectory(in launchContext: ProcessLaunchContext) -> String {
        switch launchContext.currentWorkingDirectory {
        case let .available(value):
            return value
        case .unavailable:
            XCTFail("Expected working directory to be available in the specimen.")
            return ""
        }
    }

    private func phase4ProjectRootInferrer() -> ProjectRootInferrer {
        let workingDirectories = Set(RuntimeNamingSpecimenCatalog.phase4.map { availableWorkingDirectory(in: $0.launchContext) })
        let packageJSONDirectories = Set(["node-script", "npm-dev", "pnpm-repo"])
        let gradleSettingsDirectories = Set(["gradle-daemon", "spring-boot"])

        let packageJSONPaths = Set(
            workingDirectories
                .filter { path in
                    packageJSONDirectories.contains(URL(fileURLWithPath: path).lastPathComponent)
                }
                .map { NSString.path(withComponents: [$0, "package.json"]) }
        )
        let workspacePaths = Set(
            workingDirectories
                .filter { URL(fileURLWithPath: $0).lastPathComponent == "pnpm-repo" }
                .map { NSString.path(withComponents: [$0, "pnpm-workspace.yaml"]) }
        )
        let gradleSettingsPaths = Set(
            workingDirectories
                .filter { path in
                    gradleSettingsDirectories.contains(URL(fileURLWithPath: path).lastPathComponent)
                }
                .map { NSString.path(withComponents: [$0, "settings.gradle.kts"]) }
        )

        return ProjectRootInferrer(
            pathStatusResolver: { rawPath in
                let path = URL(fileURLWithPath: rawPath).standardized.path
                if workingDirectories.contains(path) {
                    return ProjectRootPathStatus(exists: true, isDirectory: true)
                }
                if packageJSONPaths.contains(path) || workspacePaths.contains(path) || gradleSettingsPaths.contains(path) {
                    return ProjectRootPathStatus(exists: true, isDirectory: false)
                }
                return ProjectRootPathStatus(exists: false, isDirectory: false)
            }
        )
    }

    // MARK: - Phase 6 Task 4: Diagnostics Export

    func testDiagnosticsExporterCreatesAllFiles() throws {
        let start = Date()
        var processes: [ProcessSnapshot] = []
        for i in 0..<5 {
            let p = makeProcess(pid: Int32(100 + i), start: start, footprint: Int64(1_000_000 * (i + 1)), name: "proc-\(i)")
            processes.append(p)
        }
        let builder = DefaultSnapshotBuilder()
        let snapshot = builder.buildSnapshot(
            timestamp: start,
            processes: processes,
            groups: [],
            systemMetrics: SystemMetrics()
        )

        let rules = [KillRule(matcher: .exactName("proc-0"), action: .notify)]
        let entry = ActionAuditEntry(
            timestamp: start,
            source: "test",
            ruleID: nil,
            ruleName: "test-rule",
            trigger: nil,
            targetStableKey: processes[0].identity.stableKey,
            targetPID: 100,
            targetDisplayName: "proc-0",
            requestedAction: .notify,
            result: .executed,
            detail: "Test audit entry"
        )
        let audit = [entry]
        var watchList = WatchList()
        watchList.watch(stableKey: processes[0].identity.stableKey)

        let environment = DiagnosticsEnvironmentSummary(
            macOSVersion: "15.0",
            processCount: 5,
            thermalState: "nominal",
            memoryPressureState: "normal",
            appUptime: 120.0
        )

        let tmpDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("diagnostics-test-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: tmpDir) }

        try DiagnosticsExporter.export(
            snapshot: snapshot,
            rules: rules,
            auditEntries: audit,
            watchList: watchList,
            diff: nil,
            environment: environment,
            to: tmpDir
        )

        let expectedFiles = ["snapshot.json", "rules.json", "audit-log.json", "watch-list.json", "environment.json"]
        for file in expectedFiles {
            let fileURL = tmpDir.appendingPathComponent(file)
            XCTAssertTrue(
                FileManager.default.fileExists(atPath: fileURL.path),
                "Expected \(file) to exist in diagnostics bundle"
            )
            let data = try Data(contentsOf: fileURL)
            XCTAssertTrue(data.count > 2, "\(file) should contain valid JSON data")
        }

        // snapshot-diff.json should NOT exist since we passed nil
        XCTAssertFalse(FileManager.default.fileExists(atPath: tmpDir.appendingPathComponent("snapshot-diff.json").path))
    }
}

private final class RecordingActionExecutor: ActionExecutor {
    private(set) var executedSteps: [ActionPlanStep] = []

    func execute(step: ActionPlanStep) throws -> String {
        executedSteps.append(step)
        return "Executed \(step.kind.rawValue) for PID \(step.pid)."
    }
}

private final class TestClock: @unchecked Sendable {
    private let lock = NSLock()
    private var current: Date

    init(start: Date) {
        current = start
    }

    func now() -> Date {
        lock.lock()
        defer { lock.unlock() }
        return current
    }

    func advance(by interval: TimeInterval) {
        lock.lock()
        defer { lock.unlock() }
        current = current.addingTimeInterval(interval)
    }
}
