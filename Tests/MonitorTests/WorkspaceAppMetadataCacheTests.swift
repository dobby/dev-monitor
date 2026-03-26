import Foundation
import XCTest
@testable import MonitorApp
import MonitorCore
import MonitorFixtures

private struct FixtureWorkspaceApplication: WorkspaceAppMetadataSource {
    let processIdentifier: Int32
    let localizedName: String?
    let bundleIdentifier: String?
    let bundleURL: URL?
    let executableURL: URL?
}

@MainActor
final class WorkspaceAppMetadataCacheTests: XCTestCase {
    func testSeedAndReconcileUseOnlyWorkspaceMetadataFields() {
        let cache = WorkspaceAppMetadataCache(seedImmediately: false, observeImmediately: false)

        let bundleURL = URL(fileURLWithPath: "/Applications/Fixture App.app")
        let executableURL = bundleURL.appendingPathComponent("Contents/MacOS/Fixture App")
        let fixture = FixtureWorkspaceApplication(
            processIdentifier: 321,
            localizedName: "Fixture App",
            bundleIdentifier: "com.example.fixture",
            bundleURL: bundleURL,
            executableURL: executableURL
        )

        cache.seed(from: [fixture])

        XCTAssertEqual(cache.trackedCount, 1)
        let seeded = cache.metadata(for: 321)
        XCTAssertEqual(seeded?.localizedName, "Fixture App")
        XCTAssertEqual(seeded?.bundleIdentifier, "com.example.fixture")
        XCTAssertEqual(seeded?.bundleURL, bundleURL)
        XCTAssertEqual(seeded?.executableURL, executableURL)
        XCTAssertEqual(seeded?.iconToken, "bundle-id:com.example.fixture")

        let identity = ProcessIdentity(
            pid: 321,
            startTime: Date(timeIntervalSince1970: 1000),
            uid: 501,
            ppid: 1,
            pgid: 321,
            sessionId: 501,
            executablePath: executableURL.path,
            basename: "Fixture App"
        )
        let snapshot = ProcessSnapshot(
            identity: identity,
            presentation: ProcessPresentation(displayName: "Fixture App")
        )

        cache.reconcile(with: [snapshot])

        XCTAssertEqual(cache.resolvedCount, 1)
        XCTAssertEqual(cache.metadata(for: identity)?.localizedName, "Fixture App")
        XCTAssertEqual(cache.appMetadataByStableKey()[identity.stableKey]?.bundleIdentifier, "com.example.fixture")
        XCTAssertEqual(cache.summary(limit: 4).previewNames, ["Fixture App"])
    }

    func testSelectionStateKeepsHiddenSelectionAcrossFilterAndDropsExitedRows() {
        let snapshot = MockSnapshotCatalog.placeholderSnapshot
        let initialRows = visibleFlatRows(snapshot)
        XCTAssertGreaterThanOrEqual(initialRows.count, 2)

        var selectionState = SelectionState()
        selectionState.applyVisibleSelection(
            Set([initialRows[0].target, initialRows[1].target]),
            visibleTargets: Set(initialRows.map(\.target))
        )

        var filteredPresentation = ProcessListPresentationState()
        filteredPresentation.searchQuery = "dev monitor"
        let filteredRows = filteredPresentation.visibleFlatRows(
            from: filteredPresentation.allFlatRows(from: snapshot)
        )

        XCTAssertEqual(selectionState.visibleSelection(in: Set(filteredRows.map(\.target))), Set([initialRows[0].target]))
        XCTAssertEqual(selectionState.hiddenSelectionCount(in: Set(filteredRows.map(\.target))), 1)

        let nextSnapshot = DefaultSnapshotBuilder().buildSnapshot(
            timestamp: snapshot.timestamp.addingTimeInterval(1),
            processes: [MockSnapshotCatalog.placeholderProcesses[0], MockSnapshotCatalog.placeholderProcesses[2]],
            groups: [],
            systemMetrics: SystemMetrics()
        )

        selectionState.reconcile(with: nextSnapshot)
        XCTAssertEqual(selectionState.selectedTargets, Set([initialRows[0].target]))
    }

    func testSelectionTotalsMarkPartialAndUnavailableMetrics() throws {
        let snapshot = makeMetricsSnapshot()
        let rows = visibleFlatRows(snapshot)
        let memberStableKeysByTarget = Dictionary(uniqueKeysWithValues: rows.map { ($0.target, Set([$0.stableKey])) })

        var selectionState = SelectionState()
        selectionState.applyVisibleSelection(
            Set(rows.map(\.target)),
            visibleTargets: Set(rows.map(\.target))
        )

        let totals = SelectionTotalsCalculator().totals(
            selectionState: selectionState,
            snapshot: snapshot,
            visibleTargets: Set(rows.map(\.target)),
            memberStableKeysByTarget: memberStableKeysByTarget
        )

        XCTAssertEqual(totals.selectedCount, 2)
        if case .value = totals.footprint {
        } else {
            XCTFail("Expected footprint totals to be fully available.")
        }

        if case .partial = totals.resident {
        } else {
            XCTFail("Expected resident totals to be partial.")
        }

        if case .partial = totals.cpu {
        } else {
            XCTFail("Expected CPU totals to be partial.")
        }

        let partialRow = try XCTUnwrap(rows.first(where: { $0.displayName == "Partial" }))

        var unavailableSelection = SelectionState()
        unavailableSelection.applyVisibleSelection(
            Set([partialRow.target]),
            visibleTargets: Set(rows.map(\.target))
        )

        let unavailableTotals = SelectionTotalsCalculator().totals(
            selectionState: unavailableSelection,
            snapshot: snapshot,
            visibleTargets: Set(rows.map(\.target)),
            memberStableKeysByTarget: memberStableKeysByTarget
        )

        XCTAssertEqual(unavailableTotals.resident, SelectionMetricDisplay.unavailable)
        XCTAssertEqual(unavailableTotals.cpu, SelectionMetricDisplay.unavailable)
    }

    func testRefreshPauseStateReplaysOnlyLatestPendingOutput() {
        var pauseState = RefreshPauseState()
        let first = makeOutput(timestamp: 1_000)
        let second = makeOutput(timestamp: 2_000)

        XCTAssertNil(pauseState.setPaused(true))
        XCTAssertNil(pauseState.receive(first))
        XCTAssertNil(pauseState.receive(second))
        XCTAssertTrue(pauseState.hasPendingOutput)

        let resumed = pauseState.setPaused(false)
        XCTAssertEqual(resumed?.snapshot.timestamp, second.snapshot.timestamp)
        XCTAssertFalse(pauseState.hasPendingOutput)
    }


    func testRulesCoordinatorHandlesTriggersConservativelyAndLogsAuditEntries() throws {
        let start = Date(timeIntervalSince1970: 13_000)
        let snapshot = DefaultSnapshotBuilder().buildSnapshot(
            timestamp: start.addingTimeInterval(1),
            processes: [
                ProcessSnapshot(
                    identity: ProcessIdentity(
                        pid: 7_700,
                        startTime: start,
                        uid: 501,
                        ppid: 1,
                        pgid: 7_700,
                        sessionId: 7_700,
                        executablePath: "/usr/local/bin/memory-hog",
                        basename: "memory-hog"
                    ),
                    metrics: ProcessMetrics(footprintBytes: 150_000_000),
                    presentation: ProcessPresentation(
                        displayName: "Memory Hog Fixture",
                        runtimeKind: .genericCLI
                    )
                )
            ],
            groups: [],
            systemMetrics: SystemMetrics(memoryPressureState: "critical")
        )
        let temporaryDirectory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: temporaryDirectory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: temporaryDirectory) }

        let ruleStore = JSONRuleStore(url: temporaryDirectory.appendingPathComponent("rules.json"))
        let auditStore = JSONAuditStore(url: temporaryDirectory.appendingPathComponent("audit.json"))
        let rule = KillRule(
            name: "Critical Footprint Rule",
            matcher: .minimumFootprintBytes(120_000_000),
            action: .killTree,
            safeguards: RuleSafeguards(
                confirmBeforeAction: true,
                dryRunOnly: false,
                requiresSelection: false,
                cooldownSeconds: 30,
                blockForegroundApp: true,
                hiddenOnly: false
            ),
            trigger: RuleTrigger(kind: .memoryPressureCritical)
        )
        try ruleStore.saveRules([rule])

        let executor = TriggerRecordingActionExecutor()
        let coordinator = RulesCoordinator(
            initialSnapshot: snapshot,
            ruleStore: ruleStore,
            auditStore: auditStore,
            actionService: MonitorActionService(
                executor: executor,
                auditStore: auditStore
            ),
            frontmostApplicationSnapshotProvider: { .empty },
            currentAppPIDProvider: { nil },
            hiddenApplicationSnapshotProvider: { .empty }
        )
        coordinator.load()
        coordinator.updateSnapshot(snapshot)

        let reports = coordinator.handleTrigger(
            kind: .memoryPressureCritical,
            detail: "Synthetic trigger for tests."
        )

        XCTAssertFalse(reports.isEmpty)
        XCTAssertTrue(reports.flatMap(\.outcomes).allSatisfy { $0.status == .planned })
        XCTAssertTrue(executor.executedSteps.isEmpty)
        XCTAssertFalse(coordinator.auditEntries.isEmpty)
        XCTAssertTrue(coordinator.auditEntries.allSatisfy { $0.trigger == .memoryPressureCritical })
        XCTAssertTrue(coordinator.lastStatusMessage?.contains("conservative trigger actions") == true)
    }

    func testSystemTriggerMonitorSimulationInvokesObserver() {
        let monitor = SystemTriggerMonitor()
        var observedTrigger: RuleTriggerKind?
        var observedDetail: String?

        monitor.onTrigger = { trigger, detail in
            observedTrigger = trigger
            observedDetail = detail
        }

        monitor.simulateTrigger(.thermalCritical, detail: "Synthetic thermal event.")

        XCTAssertEqual(observedTrigger, .thermalCritical)
        XCTAssertEqual(observedDetail, "Synthetic thermal event.")
    }

    private func makeMetricsSnapshot() -> AppSnapshot {
        let start = Date(timeIntervalSince1970: 9_000)
        let fullMetrics = ProcessSnapshot(
            identity: ProcessIdentity(
                pid: 10,
                startTime: start,
                uid: 501,
                ppid: 1,
                pgid: 10,
                sessionId: 10,
                executablePath: "/usr/bin/full",
                basename: "full"
            ),
            metrics: ProcessMetrics(
                cpuPercent: 25,
                footprintBytes: 1_024,
                residentBytes: 512
            ),
            presentation: ProcessPresentation(displayName: "Full")
        )
        let partialMetrics = ProcessSnapshot(
            identity: ProcessIdentity(
                pid: 11,
                startTime: start.addingTimeInterval(1),
                uid: 501,
                ppid: 1,
                pgid: 11,
                sessionId: 11,
                executablePath: "/usr/bin/partial",
                basename: "partial"
            ),
            metrics: ProcessMetrics(
                footprintBytes: 2_048
            ),
            presentation: ProcessPresentation(displayName: "Partial")
        )

        return DefaultSnapshotBuilder().buildSnapshot(
            timestamp: start.addingTimeInterval(2),
            processes: [fullMetrics, partialMetrics],
            groups: [],
            systemMetrics: SystemMetrics()
        )
    }

    private func makeOutput(timestamp: TimeInterval) -> LiveSnapshotOutput {
        let snapshot = DefaultSnapshotBuilder().buildSnapshot(
            timestamp: Date(timeIntervalSince1970: timestamp),
            processes: [],
            groups: [],
            systemMetrics: SystemMetrics()
        )
        return LiveSnapshotOutput(
            snapshot: snapshot,
            sampledProcessCount: 0,
            metadataSummary: WorkspaceAppMetadataSummary(trackedCount: 0, resolvedCount: 0, previewNames: [])
        )
    }

    private func visibleFlatRows(_ snapshot: AppSnapshot) -> [ProcessRowModel] {
        let presentation = ProcessListPresentationState()
        return presentation.visibleFlatRows(from: presentation.allFlatRows(from: snapshot))
    }

    // MARK: - Phase 6 Selection Hardening Tests

    func testSelectionReconcileRemovesStaleTargets() {
        let baseTime = Date(timeIntervalSince1970: 40_000)
        let builder = DefaultSnapshotBuilder()
        let processA = ProcessSnapshot(
            identity: ProcessIdentity(pid: 10, startTime: baseTime, uid: 501, ppid: 1, pgid: 10, sessionId: 10, executablePath: "/usr/bin/a", basename: "a"),
            metrics: ProcessMetrics(footprintBytes: 100),
            presentation: ProcessPresentation(displayName: "A")
        )
        let processB = ProcessSnapshot(
            identity: ProcessIdentity(pid: 20, startTime: baseTime, uid: 501, ppid: 1, pgid: 20, sessionId: 20, executablePath: "/usr/bin/b", basename: "b"),
            metrics: ProcessMetrics(footprintBytes: 200),
            presentation: ProcessPresentation(displayName: "B")
        )
        let processC = ProcessSnapshot(
            identity: ProcessIdentity(pid: 30, startTime: baseTime, uid: 501, ppid: 1, pgid: 30, sessionId: 30, executablePath: "/usr/bin/c", basename: "c"),
            metrics: ProcessMetrics(footprintBytes: 300),
            presentation: ProcessPresentation(displayName: "C")
        )
        let snapshotWithAll = builder.buildSnapshot(
            timestamp: baseTime,
            processes: [processA, processB, processC],
            groups: [],
            systemMetrics: SystemMetrics()
        )

        var selection = SelectionState()
        selection.replace(with: [
            .process(processA.identity.stableKey),
            .process(processB.identity.stableKey)
        ])
        XCTAssertEqual(selection.selectedTargets.count, 2)

        selection.reconcile(with: snapshotWithAll)
        XCTAssertEqual(selection.selectedTargets.count, 2)

        let snapshotWithoutB = builder.buildSnapshot(
            timestamp: baseTime.addingTimeInterval(1),
            processes: [processA, processC],
            groups: [],
            systemMetrics: SystemMetrics()
        )

        selection.reconcile(with: snapshotWithoutB)
        XCTAssertEqual(selection.selectedTargets.count, 1)
        XCTAssertTrue(selection.selectedTargets.contains(.process(processA.identity.stableKey)))
        XCTAssertFalse(selection.selectedTargets.contains(.process(processB.identity.stableKey)))
    }

    func testSelectionStressUnderRapidChurn() {
        let baseTime = Date(timeIntervalSince1970: 41_000)
        let builder = DefaultSnapshotBuilder()

        for round in 0..<50 {
            let time = baseTime.addingTimeInterval(Double(round))
            let processes = (0..<20).map { i -> ProcessSnapshot in
                let pid = Int32(round * 20 + i)
                return ProcessSnapshot(
                    identity: ProcessIdentity(pid: pid, startTime: time.addingTimeInterval(Double(i)), uid: 501, ppid: 1, pgid: pid, sessionId: pid, executablePath: "/usr/bin/s-\(pid)", basename: "s-\(pid)"),
                    metrics: ProcessMetrics(footprintBytes: Int64(i * 100)),
                    presentation: ProcessPresentation(displayName: "s-\(pid)")
                )
            }
            let snapshot = builder.buildSnapshot(
                timestamp: time,
                processes: processes,
                groups: [],
                systemMetrics: SystemMetrics()
            )

            var selection = SelectionState()
            let visibleTargets = Set(processes.map { SelectionTarget.process($0.identity.stableKey) })
            let selectedSubset = Set(processes.prefix(5).map { SelectionTarget.process($0.identity.stableKey) })
            selection.applyVisibleSelection(selectedSubset, visibleTargets: visibleTargets)
            XCTAssertEqual(selection.selectedTargets.count, 5, "Round \(round)")

            let nextProcesses = Array(processes.dropFirst(10))
            let nextSnapshot = builder.buildSnapshot(
                timestamp: time.addingTimeInterval(0.5),
                processes: nextProcesses,
                groups: [],
                systemMetrics: SystemMetrics()
            )
            selection.reconcile(with: nextSnapshot)

            for target in selection.selectedTargets {
                if case let .process(stableKey) = target {
                    XCTAssertTrue(
                        nextSnapshot.sortedProcesses.contains(where: { $0.identity.stableKey == stableKey }),
                        "Round \(round): selection contains stale key \(stableKey)"
                    )
                }
            }
        }
    }
}

private final class TriggerRecordingActionExecutor: ActionExecutor {
    private(set) var executedSteps: [ActionPlanStep] = []

    func execute(step: ActionPlanStep) throws -> String {
        executedSteps.append(step)
        return "Executed \(step.kind.rawValue) for PID \(step.pid)."
    }
}
