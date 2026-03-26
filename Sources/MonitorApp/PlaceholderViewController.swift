import AppKit
import MonitorCore

final class PlaceholderViewController: NSSplitViewController {
    private let snapshotFeed: SnapshotFeed
    private let launchContextProvider: ProcessLaunchContextProvider
    private let rulesCoordinator: RulesCoordinator
    private let launchContextQueue = DispatchQueue(label: "com.eli.devmonitor.launch-context", qos: .utility)
    private let sidebarController = SidebarViewController()
    private let processListController = ProcessListViewController()
    private let inspectorController = InspectorViewController()
    private lazy var rulesWindowController = RulesWindowController(rulesCoordinator: rulesCoordinator)

    private var currentOutput: LiveSnapshotOutput
    private var filterState = ProcessFilterState()
    private var selectionState = SelectionState()
    private var presentationState = ProcessListPresentationState()
    private(set) var watchList = WatchList()
    private var snapshotHistory = SnapshotHistoryBuffer(capacity: 60)
    private var pauseState = RefreshPauseState()
    private var launchContextCache: [String: ProcessLaunchContext] = [:]
    private var loadingLaunchContextStableKey: String?
    private var lastFeedError: String?
    private var lastActionStatusMessage: String?
    private let totalsCalculator = SelectionTotalsCalculator()
    private var currentMemberStableKeysByTarget: [SelectionTarget: Set<String>] = [:]
    private var currentVisibleTargets: Set<SelectionTarget> = []
    private var currentDescriptors: [SelectionTarget: BrowserSelectionDescriptor] = [:]

    init(
        initialOutput: LiveSnapshotOutput,
        snapshotFeed: SnapshotFeed,
        launchContextProvider: ProcessLaunchContextProvider,
        rulesCoordinator: RulesCoordinator
    ) {
        self.currentOutput = initialOutput
        self.snapshotFeed = snapshotFeed
        self.launchContextProvider = launchContextProvider
        self.rulesCoordinator = rulesCoordinator
        super.init(nibName: nil, bundle: nil)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func viewDidLoad() {
        super.viewDidLoad()

        configureSplitView()
        configureDelegates()
        configureFeed()
        applyOutput(currentOutput)
    }

    private func configureSplitView() {
        splitView.autosaveName = "DevMonitorMainSplitView"

        let sidebarItem = NSSplitViewItem(viewController: sidebarController)
        sidebarItem.minimumThickness = 190
        sidebarItem.maximumThickness = 240
        sidebarItem.canCollapse = false

        let contentItem = NSSplitViewItem(viewController: processListController)
        contentItem.minimumThickness = 520
        contentItem.canCollapse = false

        let inspectorItem = NSSplitViewItem(viewController: inspectorController)
        inspectorItem.minimumThickness = 320
        inspectorItem.maximumThickness = 420
        inspectorItem.canCollapse = false

        addSplitViewItem(sidebarItem)
        addSplitViewItem(contentItem)
        addSplitViewItem(inspectorItem)
    }

    private func configureDelegates() {
        sidebarController.delegate = self
        processListController.delegate = self
        inspectorController.delegate = self
    }

    private func configureFeed() {
        snapshotFeed.onSnapshot = { [weak self] output in
            self?.receive(output: output)
        }
        snapshotFeed.onError = { [weak self] error in
            self?.receiveFeedError(error)
        }
    }

    private func receive(output: LiveSnapshotOutput) {
        if let outputToApply = pauseState.receive(output) {
            applyOutput(outputToApply)
            return
        }

        rebuildList()
    }

    private func receiveFeedError(_ error: Error) {
        lastFeedError = error.localizedDescription
        rebuildList()
    }

    private func applyOutput(_ output: LiveSnapshotOutput) {
        currentOutput = output
        snapshotHistory.push(output.snapshot)
        watchList.reconcile(with: output.snapshot)
        rulesCoordinator.updateSnapshot(output.snapshot)
        selectionState.reconcile(with: output.snapshot)
        lastFeedError = nil

        if let loadingLaunchContextStableKey,
           !selectionState.selectedTargets.contains(.process(loadingLaunchContextStableKey)) {
            self.loadingLaunchContextStableKey = nil
        }

        rebuildList()
        refreshInspector()
        requestLaunchContextIfNeeded()
        updateFeedPrioritizedKeys()
    }

    // MARK: - Rebuild Pipeline

    private func rebuildList() {
        let snapshot = currentOutput.snapshot

        // Build flat rows with parent display names
        var allRows = presentationState.allFlatRows(from: snapshot)
        let parentNamesByStableKey = buildParentNameLookup(snapshot: snapshot)
        for i in allRows.indices {
            allRows[i].parentDisplayName = parentNamesByStableKey[allRows[i].stableKey]
        }

        // Apply filters
        let filteredRows = applyFilters(allRows, filter: filterState)

        // Apply search
        let visibleRows = presentationState.visibleFlatRows(from: filteredRows)

        // Build descriptors and member maps
        let descriptors = Dictionary(uniqueKeysWithValues: allRows.compactMap { row in
            snapshot.process(stableKey: row.stableKey).map { (row.target, BrowserSelectionDescriptor.process($0)) }
        })
        let memberStableKeysByTarget = Dictionary(uniqueKeysWithValues: allRows.map { ($0.target, Set([$0.stableKey])) })
        let visibleTargets = Set(visibleRows.map(\.target))

        currentMemberStableKeysByTarget = memberStableKeysByTarget
        currentVisibleTargets = visibleTargets
        currentDescriptors = descriptors

        if selectionState.selectedTargets.isEmpty, let firstTarget = visibleRows.first?.target {
            selectionState.replace(with: Set([firstTarget]))
        }

        let totals = totalsCalculator.totals(
            selectionState: selectionState,
            snapshot: snapshot,
            visibleTargets: visibleTargets,
            memberStableKeysByTarget: memberStableKeysByTarget
        )
        let visibleSelection = selectionState.visibleSelection(in: visibleTargets)
        let statusMessage = makeStatusMessage()

        processListController.render(
            ProcessListRenderState(
                title: "Processes",
                searchQuery: presentationState.searchQuery,
                sortState: presentationState.sortState,
                content: visibleRows,
                visibleTargets: visibleTargets,
                visibleSelectedTargets: visibleSelection,
                totals: totals,
                isPaused: pauseState.isPaused,
                hasPendingPausedUpdate: pauseState.hasPendingOutput,
                snapshotTimestamp: snapshot.timestamp,
                sampledProcessCount: currentOutput.sampledProcessCount,
                statusMessage: statusMessage
            )
        )
    }

    private func buildParentNameLookup(snapshot: AppSnapshot) -> [String: String] {
        var lookup: [String: String] = [:]
        for process in snapshot.sortedProcesses {
            if let parentIdentity = process.parent,
               let parentProcess = snapshot.process(identity: parentIdentity) {
                lookup[process.identity.stableKey] = parentProcess.presentation.displayName
            }
        }
        return lookup
    }

    private func applyFilters(_ rows: [ProcessRowModel], filter: ProcessFilterState) -> [ProcessRowModel] {
        rows.filter { row in
            if filter.hideSystemProcesses && row.isSystemProcess { return false }
            if !filter.enabledRuntimeKinds.contains(row.runtimeKind) { return false }
            if filter.minimumCPUPercent > 0 && (row.cpuPercent ?? 0) < filter.minimumCPUPercent { return false }
            if filter.minimumFootprintMB > 0 {
                let footprintMB = (row.footprintBytes ?? 0) / (1024 * 1024)
                if footprintMB < Int64(filter.minimumFootprintMB) { return false }
            }
            return true
        }
    }

    private func makeStatusMessage() -> String? {
        if let lastFeedError {
            return "Feed error: \(lastFeedError)"
        }

        if let lastActionStatusMessage {
            return lastActionStatusMessage
        }

        if pauseState.isPaused && pauseState.hasPendingOutput {
            return "Refresh paused. New sample is waiting."
        }

        if pauseState.isPaused {
            return "Refresh paused."
        }

        return nil
    }

    // MARK: - Inspector

    private func refreshInspector() {
        inspectorController.render(makeInspectorModel())
    }

    private func makeInspectorModel() -> InspectorModel {
        let descriptors = selectionState.selectedTargets.compactMap(browserSelectionDescriptor(for:))
        let selectedMemberStableKeys = selectionState.selectedTargets.reduce(into: Set<String>()) { partialResult, target in
            if case let .process(stableKey) = target {
                partialResult.insert(stableKey)
            }
        }
        let selectedProcesses = selectedMemberStableKeys.compactMap { currentOutput.snapshot.process(stableKey: $0) }

        guard !descriptors.isEmpty else {
            return InspectorModel(
                title: "No Selection",
                subtitle: "Select a process to inspect its launch context and metrics.",
                actionsEnabled: false,
                memberSummary: "No process selected.",
                inclusiveFootprint: "Unavailable",
                inclusiveResident: "Unavailable",
                inclusiveCPU: "Unavailable",
                exclusiveFootprint: "Unavailable",
                exclusiveResident: "Unavailable",
                exclusiveCPU: "Unavailable",
                representativeRoot: "Unavailable",
                groupingExplanation: "Select a process to inspect it.",
                executablePath: "Unavailable",
                bundleIdentifier: "Unavailable",
                parentPID: "Unavailable",
                launchTime: "Unavailable",
                rawName: "Unavailable",
                namingConfidence: "Unavailable",
                commandLine: .unavailable("Select a single process to load launch context."),
                currentWorkingDirectory: .unavailable("Select a single process to load launch context."),
                copyPathValue: nil,
                copyCommandLineValue: nil,
                diffSummary: makeDiffSummaryModel()
            )
        }

        guard descriptors.count == 1, let descriptor = descriptors.first else {
            let inclusiveMetrics = ProcessMetricsAggregator().inclusiveMetrics(for: selectedProcesses)
            return InspectorModel(
                title: "\(selectionState.selectedTargets.count) Items Selected",
                subtitle: "Selection totals stay active while the live list refreshes.",
                actionsEnabled: true,
                memberSummary: "\(selectedProcesses.count) unique processes across \(selectionState.selectedTargets.count) selected targets.",
                inclusiveFootprint: inspectorMetricText(inclusiveMetrics.footprintBytes),
                inclusiveResident: inspectorMetricText(inclusiveMetrics.residentBytes),
                inclusiveCPU: inspectorMetricText(inclusiveMetrics.cpuPercent),
                exclusiveFootprint: "Unavailable",
                exclusiveResident: "Unavailable",
                exclusiveCPU: "Unavailable",
                representativeRoot: "Unavailable",
                groupingExplanation: "Exclusive metrics and launch context are only shown for a single selected process.",
                executablePath: "Mixed selection",
                bundleIdentifier: "Mixed selection",
                parentPID: "Mixed selection",
                launchTime: "Mixed selection",
                rawName: "Mixed selection",
                namingConfidence: "Mixed selection",
                commandLine: .unavailable("Command line is only shown for a single selected process."),
                currentWorkingDirectory: .unavailable("Current working directory is only shown for a single selected process."),
                copyPathValue: nil,
                copyCommandLineValue: nil
            )
        }

        switch descriptor {
        case let .process(process):
            return makeProcessInspectorModel(
                process: process,
                inclusiveMetrics: process.metrics,
                exclusiveMetrics: process.metrics,
                memberSummary: "1 process selected."
            )
        }
    }

    private func makeInspectorContextState(_ field: ProcessLaunchContextField) -> InspectorContextState {
        switch field {
        case let .available(value):
            return .value(value)
        case let .unavailable(reason):
            return .unavailable(launchContextUnavailableDescription(reason))
        }
    }

    private func requestLaunchContextIfNeeded() {
        guard selectionState.selectedTargets.count == 1,
              let descriptor = selectionState.selectedTargets.compactMap(browserSelectionDescriptor(for:)).first else {
            loadingLaunchContextStableKey = nil
            refreshInspector()
            return
        }

        let selectedProcess: ProcessSnapshot
        switch descriptor {
        case let .process(process):
            selectedProcess = process
        }

        let stableKey = selectedProcess.identity.stableKey
        if launchContextCache[stableKey] != nil {
            loadingLaunchContextStableKey = nil
            refreshInspector()
            return
        }

        loadingLaunchContextStableKey = stableKey
        refreshInspector()

        launchContextQueue.async { [launchContextProvider] in
            let context = launchContextProvider.launchContext(for: selectedProcess.identity)
            DispatchQueue.main.async { [weak self] in
                guard let self else {
                    return
                }

                launchContextCache[stableKey] = context
                if loadingLaunchContextStableKey == stableKey {
                    loadingLaunchContextStableKey = nil
                }

                if selectionState.selectedTargets.contains(.process(stableKey)) {
                    refreshInspector()
                }
            }
        }
    }

    private func browserSelectionDescriptor(for target: SelectionTarget) -> BrowserSelectionDescriptor? {
        if let descriptor = currentDescriptors[target] {
            return descriptor
        }

        switch target {
        case let .process(stableKey):
            return currentOutput.snapshot.process(stableKey: stableKey).map(BrowserSelectionDescriptor.process)
        }
    }

    private func makeProcessInspectorModel(
        process: ProcessSnapshot,
        inclusiveMetrics: ProcessMetrics,
        exclusiveMetrics: ProcessMetrics?,
        memberSummary: String,
        groupingExplanation: String = "Direct process selection.",
        representativeRoot: String? = nil
    ) -> InspectorModel {
        let stableKey = process.identity.stableKey
        let context = launchContextCache[stableKey]
        let isLoadingContext = loadingLaunchContextStableKey == stableKey && context == nil

        let commandLineState: InspectorContextState
        let currentWorkingDirectoryState: InspectorContextState
        var copyCommandLineValue: String?

        if isLoadingContext {
            commandLineState = .loading
            currentWorkingDirectoryState = .loading
        } else if let context {
            commandLineState = makeInspectorContextState(context.commandLine)
            currentWorkingDirectoryState = makeInspectorContextState(context.currentWorkingDirectory)
            if case let .available(commandLine) = context.commandLine {
                copyCommandLineValue = commandLine
            }
        } else {
            commandLineState = .unavailable("Launch context has not been requested yet.")
            currentWorkingDirectoryState = .unavailable("Launch context has not been requested yet.")
        }

        let executablePath = process.identity.executablePath.isEmpty ? "Unavailable" : process.identity.executablePath

        return InspectorModel(
            title: process.presentation.displayName,
            subtitle: process.presentation.subtitle ?? "PID \(process.identity.pid)",
            actionsEnabled: true,
            memberSummary: memberSummary,
            inclusiveFootprint: inspectorMetricText(inclusiveMetrics.footprintBytes),
            inclusiveResident: inspectorMetricText(inclusiveMetrics.residentBytes),
            inclusiveCPU: inspectorMetricText(inclusiveMetrics.cpuPercent),
            exclusiveFootprint: inspectorMetricText(exclusiveMetrics?.footprintBytes),
            exclusiveResident: inspectorMetricText(exclusiveMetrics?.residentBytes),
            exclusiveCPU: inspectorMetricText(exclusiveMetrics?.cpuPercent),
            representativeRoot: representativeRoot ?? "\(process.presentation.displayName) (PID \(process.identity.pid))",
            groupingExplanation: groupingExplanation,
            executablePath: executablePath,
            bundleIdentifier: process.identity.bundleIdentifier ?? "Unavailable",
            parentPID: process.identity.ppid > 0 ? String(process.identity.ppid) : "Unavailable",
            launchTime: launchTimeFormatter.string(from: process.identity.startTime),
            rawName: process.identity.basename,
            namingConfidence: namingConfidenceLabel(process.presentation.namingConfidence),
            commandLine: commandLineState,
            currentWorkingDirectory: currentWorkingDirectoryState,
            copyPathValue: process.identity.executablePath.isEmpty ? nil : process.identity.executablePath,
            copyCommandLineValue: copyCommandLineValue,
            isWatched: watchList.isWatched(stableKey: process.identity.stableKey),
            watchToggleEnabled: true,
            processTree: buildProcessTree(for: process)
        )
    }

    private func buildProcessTree(for selectedProcess: ProcessSnapshot) -> [InspectorTreeNode]? {
        let snapshot = currentOutput.snapshot

        var ancestors: [ProcessSnapshot] = []
        var current: ProcessSnapshot = selectedProcess
        for _ in 0 ..< 3 {
            guard let parentIdentity = current.parent,
                  let parentProcess = snapshot.process(identity: parentIdentity) else {
                break
            }
            ancestors.insert(parentProcess, at: 0)
            current = parentProcess
        }

        func buildChildNodes(from process: ProcessSnapshot, depth: Int) -> [InspectorTreeNode] {
            guard depth > 0 else { return [] }
            return process.children.compactMap { childIdentity -> InspectorTreeNode? in
                guard let childProcess = snapshot.process(identity: childIdentity) else { return nil }
                return InspectorTreeNode(
                    stableKey: childProcess.identity.stableKey,
                    displayName: childProcess.presentation.displayName,
                    pid: childProcess.identity.pid,
                    runtimeKind: childProcess.presentation.runtimeKind,
                    isSelected: false,
                    children: buildChildNodes(from: childProcess, depth: depth - 1)
                )
            }
        }

        let selectedNode = InspectorTreeNode(
            stableKey: selectedProcess.identity.stableKey,
            displayName: selectedProcess.presentation.displayName,
            pid: selectedProcess.identity.pid,
            runtimeKind: selectedProcess.presentation.runtimeKind,
            isSelected: true,
            children: buildChildNodes(from: selectedProcess, depth: 2)
        )

        guard !ancestors.isEmpty || !selectedNode.children.isEmpty else {
            return nil
        }

        func wrapInAncestors(_ node: InspectorTreeNode, ancestors: [ProcessSnapshot]) -> InspectorTreeNode {
            guard let ancestor = ancestors.last else { return node }
            let remainingAncestors = Array(ancestors.dropLast())
            let wrappedNode = InspectorTreeNode(
                stableKey: ancestor.identity.stableKey,
                displayName: ancestor.presentation.displayName,
                pid: ancestor.identity.pid,
                runtimeKind: ancestor.presentation.runtimeKind,
                isSelected: false,
                children: [node]
            )
            return wrapInAncestors(wrappedNode, ancestors: remainingAncestors)
        }

        if ancestors.isEmpty {
            return [selectedNode]
        } else {
            let rootNode = wrapInAncestors(selectedNode, ancestors: ancestors)
            return [rootNode]
        }
    }

    // MARK: - Diff Summary

    private func makeDiffSummaryModel() -> DiffSummaryModel? {
        guard let diff = snapshotHistory.diffFromOldest(),
              let oldest = snapshotHistory.oldest,
              let newest = snapshotHistory.newest else {
            return nil
        }
        let elapsed = newest.timestamp.timeIntervalSince(oldest.timestamp)
        let spanText: String
        if elapsed < 60 {
            spanText = String(format: "%.0fs", elapsed)
        } else {
            spanText = String(format: "%.1f min", elapsed / 60)
        }

        let topGrowth = diff.biggestFootprintGrowth.prefix(5).compactMap { delta -> (name: String, delta: String)? in
            let growth = (delta.current.footprintBytes ?? 0) - (delta.previous.footprintBytes ?? 0)
            guard growth > 0 else { return nil }
            let process = currentOutput.snapshot.sortedProcesses.first(where: { $0.identity.stableKey == delta.stableKey })
            let name = process?.presentation.displayName ?? delta.stableKey
            return (name: name, delta: formatBytes(growth))
        }

        return DiffSummaryModel(
            addedCount: diff.added.count,
            removedCount: diff.removed.count,
            topGrowth: topGrowth,
            historySpan: spanText
        )
    }

    // MARK: - Utilities

    private func copyToPasteboard(_ value: String?) {
        guard let value else {
            return
        }

        let pasteboard = NSPasteboard.general
        pasteboard.clearContents()
        pasteboard.setString(value, forType: .string)
    }

    private func updateFeedPrioritizedKeys() {
        var keys = watchList.watchedStableKeys
        for target in currentVisibleTargets {
            if case let .process(stableKey) = target {
                keys.insert(stableKey)
            }
        }
        (snapshotFeed as? LiveSnapshotFeed)?.prioritizedStableKeys = keys
    }

    private func selectedProcessesForActions() -> [ProcessSnapshot] {
        let stableKeys = selectionState.selectedTargets.reduce(into: Set<String>()) { partialResult, target in
            if case let .process(stableKey) = target {
                partialResult.insert(stableKey)
            }
        }
        return stableKeys.compactMap { currentOutput.snapshot.process(stableKey: $0) }
            .sorted { $0.identity.stableKey < $1.identity.stableKey }
    }

    func executeRequestedAction(_ action: RuleActionKind) {
        let targets = selectedProcessesForActions()
        let plan = rulesCoordinator.planManualAction(action: action, targets: targets)

        guard plan.blockedReasons.isEmpty, !plan.steps.isEmpty else {
            lastActionStatusMessage = ([plan.blockedReasons, ["No executable steps were planned."]]
                .flatMap { $0 })
                .joined(separator: " ")
            rebuildList()
            return
        }

        let alert = NSAlert()
        alert.alertStyle = action == .notify ? .informational : .warning
        alert.messageText = "\(action.title) \(plan.steps.count) planned step\(plan.steps.count == 1 ? "" : "s")"
        alert.informativeText = actionPreviewText(plan)
        alert.addButton(withTitle: action == .notify ? "Record" : "Execute")
        alert.addButton(withTitle: "Cancel")

        guard alert.runModal() == .alertFirstButtonReturn else {
            return
        }

        let report = rulesCoordinator.executeManualAction(action: action, targets: targets)
        lastActionStatusMessage = rulesCoordinator.lastStatusMessage
        rebuildList()
        refreshInspector()

        let hasFailures = report.outcomes.contains { $0.status == .failed }
        let hasBlocked = !report.plan.blockedReasons.isEmpty || report.outcomes.contains { $0.status == .blocked || $0.status == .skipped }
        guard hasFailures || hasBlocked else {
            return
        }

        let resultAlert = NSAlert()
        resultAlert.alertStyle = hasFailures ? .critical : .warning
        resultAlert.messageText = "\(action.title) completed with safeguards"
        resultAlert.informativeText = report.outcomes
            .prefix(6)
            .map { "\($0.step.displayName): \($0.detail)" }
            .joined(separator: "\n")
        resultAlert.runModal()
    }

    private func actionPreviewText(_ plan: ActionPlan) -> String {
        var lines: [String] = []
        lines.append(plan.steps.prefix(6).map { step in
            "\(step.displayName) (PID \(step.pid)) → \(step.kind.rawValue)"
        }.joined(separator: "\n"))

        if plan.steps.count > 6 {
            lines.append("…and \(plan.steps.count - 6) more step(s).")
        }
        if !plan.warnings.isEmpty {
            lines.append("Warnings: \(plan.warnings.joined(separator: " "))")
        }
        if !plan.blockedReasons.isEmpty {
            lines.append("Blocked: \(plan.blockedReasons.joined(separator: " "))")
        }

        return lines.filter { !$0.isEmpty }.joined(separator: "\n\n")
    }

    func showRulesWindow() {
        let parentWindow = view.window
        rulesWindowController.showWindow(parentWindow)
        rulesWindowController.window?.makeKeyAndOrderFront(parentWindow)
        NSApp.activate(ignoringOtherApps: true)
    }

    func exportRulesWindowPNG(to path: String) throws {
        showRulesWindow()
        try rulesWindowController.exportWindowPNG(to: path)
    }

    func exportDiagnostics() {
        let panel = NSSavePanel()
        panel.nameFieldStringValue = "DevMonitor-Diagnostics-\(diagnosticsTimestamp())"
        panel.canCreateDirectories = true
        panel.prompt = "Export"

        guard panel.runModal() == .OK, let url = panel.url else { return }

        let environment = DiagnosticsEnvironmentSummary(
            macOSVersion: ProcessInfo.processInfo.operatingSystemVersionString,
            processCount: currentOutput.snapshot.sortedProcesses.count,
            thermalState: "\(ProcessInfo.processInfo.thermalState.rawValue)",
            memoryPressureState: currentOutput.snapshot.systemMetrics.memoryPressureState ?? "unknown",
            appUptime: ProcessInfo.processInfo.systemUptime
        )

        do {
            try DiagnosticsExporter.export(
                snapshot: currentOutput.snapshot,
                rules: rulesCoordinator.rules,
                auditEntries: rulesCoordinator.auditEntries,
                watchList: watchList,
                diff: snapshotHistory.diffFromOldest(),
                environment: environment,
                to: url
            )
        } catch {
            let alert = NSAlert(error: error)
            alert.runModal()
        }
    }

    func writeDiagnosticsBundle(to path: String) throws {
        let url = URL(fileURLWithPath: path)
        let environment = DiagnosticsEnvironmentSummary(
            macOSVersion: ProcessInfo.processInfo.operatingSystemVersionString,
            processCount: currentOutput.snapshot.sortedProcesses.count,
            thermalState: "\(ProcessInfo.processInfo.thermalState.rawValue)",
            memoryPressureState: currentOutput.snapshot.systemMetrics.memoryPressureState ?? "unknown",
            appUptime: ProcessInfo.processInfo.systemUptime
        )
        try DiagnosticsExporter.export(
            snapshot: currentOutput.snapshot,
            rules: rulesCoordinator.rules,
            auditEntries: rulesCoordinator.auditEntries,
            watchList: watchList,
            diff: snapshotHistory.diffFromOldest(),
            environment: environment,
            to: url
        )
    }

    private func diagnosticsTimestamp() -> String {
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyyMMdd-HHmmss"
        return formatter.string(from: Date())
    }
}

// MARK: - SidebarViewControllerDelegate

extension PlaceholderViewController: SidebarViewControllerDelegate {
    func sidebarViewController(_ controller: SidebarViewController, didUpdateFilter filter: ProcessFilterState) {
        filterState = filter
        rebuildList()
    }

    func sidebarViewController(_ controller: SidebarViewController, didUpdateSort sortField: ProcessSortField) {
        presentationState.sortState = ProcessSortState(field: sortField, ascending: sortField == .name)
        rebuildList()
    }
}

// MARK: - ProcessListViewControllerDelegate

extension PlaceholderViewController: ProcessListViewControllerDelegate {
    func processListViewController(_ controller: ProcessListViewController, didUpdateSearchQuery query: String) {
        presentationState.searchQuery = query
        rebuildList()
    }

    func processListViewController(_ controller: ProcessListViewController, didUpdateSort sortState: ProcessSortState) {
        presentationState.sortState = sortState
        rebuildList()
    }

    func processListViewController(_ controller: ProcessListViewController, didUpdateVisibleSelection selectedTargets: Set<SelectionTarget>, visibleTargets: Set<SelectionTarget>) {
        selectionState.applyVisibleSelection(selectedTargets, visibleTargets: visibleTargets)
        rebuildList()
        refreshInspector()
        requestLaunchContextIfNeeded()
    }

    func processListViewController(_ controller: ProcessListViewController, didChangePauseState isPaused: Bool) {
        if let resumedOutput = pauseState.setPaused(isPaused) {
            applyOutput(resumedOutput)
            return
        }

        rebuildList()
    }

    func processListViewControllerDidRequestRulesWorkspace(_ controller: ProcessListViewController) {
        _ = controller
        showRulesWindow()
    }

    func processListViewController(_ controller: ProcessListViewController, didRequestAction action: RuleActionKind, forTarget target: SelectionTarget) {
        _ = controller
        let savedSelection = selectionState.selectedTargets
        selectionState.replace(with: Set([target]))
        executeRequestedAction(action)
        selectionState.replace(with: savedSelection)
    }

    func processListViewController(_ controller: ProcessListViewController, didRequestToggleWatch target: SelectionTarget) {
        _ = controller
        if case let .process(stableKey) = target {
            if watchList.isWatched(stableKey: stableKey) {
                watchList.unwatch(stableKey: stableKey)
            } else {
                watchList.watch(stableKey: stableKey)
            }
            refreshInspector()
        }
    }
}

// MARK: - InspectorViewControllerDelegate

extension PlaceholderViewController: InspectorViewControllerDelegate {
    func inspectorViewControllerDidRequestCopyPath(_ controller: InspectorViewController) {
        copyToPasteboard(makeInspectorModel().copyPathValue)
    }

    func inspectorViewControllerDidRequestCopyCommandLine(_ controller: InspectorViewController) {
        copyToPasteboard(makeInspectorModel().copyCommandLineValue)
    }

    func inspectorViewController(_ controller: InspectorViewController, didRequestAction action: RuleActionKind) {
        _ = controller
        executeRequestedAction(action)
    }

    func inspectorViewControllerDidRequestToggleWatch(_ controller: InspectorViewController) {
        _ = controller
        for target in selectionState.selectedTargets {
            if case let .process(stableKey) = target {
                if watchList.isWatched(stableKey: stableKey) {
                    watchList.unwatch(stableKey: stableKey)
                } else {
                    watchList.watch(stableKey: stableKey)
                }
            }
        }
        refreshInspector()
    }

    func inspectorViewController(_ controller: InspectorViewController, didSelectTreeProcessWithStableKey stableKey: String) {
        _ = controller
        selectionState.replace(with: Set([SelectionTarget.process(stableKey)]))
        rebuildList()
        refreshInspector()
        requestLaunchContextIfNeeded()
    }
}
