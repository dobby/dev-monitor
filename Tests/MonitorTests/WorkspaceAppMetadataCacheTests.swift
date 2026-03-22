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

    func testSelectionTotalsDeduplicateOverlappingApplicationGroupAndMemberSelections() {
        let snapshot = MockSnapshotCatalog.placeholderSnapshot
        let group = snapshot.applicationGroups[0]
        let rootStableKey = group.rootIdentity?.stableKey ?? group.memberStableKeys[0]

        var selectionState = SelectionState()
        selectionState.replace(with: [
            .group(kind: .application, groupID: group.groupId),
            .process(rootStableKey)
        ])

        let memberStableKeysByTarget: [SelectionTarget: Set<String>] = [
            .group(kind: .application, groupID: group.groupId): Set(group.memberStableKeys),
            .process(rootStableKey): Set([rootStableKey])
        ]

        let totals = SelectionTotalsCalculator().totals(
            selectionState: selectionState,
            snapshot: snapshot,
            visibleTargets: Set(memberStableKeysByTarget.keys),
            memberStableKeysByTarget: memberStableKeysByTarget
        )

        XCTAssertEqual(totals.selectedCount, 2)
        XCTAssertEqual(totals.footprint, .value("224 MB"))
        XCTAssertEqual(totals.cpu, .value("1.8%"))
    }

    func testHierarchicalSearchRetainsAncestorChain() throws {
        let root = OutlineRowModel(
            nodeID: "root",
            target: .process("root"),
            displayName: "Browser",
            subtitle: "PID 1",
            bundleIdentifier: "com.example.browser",
            pid: 1,
            iconLookupPath: nil,
            cpuPercent: 12,
            footprintBytes: 4_096,
            residentBytes: 2_048,
            diskReadBytes: nil,
            diskWriteBytes: nil,
            memberStableKeys: ["root", "child"],
            exclusiveMetrics: nil,
            explanationText: nil,
            children: [
                OutlineRowModel(
                    nodeID: "child",
                    target: .process("child"),
                    displayName: "Browser Helper",
                    subtitle: "renderer",
                    bundleIdentifier: nil,
                    pid: 2,
                    iconLookupPath: nil,
                    cpuPercent: 4,
                    footprintBytes: 2_048,
                    residentBytes: 1_024,
                    diskReadBytes: nil,
                    diskWriteBytes: nil,
                    memberStableKeys: ["child"],
                    exclusiveMetrics: nil,
                    explanationText: nil,
                    children: []
                )
            ]
        )

        var presentation = ProcessListPresentationState()
        presentation.searchQuery = "renderer"

        let visibleRows = presentation.visibleOutlineRows(from: [root], mode: .parentTree)
        let visibleRoot = try XCTUnwrap(visibleRows.first)

        XCTAssertEqual(visibleRows.count, 1)
        XCTAssertEqual(visibleRoot.displayName, "Browser")
        XCTAssertEqual(visibleRoot.children.map(\.displayName), ["Browser Helper"])
    }

    func testProcessListPresentationStateSeparatesFlatAndHierarchicalSortDefaults() {
        var presentation = ProcessListPresentationState()

        XCTAssertEqual(presentation.sortState(for: .flat), .default)
        XCTAssertEqual(presentation.sortState(for: .parentTree), .hierarchyDefault)
        XCTAssertEqual(presentation.sortState(for: .applicationGroups), .hierarchyDefault)
        XCTAssertEqual(presentation.sortState(for: .runtimeGroups), .hierarchyDefault)

        presentation.setSortState(ProcessSortState(field: .cpu, ascending: false), for: .flat)
        presentation.setSortState(ProcessSortState(field: .pid, ascending: true), for: .parentTree)

        XCTAssertEqual(presentation.sortState(for: .flat), ProcessSortState(field: .cpu, ascending: false))
        XCTAssertEqual(presentation.sortState(for: .parentTree), ProcessSortState(field: .pid, ascending: true))
        XCTAssertEqual(presentation.sortState(for: .applicationGroups), .hierarchyDefault)
    }

    func testHierarchicalModesDefaultToStableNameOrdering() {
        let alpha = makeOutlineRow(nodeID: "alpha", displayName: "Alpha", pid: 10, footprintBytes: 1_024)
        let beta = makeOutlineRow(nodeID: "beta", displayName: "Beta", pid: 11, footprintBytes: 8_192)

        let visibleRows = ProcessListPresentationState().visibleOutlineRows(
            from: [beta, alpha],
            mode: .parentTree
        )

        XCTAssertEqual(visibleRows.map(\.displayName), ["Alpha", "Beta"])
    }

    func testOutlineExpansionStateRestoresCollapsedBranchesAfterSearch() {
        var expansionState = OutlineExpansionState()
        let rows = [makeExpandableOutlineTree()]
        let validNodeIDs = Set(["root", "child", "grandchild"])

        let initialExpansion = expansionState.expansionTargetNodeIDs(
            for: .parentTree,
            visibleRows: rows,
            validNodeIDs: validNodeIDs,
            rootNodeIDs: ["root"],
            isSearchActive: false
        )
        XCTAssertEqual(initialExpansion, Set(["root"]))

        expansionState.recordExpanded("child", in: .parentTree)
        let expandedChild = expansionState.expansionTargetNodeIDs(
            for: .parentTree,
            visibleRows: rows,
            validNodeIDs: validNodeIDs,
            rootNodeIDs: ["root"],
            isSearchActive: false
        )
        XCTAssertEqual(expandedChild, Set(["root", "child"]))

        expansionState.recordCollapsed("child", in: .parentTree)
        let searchExpansion = expansionState.expansionTargetNodeIDs(
            for: .parentTree,
            visibleRows: rows,
            validNodeIDs: validNodeIDs,
            rootNodeIDs: ["root"],
            isSearchActive: true
        )
        XCTAssertEqual(searchExpansion, Set(["root", "child"]))

        let restoredExpansion = expansionState.expansionTargetNodeIDs(
            for: .parentTree,
            visibleRows: rows,
            validNodeIDs: validNodeIDs,
            rootNodeIDs: ["root"],
            isSearchActive: false
        )
        XCTAssertEqual(restoredExpansion, Set(["root"]))
    }

    func testRuntimeGroupSelectionsPersistAndDropWhenGroupDisappears() throws {
        let snapshot = makeRuntimeGroupingSnapshot()
        let runtimeGroup = try XCTUnwrap(snapshot.runtimeGroups.first(where: { $0.displayName == "NPM Dev" }))
        let runtimeTarget = SelectionTarget.group(kind: .runtime, groupID: runtimeGroup.groupId)

        var selectionState = SelectionState()
        selectionState.replace(with: [runtimeTarget])
        selectionState.reconcile(with: snapshot)
        XCTAssertEqual(selectionState.selectedTargets, Set([runtimeTarget]))

        let filteredSnapshot = DefaultSnapshotBuilder().buildSnapshot(
            timestamp: snapshot.timestamp.addingTimeInterval(1),
            processes: snapshot.sortedProcesses.filter { !runtimeGroup.memberStableKeys.contains($0.identity.stableKey) },
            groups: snapshot.runtimeGroups.filter { $0.groupId != runtimeGroup.groupId },
            systemMetrics: SystemMetrics()
        )
        selectionState.reconcile(with: filteredSnapshot)
        XCTAssertTrue(selectionState.selectedTargets.isEmpty)
    }

    func testRuntimeGroupTotalsDeduplicateGroupAndMemberSelections() throws {
        let snapshot = makeRuntimeGroupingSnapshot()
        let runtimeGroup = try XCTUnwrap(snapshot.runtimeGroups.first(where: { $0.displayName == "NPM Dev" }))
        let memberStableKey = try XCTUnwrap(runtimeGroup.memberStableKeys.first)

        var selectionState = SelectionState()
        selectionState.replace(with: [
            .group(kind: .runtime, groupID: runtimeGroup.groupId),
            .process(memberStableKey)
        ])

        let memberStableKeysByTarget: [SelectionTarget: Set<String>] = [
            .group(kind: .runtime, groupID: runtimeGroup.groupId): Set(runtimeGroup.memberStableKeys),
            .process(memberStableKey): Set([memberStableKey])
        ]
        let totals = SelectionTotalsCalculator().totals(
            selectionState: selectionState,
            snapshot: snapshot,
            visibleTargets: Set(memberStableKeysByTarget.keys),
            memberStableKeysByTarget: memberStableKeysByTarget
        )

        let expectedFootprint = ByteCountFormatter.string(
            fromByteCount: runtimeGroup.inclusiveMetrics.footprintBytes ?? 0,
            countStyle: .memory
        )
        XCTAssertEqual(totals.selectedCount, 2)
        XCTAssertEqual(totals.footprint, .value(expectedFootprint))
    }

    func testRuntimeGroupModeIsEnabled() {
        XCTAssertTrue(SidebarViewMode.runtimeGroups.isEnabled)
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

    private func makeRuntimeGroupingSnapshot() -> AppSnapshot {
        let analyzer = RuntimeProcessAnalyzer()
        let inferrer = ProjectRootInferrer()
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
        let enrichedProcesses = RuntimeNamingSpecimenCatalog.phase4.map { specimen in
            (analyses[specimen.process.identity.stableKey] ?? analyzer.analyze(process: specimen.process))
                .applying(to: specimen.process)
        }
        let runtimeGroups = RuntimeGroupingStrategy().groups(
            for: enrichedProcesses,
            analysesByStableKey: analyses
        )

        return DefaultSnapshotBuilder().buildSnapshot(
            timestamp: Date(timeIntervalSince1970: 12_000),
            processes: enrichedProcesses,
            groups: runtimeGroups,
            systemMetrics: SystemMetrics()
        )
    }

    private func makeOutlineRow(
        nodeID: String,
        displayName: String,
        pid: Int32,
        footprintBytes: Int64
    ) -> OutlineRowModel {
        OutlineRowModel(
            nodeID: nodeID,
            target: .process(nodeID),
            displayName: displayName,
            subtitle: "PID \(pid)",
            bundleIdentifier: nil,
            pid: pid,
            iconLookupPath: nil,
            cpuPercent: nil,
            footprintBytes: footprintBytes,
            residentBytes: nil,
            diskReadBytes: nil,
            diskWriteBytes: nil,
            memberStableKeys: [nodeID],
            exclusiveMetrics: nil,
            explanationText: nil,
            children: []
        )
    }

    private func makeExpandableOutlineTree() -> OutlineRowModel {
        OutlineRowModel(
            nodeID: "root",
            target: .process("root"),
            displayName: "Root",
            subtitle: "PID 1",
            bundleIdentifier: nil,
            pid: 1,
            iconLookupPath: nil,
            cpuPercent: nil,
            footprintBytes: 3_072,
            residentBytes: nil,
            diskReadBytes: nil,
            diskWriteBytes: nil,
            memberStableKeys: ["root", "child", "grandchild"],
            exclusiveMetrics: nil,
            explanationText: nil,
            children: [
                OutlineRowModel(
                    nodeID: "child",
                    target: .process("child"),
                    displayName: "Child",
                    subtitle: "PID 2",
                    bundleIdentifier: nil,
                    pid: 2,
                    iconLookupPath: nil,
                    cpuPercent: nil,
                    footprintBytes: 2_048,
                    residentBytes: nil,
                    diskReadBytes: nil,
                    diskWriteBytes: nil,
                    memberStableKeys: ["child", "grandchild"],
                    exclusiveMetrics: nil,
                    explanationText: nil,
                    children: [
                        OutlineRowModel(
                            nodeID: "grandchild",
                            target: .process("grandchild"),
                            displayName: "Grandchild",
                            subtitle: "PID 3",
                            bundleIdentifier: nil,
                            pid: 3,
                            iconLookupPath: nil,
                            cpuPercent: nil,
                            footprintBytes: 1_024,
                            residentBytes: nil,
                            diskReadBytes: nil,
                            diskWriteBytes: nil,
                            memberStableKeys: ["grandchild"],
                            exclusiveMetrics: nil,
                            explanationText: nil,
                            children: []
                        )
                    ]
                )
            ]
        )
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
        let group = GroupSnapshot(
            groupId: "test-group",
            groupKind: .application,
            displayName: "Test Group",
            memberIdentities: [processA.identity, processB.identity],
            inclusiveMetrics: ProcessMetrics(footprintBytes: 300)
        )

        let snapshotWithAll = builder.buildSnapshot(
            timestamp: baseTime,
            processes: [processA, processB, processC],
            groups: [group],
            systemMetrics: SystemMetrics()
        )

        var selection = SelectionState()
        selection.replace(with: [
            .process(processA.identity.stableKey),
            .process(processB.identity.stableKey),
            .group(kind: .application, groupID: "test-group")
        ])
        XCTAssertEqual(selection.selectedTargets.count, 3)

        selection.reconcile(with: snapshotWithAll)
        XCTAssertEqual(selection.selectedTargets.count, 3)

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
        XCTAssertFalse(selection.selectedTargets.contains(.group(kind: .application, groupID: "test-group")))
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
