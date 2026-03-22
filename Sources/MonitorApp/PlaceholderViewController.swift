import AppKit
import Foundation
import MonitorCore

enum SidebarViewMode: String, CaseIterable {
    case flat
    case parentTree
    case applicationGroups
    case runtimeGroups

    var title: String {
        switch self {
        case .flat:
            return "Flat"
        case .parentTree:
            return "Parent Tree"
        case .applicationGroups:
            return "Applications"
        case .runtimeGroups:
            return "Runtime Groups"
        }
    }

    var subtitle: String {
        switch self {
        case .flat:
            return "All processes in one dense live list"
        case .parentTree:
            return "Parent-child ancestry and subtree totals"
        case .applicationGroups:
            return "Apps with their helpers and related workers"
        case .runtimeGroups:
            return "Developer runtimes grouped by workload"
        }
    }

    var symbolName: String {
        switch self {
        case .flat:
            return "list.bullet.rectangle"
        case .parentTree:
            return "point.3.connected.trianglepath.dotted"
        case .applicationGroups:
            return "square.stack.3d.up"
        case .runtimeGroups:
            return "terminal"
        }
    }

    var isEnabled: Bool {
        true
    }

    init?(commandLineValue: String) {
        switch commandLineValue.lowercased() {
        case "flat":
            self = .flat
        case "parent-tree", "parent_tree", "parenttree":
            self = .parentTree
        case "applications", "application-groups", "application_groups":
            self = .applicationGroups
        case "runtime-groups", "runtime_groups":
            self = .runtimeGroups
        default:
            return nil
        }
    }
}

enum ProcessSortField: String, Equatable {
    case footprint
    case cpu
    case name
    case pid
}

struct ProcessSortState: Equatable {
    var field: ProcessSortField
    var ascending: Bool

    static let `default` = ProcessSortState(field: .footprint, ascending: false)
    static let hierarchyDefault = ProcessSortState(field: .name, ascending: true)
}

struct ProcessRowModel: Hashable {
    var stableKey: String
    var identity: ProcessIdentity
    var displayName: String
    var subtitle: String?
    var rawName: String
    var bundleIdentifier: String?
    var namingConfidence: NamingConfidence
    var cpuPercent: Double?
    var footprintBytes: Int64?
    var residentBytes: Int64?
    var diskReadBytes: Int64?
    var diskWriteBytes: Int64?
    var iconLookupPath: String?
    var searchIndex: String

    init(process: ProcessSnapshot) {
        stableKey = process.identity.stableKey
        identity = process.identity
        displayName = process.presentation.displayName
        subtitle = process.presentation.subtitle
        rawName = process.identity.basename
        bundleIdentifier = process.identity.bundleIdentifier
        namingConfidence = process.presentation.namingConfidence
        cpuPercent = process.metrics.cpuPercent
        footprintBytes = process.metrics.footprintBytes
        residentBytes = process.metrics.residentBytes
        diskReadBytes = process.metrics.diskReadBytes
        diskWriteBytes = process.metrics.diskWriteBytes
        iconLookupPath = process.identity.executablePath.isEmpty ? nil : process.identity.executablePath

        searchIndex = [
            process.presentation.displayName,
            process.presentation.subtitle,
            process.presentation.projectName,
            process.identity.executablePath,
            process.identity.bundleIdentifier,
            process.presentation.groupHints.joined(separator: " "),
            "\(process.identity.pid)"
        ]
        .compactMap { $0 }
        .joined(separator: " ")
        .lowercased()
    }

    var target: SelectionTarget {
        .process(stableKey)
    }
}

struct SelectionState: Equatable {
    private(set) var selectedTargets: Set<SelectionTarget> = []

    mutating func applyVisibleSelection(_ selectedVisibleTargets: Set<SelectionTarget>, visibleTargets: Set<SelectionTarget>) {
        let hiddenSelection = selectedTargets.subtracting(visibleTargets)
        selectedTargets = hiddenSelection.union(selectedVisibleTargets)
    }

    mutating func replace(with targets: Set<SelectionTarget>) {
        selectedTargets = targets
    }

    mutating func reconcile(with snapshot: AppSnapshot) {
        let validProcessTargets = Set(snapshot.sortedProcesses.map { SelectionTarget.process($0.identity.stableKey) })
        let validGroupTargets = Set(
            snapshot.groups.map { SelectionTarget.group(kind: $0.groupKind, groupID: $0.groupId) }
        )
        selectedTargets.formIntersection(validProcessTargets.union(validGroupTargets))
    }

    func visibleSelection(in visibleTargets: Set<SelectionTarget>) -> Set<SelectionTarget> {
        selectedTargets.intersection(visibleTargets)
    }

    func hiddenSelectionCount(in visibleTargets: Set<SelectionTarget>) -> Int {
        selectedTargets.subtracting(visibleTargets).count
    }
}

enum SelectionTarget: Hashable {
    case process(String)
    case group(kind: GroupKind, groupID: String)
}

enum SelectionMetricDisplay: Equatable {
    case value(String)
    case partial(String)
    case unavailable

    var text: String {
        switch self {
        case let .value(value):
            return value
        case let .partial(value):
            return "\(value) Partial"
        case .unavailable:
            return "Unavailable"
        }
    }
}

struct SelectionTotals: Equatable {
    var selectedCount: Int
    var hiddenSelectionCount: Int
    var footprint: SelectionMetricDisplay
    var resident: SelectionMetricDisplay
    var cpu: SelectionMetricDisplay

    static let empty = SelectionTotals(
        selectedCount: 0,
        hiddenSelectionCount: 0,
        footprint: .unavailable,
        resident: .unavailable,
        cpu: .unavailable
    )
}

@MainActor
struct SelectionTotalsCalculator {
    private let metricsAggregator = ProcessMetricsAggregator()

    func totals(
        selectionState: SelectionState,
        snapshot: AppSnapshot,
        visibleTargets: Set<SelectionTarget>,
        memberStableKeysByTarget: [SelectionTarget: Set<String>]
    ) -> SelectionTotals {
        guard !selectionState.selectedTargets.isEmpty else {
            return .empty
        }

        let selectedMemberStableKeys = selectionState.selectedTargets.reduce(into: Set<String>()) { partialResult, target in
            partialResult.formUnion(memberStableKeysByTarget[target] ?? [])
        }
        let selectedProcesses = selectedMemberStableKeys.compactMap { snapshot.process(stableKey: $0) }
        guard !selectedProcesses.isEmpty else {
            return .empty
        }

        let aggregatedMetrics = metricsAggregator.inclusiveMetrics(for: selectedProcesses)

        return SelectionTotals(
            selectedCount: selectionState.selectedTargets.count,
            hiddenSelectionCount: selectionState.hiddenSelectionCount(in: visibleTargets),
            footprint: aggregateMetric(
                values: selectedProcesses.map(\.metrics.footprintBytes),
                total: aggregatedMetrics.footprintBytes,
                formatter: formatBytes
            ),
            resident: aggregateMetric(
                values: selectedProcesses.map(\.metrics.residentBytes),
                total: aggregatedMetrics.residentBytes,
                formatter: formatBytes
            ),
            cpu: aggregateMetric(
                values: selectedProcesses.map(\.metrics.cpuPercent),
                total: aggregatedMetrics.cpuPercent,
                formatter: formatCPU
            )
        )
    }

    private func aggregateMetric<T: BinaryInteger>(
        values: [T?],
        total: T?,
        formatter: (Int64) -> String
    ) -> SelectionMetricDisplay {
        let availableCount = values.compactMap { $0 }.count
        guard let total else {
            return .unavailable
        }
        return availableCount == values.count ? .value(formatter(Int64(total))) : .partial(formatter(Int64(total)))
    }

    private func aggregateMetric(
        values: [Double?],
        total: Double?,
        formatter: (Double) -> String
    ) -> SelectionMetricDisplay {
        let availableCount = values.compactMap { $0 }.count
        guard let total else {
            return .unavailable
        }
        return availableCount == values.count ? .value(formatter(total)) : .partial(formatter(total))
    }
}

struct OutlineRowModel: Hashable {
    var nodeID: String
    var target: SelectionTarget
    var displayName: String
    var subtitle: String?
    var bundleIdentifier: String?
    var pid: Int32?
    var iconLookupPath: String?
    var cpuPercent: Double?
    var footprintBytes: Int64?
    var residentBytes: Int64?
    var diskReadBytes: Int64?
    var diskWriteBytes: Int64?
    var memberStableKeys: Set<String>
    var exclusiveMetrics: ProcessMetrics?
    var explanationText: String?
    var children: [OutlineRowModel]

    var searchIndex: String {
        [
            displayName,
            subtitle,
            bundleIdentifier,
            explanationText,
            pid.map(String.init)
        ]
        .compactMap { $0 }
        .joined(separator: " ")
        .lowercased()
    }
}

struct ProcessListPresentationState: Equatable {
    var searchQuery = ""
    private var sortStateByMode: [SidebarViewMode: ProcessSortState] = [
        .flat: .default,
        .parentTree: .hierarchyDefault,
        .applicationGroups: .hierarchyDefault,
        .runtimeGroups: .hierarchyDefault
    ]

    var hasActiveSearchQuery: Bool {
        !normalizedQuery.isEmpty
    }

    func sortState(for mode: SidebarViewMode) -> ProcessSortState {
        sortStateByMode[mode] ?? (mode == .flat ? .default : .hierarchyDefault)
    }

    mutating func setSortState(_ sortState: ProcessSortState, for mode: SidebarViewMode) {
        sortStateByMode[mode] = sortState
    }

    func allFlatRows(from snapshot: AppSnapshot) -> [ProcessRowModel] {
        snapshot.sortedProcesses.map(ProcessRowModel.init).sorted(by: makeComparator(for: sortState(for: .flat)))
    }

    func visibleFlatRows(from rows: [ProcessRowModel]) -> [ProcessRowModel] {
        let trimmedQuery = normalizedQuery
        guard !trimmedQuery.isEmpty else {
            return rows
        }
        return rows.filter { $0.searchIndex.contains(trimmedQuery) }
    }

    func visibleOutlineRows(from rows: [OutlineRowModel], mode: SidebarViewMode) -> [OutlineRowModel] {
        let sortedRows = sortOutlineRows(rows, sortState: sortState(for: mode))
        let trimmedQuery = normalizedQuery
        guard !trimmedQuery.isEmpty else {
            return sortedRows
        }
        return sortedRows.compactMap { filterOutlineRow($0, query: trimmedQuery) }
    }

    private var normalizedQuery: String {
        searchQuery.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
    }

    private func makeComparator(for sortState: ProcessSortState) -> (ProcessRowModel, ProcessRowModel) -> Bool {
        { lhs, rhs in
            let comparison: ComparisonResult

            switch sortState.field {
            case .footprint:
                comparison = compareOptional(lhs.footprintBytes, rhs.footprintBytes)
            case .cpu:
                comparison = compareOptional(lhs.cpuPercent, rhs.cpuPercent)
            case .name:
                comparison = lhs.displayName.localizedCaseInsensitiveCompare(rhs.displayName)
            case .pid:
                comparison = compareOptional(lhs.identity.pid, rhs.identity.pid)
            }

            if comparison == .orderedSame {
                let secondaryName = lhs.displayName.localizedCaseInsensitiveCompare(rhs.displayName)
                if secondaryName != .orderedSame {
                    return secondaryName == .orderedAscending
                }
                return lhs.stableKey < rhs.stableKey
            }

            return sortState.ascending ? comparison == .orderedAscending : comparison == .orderedDescending
        }
    }

    private func makeComparator(for sortState: ProcessSortState) -> (OutlineRowModel, OutlineRowModel) -> Bool {
        { lhs, rhs in
            let comparison: ComparisonResult

            switch sortState.field {
            case .footprint:
                comparison = compareOptional(lhs.footprintBytes, rhs.footprintBytes)
            case .cpu:
                comparison = compareOptional(lhs.cpuPercent, rhs.cpuPercent)
            case .name:
                comparison = lhs.displayName.localizedCaseInsensitiveCompare(rhs.displayName)
            case .pid:
                comparison = compareOptional(lhs.pid, rhs.pid)
            }

            if comparison == .orderedSame {
                let secondaryName = lhs.displayName.localizedCaseInsensitiveCompare(rhs.displayName)
                if secondaryName != .orderedSame {
                    return secondaryName == .orderedAscending
                }
                let secondaryPID = compareOptional(lhs.pid, rhs.pid)
                if secondaryPID != .orderedSame {
                    return secondaryPID == .orderedAscending
                }
                return lhs.nodeID < rhs.nodeID
            }

            return sortState.ascending ? comparison == .orderedAscending : comparison == .orderedDescending
        }
    }

    private func sortOutlineRows(_ rows: [OutlineRowModel], sortState: ProcessSortState) -> [OutlineRowModel] {
        rows
            .map { row in
                var updatedRow = row
                updatedRow.children = sortOutlineRows(row.children, sortState: sortState)
                return updatedRow
            }
            .sorted(by: makeComparator(for: sortState))
    }

    private func filterOutlineRow(_ row: OutlineRowModel, query: String) -> OutlineRowModel? {
        let filteredChildren = row.children.compactMap { filterOutlineRow($0, query: query) }
        guard row.searchIndex.contains(query) || !filteredChildren.isEmpty else {
            return nil
        }

        var filteredRow = row
        filteredRow.children = filteredChildren
        return filteredRow
    }

    private func compareOptional<T: Comparable>(_ lhs: T?, _ rhs: T?) -> ComparisonResult {
        switch (lhs, rhs) {
        case let (left?, right?):
            if left < right {
                return .orderedAscending
            }
            if left > right {
                return .orderedDescending
            }
            return .orderedSame
        case (nil, nil):
            return .orderedSame
        case (nil, _?):
            return .orderedAscending
        case (_?, nil):
            return .orderedDescending
        }
    }
}

struct OutlineExpansionState: Equatable {
    private var expandedNodeIDsByMode: [SidebarViewMode: Set<String>] = [:]
    private var knownRootNodeIDsByMode: [SidebarViewMode: Set<String>] = [:]
    private var initializedModes: Set<SidebarViewMode> = []

    mutating func recordExpanded(_ nodeID: String, in mode: SidebarViewMode) {
        expandedNodeIDsByMode[mode, default: []].insert(nodeID)
    }

    mutating func recordCollapsed(_ nodeID: String, in mode: SidebarViewMode) {
        expandedNodeIDsByMode[mode, default: []].remove(nodeID)
    }

    mutating func expansionTargetNodeIDs(
        for mode: SidebarViewMode,
        visibleRows: [OutlineRowModel],
        validNodeIDs: Set<String>,
        rootNodeIDs: [String],
        isSearchActive: Bool
    ) -> Set<String> {
        let rootSet = Set(rootNodeIDs).intersection(validNodeIDs)
        let sanitizedStored = (expandedNodeIDsByMode[mode] ?? []).intersection(validNodeIDs)
        let previouslyKnownRoots = knownRootNodeIDsByMode[mode] ?? []
        let newlyVisibleRoots = rootSet.subtracting(previouslyKnownRoots)

        knownRootNodeIDsByMode[mode] = rootSet

        let baseExpanded: Set<String>
        if initializedModes.insert(mode).inserted {
            baseExpanded = rootSet
        } else {
            baseExpanded = sanitizedStored.union(newlyVisibleRoots)
        }

        let persistedExpanded = baseExpanded.intersection(validNodeIDs)
        expandedNodeIDsByMode[mode] = persistedExpanded

        if isSearchActive {
            return expandableNodeIDs(in: visibleRows)
        }

        return persistedExpanded
    }

    private func expandableNodeIDs(in rows: [OutlineRowModel]) -> Set<String> {
        rows.reduce(into: Set<String>()) { partialResult, row in
            guard !row.children.isEmpty else {
                return
            }
            partialResult.insert(row.nodeID)
            partialResult.formUnion(expandableNodeIDs(in: row.children))
        }
    }
}

enum ProcessBrowserContent: Equatable {
    case flat([ProcessRowModel])
    case hierarchical([OutlineRowModel])
}

struct RefreshPauseState {
    var isPaused = false
    private(set) var pendingOutput: LiveSnapshotOutput?

    var hasPendingOutput: Bool {
        pendingOutput != nil
    }

    mutating func receive(_ output: LiveSnapshotOutput) -> LiveSnapshotOutput? {
        guard isPaused else {
            return output
        }
        pendingOutput = output
        return nil
    }

    mutating func setPaused(_ paused: Bool) -> LiveSnapshotOutput? {
        isPaused = paused
        guard !paused else {
            return nil
        }

        let output = pendingOutput
        pendingOutput = nil
        return output
    }
}

enum InspectorContextState: Equatable {
    case value(String)
    case unavailable(String)
    case loading
}

enum BrowserSelectionDescriptor {
    case process(ProcessSnapshot)
    case parentTreeNode(ParentTreeNode)
    case group(GroupSnapshot)
}

struct InspectorModel: Equatable {
    var title: String
    var subtitle: String
    var actionsEnabled: Bool
    var memberSummary: String
    var inclusiveFootprint: String
    var inclusiveResident: String
    var inclusiveCPU: String
    var exclusiveFootprint: String
    var exclusiveResident: String
    var exclusiveCPU: String
    var representativeRoot: String
    var groupingExplanation: String
    var executablePath: String
    var bundleIdentifier: String
    var parentPID: String
    var launchTime: String
    var rawName: String
    var namingConfidence: String
    var commandLine: InspectorContextState
    var currentWorkingDirectory: InspectorContextState
    var copyPathValue: String?
    var copyCommandLineValue: String?
    var isWatched: Bool = false
    var watchToggleEnabled: Bool = false
    var diffSummary: DiffSummaryModel?
}

struct DiffSummaryModel: Equatable {
    var addedCount: Int
    var removedCount: Int
    var topGrowth: [(name: String, delta: String)]
    var historySpan: String

    static func == (lhs: DiffSummaryModel, rhs: DiffSummaryModel) -> Bool {
        lhs.addedCount == rhs.addedCount
            && lhs.removedCount == rhs.removedCount
            && lhs.historySpan == rhs.historySpan
            && lhs.topGrowth.count == rhs.topGrowth.count
            && zip(lhs.topGrowth, rhs.topGrowth).allSatisfy { $0.name == $1.name && $0.delta == $1.delta }
    }
}

struct ProcessListRenderState {
    var mode: SidebarViewMode
    var title: String
    var searchQuery: String
    var sortState: ProcessSortState
    var content: ProcessBrowserContent
    var visibleTargets: Set<SelectionTarget>
    var visibleSelectedTargets: Set<SelectionTarget>
    var totals: SelectionTotals
    var isPaused: Bool
    var hasPendingPausedUpdate: Bool
    var snapshotTimestamp: Date
    var sampledProcessCount: Int
    var statusMessage: String?
}

private struct ModeRenderPayload {
    var title: String
    var content: ProcessBrowserContent
    var descriptors: [SelectionTarget: BrowserSelectionDescriptor]
    var memberStableKeysByTarget: [SelectionTarget: Set<String>]
    var visibleTargets: Set<SelectionTarget>
}

@MainActor
protocol SidebarViewControllerDelegate: AnyObject {
    func sidebarViewController(_ controller: SidebarViewController, didSelect mode: SidebarViewMode)
}

@MainActor
protocol ProcessListViewControllerDelegate: AnyObject {
    func processListViewController(_ controller: ProcessListViewController, didUpdateSearchQuery query: String)
    func processListViewController(_ controller: ProcessListViewController, didUpdateSort sortState: ProcessSortState)
    func processListViewController(_ controller: ProcessListViewController, didUpdateVisibleSelection selectedTargets: Set<SelectionTarget>, visibleTargets: Set<SelectionTarget>)
    func processListViewController(_ controller: ProcessListViewController, didChangePauseState isPaused: Bool)
    func processListViewControllerDidRequestRulesWorkspace(_ controller: ProcessListViewController)
}

@MainActor
protocol InspectorViewControllerDelegate: AnyObject {
    func inspectorViewControllerDidRequestCopyPath(_ controller: InspectorViewController)
    func inspectorViewControllerDidRequestCopyCommandLine(_ controller: InspectorViewController)
    func inspectorViewController(_ controller: InspectorViewController, didRequestAction action: RuleActionKind)
    func inspectorViewControllerDidRequestToggleWatch(_ controller: InspectorViewController)
}

final class PlaceholderViewController: NSSplitViewController {
    private let snapshotFeed: SnapshotFeed
    private let launchContextProvider: ProcessLaunchContextProvider
    private let rulesCoordinator: RulesCoordinator
    private let launchContextQueue = DispatchQueue(label: "com.eli.devmonitor.launch-context", qos: .utility)
    private let parentTreeBuilder = ParentTreeBuilder()
    private let sidebarController = SidebarViewController()
    private let processListController = ProcessListViewController()
    private let inspectorController = InspectorViewController()
    private lazy var rulesWindowController = RulesWindowController(rulesCoordinator: rulesCoordinator)

    private var currentOutput: LiveSnapshotOutput
    private var selectedMode: SidebarViewMode = .flat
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
    private var currentModeMemberStableKeysByTarget: [SelectionTarget: Set<String>] = [:]
    private var currentVisibleTargets: Set<SelectionTarget> = []
    private var currentModeDescriptors: [SelectionTarget: BrowserSelectionDescriptor] = [:]
    private var currentSnapshotGroupDescriptors: [SelectionTarget: BrowserSelectionDescriptor] = [:]

    init(
        initialOutput: LiveSnapshotOutput,
        snapshotFeed: SnapshotFeed,
        launchContextProvider: ProcessLaunchContextProvider,
        rulesCoordinator: RulesCoordinator,
        initialMode: SidebarViewMode = .flat
    ) {
        self.currentOutput = initialOutput
        self.snapshotFeed = snapshotFeed
        self.launchContextProvider = launchContextProvider
        self.rulesCoordinator = rulesCoordinator
        selectedMode = initialMode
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
        sidebarController.setSelectedMode(selectedMode)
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

    private func rebuildList() {
        normalizeSelectionForCurrentMode()

        currentSnapshotGroupDescriptors = Dictionary(
            uniqueKeysWithValues: currentOutput.snapshot.groups.map { group in
                (SelectionTarget.group(kind: group.groupKind, groupID: group.groupId), .group(group))
            }
        )

        let payload = makeModeRenderPayload()
        currentModeMemberStableKeysByTarget = payload.memberStableKeysByTarget
        currentVisibleTargets = payload.visibleTargets
        currentModeDescriptors = payload.descriptors

        if selectionState.selectedTargets.isEmpty, let firstVisibleTarget = firstVisibleTarget(in: payload.content) {
            selectionState.replace(with: Set([firstVisibleTarget]))
        }

        let totals = totalsCalculator.totals(
            selectionState: selectionState,
            snapshot: currentOutput.snapshot,
            visibleTargets: payload.visibleTargets,
            memberStableKeysByTarget: payload.memberStableKeysByTarget
        )
        let visibleSelection = selectionState.visibleSelection(in: payload.visibleTargets)
        let statusMessage = makeStatusMessage()

        processListController.render(
            ProcessListRenderState(
                mode: selectedMode,
                title: payload.title,
                searchQuery: presentationState.searchQuery,
                sortState: presentationState.sortState(for: selectedMode),
                content: payload.content,
                visibleTargets: payload.visibleTargets,
                visibleSelectedTargets: visibleSelection,
                totals: totals,
                isPaused: pauseState.isPaused,
                hasPendingPausedUpdate: pauseState.hasPendingOutput,
                snapshotTimestamp: currentOutput.snapshot.timestamp,
                sampledProcessCount: currentOutput.sampledProcessCount,
                statusMessage: statusMessage
            )
        )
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

    private func refreshInspector() {
        inspectorController.render(makeInspectorModel())
    }

    private func makeInspectorModel() -> InspectorModel {
        let descriptors = selectionState.selectedTargets.compactMap(browserSelectionDescriptor(for:))
        let selectedMemberStableKeys = selectionState.selectedTargets.reduce(into: Set<String>()) { partialResult, target in
            partialResult.formUnion(currentModeMemberStableKeysByTarget[target] ?? defaultMemberStableKeys(for: target))
        }
        let selectedProcesses = selectedMemberStableKeys.compactMap { currentOutput.snapshot.process(stableKey: $0) }

        guard !descriptors.isEmpty else {
            return InspectorModel(
                title: "No Selection",
                subtitle: "Select a process to inspect its launch context and metrics.",
                actionsEnabled: false,
                memberSummary: "No process or group selected.",
                inclusiveFootprint: "Unavailable",
                inclusiveResident: "Unavailable",
                inclusiveCPU: "Unavailable",
                exclusiveFootprint: "Unavailable",
                exclusiveResident: "Unavailable",
                exclusiveCPU: "Unavailable",
                representativeRoot: "Unavailable",
                groupingExplanation: "Select a process, tree node, or application group to inspect it.",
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
                groupingExplanation: "Exclusive metrics and launch context are only shown for a single selected process or group.",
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
        case let .parentTreeNode(node):
            let memberCount = node.memberStableKeys.count
            let memberSummary = memberCount == 1
                ? "1 process in this tree node."
                : "\(memberCount) processes in this subtree."
            let explanation: String
            switch node.disposition {
            case .root:
                explanation = "Root process in the sampled parent tree."
            case .orphanRoot:
                explanation = "Orphan root because parent PID \(node.process.identity.ppid) was not sampled in this snapshot."
            case .child:
                explanation = "Child process in the sampled parent tree."
            }

            return makeProcessInspectorModel(
                process: node.process,
                inclusiveMetrics: node.inclusiveMetrics,
                exclusiveMetrics: node.exclusiveMetrics,
                memberSummary: memberSummary,
                groupingExplanation: explanation,
                representativeRoot: node.process.presentation.displayName
            )
        case let .group(group):
            let rootProcess = group.rootIdentity.flatMap { currentOutput.snapshot.process(identity: $0) }
            let representativeRoot = rootProcess.map {
                "\($0.presentation.displayName) (PID \($0.identity.pid))"
            } ?? "Unavailable"
            let groupLabel = switch group.groupKind {
            case .application:
                "Application Group"
            case .runtime:
                "Runtime Group"
            case .flat:
                "Flat Group"
            case .parentTree:
                "Parent Tree Group"
            }
            let memberSummary = "\(group.memberStableKeys.count) processes in this \(group.groupKind.rawValue) group."

            return InspectorModel(
                title: group.displayName,
                subtitle: groupLabel,
                actionsEnabled: true,
                memberSummary: memberSummary,
                inclusiveFootprint: inspectorMetricText(group.inclusiveMetrics.footprintBytes),
                inclusiveResident: inspectorMetricText(group.inclusiveMetrics.residentBytes),
                inclusiveCPU: inspectorMetricText(group.inclusiveMetrics.cpuPercent),
                exclusiveFootprint: inspectorMetricText(group.exclusiveMetrics?.footprintBytes),
                exclusiveResident: inspectorMetricText(group.exclusiveMetrics?.residentBytes),
                exclusiveCPU: inspectorMetricText(group.exclusiveMetrics?.cpuPercent),
                representativeRoot: representativeRoot,
                groupingExplanation: group.groupingExplanation,
                executablePath: rootProcess?.identity.executablePath.isEmpty == false ? rootProcess?.identity.executablePath ?? "Unavailable" : "Unavailable",
                bundleIdentifier: rootProcess?.identity.bundleIdentifier ?? "Unavailable",
                parentPID: rootProcess.map { $0.identity.ppid > 0 ? String($0.identity.ppid) : "Unavailable" } ?? "Unavailable",
                launchTime: rootProcess.map { launchTimeFormatter.string(from: $0.identity.startTime) } ?? "Unavailable",
                rawName: rootProcess?.identity.basename ?? "Unavailable",
                namingConfidence: rootProcess.map { namingConfidenceLabel($0.presentation.namingConfidence) } ?? "Unavailable",
                commandLine: .unavailable("Command line is only shown for a single selected process."),
                currentWorkingDirectory: .unavailable("Current working directory is only shown for a single selected process."),
                copyPathValue: rootProcess?.identity.executablePath.isEmpty == false ? rootProcess?.identity.executablePath : nil,
                copyCommandLineValue: nil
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
        case let .parentTreeNode(node):
            selectedProcess = node.process
        case .group:
            loadingLaunchContextStableKey = nil
            refreshInspector()
            return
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

    private func normalizeSelectionForCurrentMode() {
        let normalizedTargets = Set(selectionState.selectedTargets.map { target in
            switch target {
            case .process:
                return target
            case let .group(kind, groupID):
                let shouldKeepGroupSelection =
                    (selectedMode == .applicationGroups && kind == .application)
                    || (selectedMode == .runtimeGroups && kind == .runtime)

                guard !shouldKeepGroupSelection,
                      let group = currentOutput.snapshot.groups.first(where: { $0.groupKind == kind && $0.groupId == groupID }) else {
                    return target
                }
                if let rootStableKey = group.rootIdentity?.stableKey {
                    return .process(rootStableKey)
                }
                if let firstStableKey = group.memberStableKeys.first {
                    return .process(firstStableKey)
                }
                return target
            }
        })

        selectionState.replace(with: normalizedTargets)
        selectionState.reconcile(with: currentOutput.snapshot)
    }

    private func makeModeRenderPayload() -> ModeRenderPayload {
        switch selectedMode {
        case .flat:
            return makeFlatPayload()
        case .parentTree:
            return makeParentTreePayload()
        case .applicationGroups:
            return makeApplicationGroupsPayload()
        case .runtimeGroups:
            return makeRuntimeGroupsPayload()
        }
    }

    private func makeFlatPayload() -> ModeRenderPayload {
        let allRows = presentationState.allFlatRows(from: currentOutput.snapshot)
        let visibleRows = presentationState.visibleFlatRows(from: allRows)
        let descriptors = Dictionary(uniqueKeysWithValues: allRows.compactMap { row in
            currentOutput.snapshot.process(stableKey: row.stableKey).map { (row.target, BrowserSelectionDescriptor.process($0)) }
        })
        let memberStableKeysByTarget = Dictionary(uniqueKeysWithValues: allRows.map { ($0.target, Set([$0.stableKey])) })
        return ModeRenderPayload(
            title: "Flat Processes",
            content: .flat(visibleRows),
            descriptors: descriptors,
            memberStableKeysByTarget: memberStableKeysByTarget,
            visibleTargets: Set(visibleRows.map(\.target))
        )
    }

    private func makeParentTreePayload() -> ModeRenderPayload {
        let forest = parentTreeBuilder.buildForest(from: currentOutput.snapshot.sortedProcesses)
        let allRows = forest.map(makeParentTreeRow)
        let visibleRows = presentationState.visibleOutlineRows(from: allRows, mode: .parentTree)
        let descriptors = makeDescriptors(from: forest)
        let memberStableKeysByTarget = makeMemberStableKeysMap(from: allRows)

        return ModeRenderPayload(
            title: "Parent Tree",
            content: .hierarchical(visibleRows),
            descriptors: descriptors,
            memberStableKeysByTarget: memberStableKeysByTarget,
            visibleTargets: collectTargets(from: visibleRows)
        )
    }

    private func makeApplicationGroupsPayload() -> ModeRenderPayload {
        let groups = currentOutput.snapshot.applicationGroups
        let allRows = groups.map(makeGroupRow)
        let visibleRows = presentationState.visibleOutlineRows(from: allRows, mode: .applicationGroups)
        let descriptors = makeGroupDescriptors(from: groups)
        let memberStableKeysByTarget = makeMemberStableKeysMap(from: allRows)

        return ModeRenderPayload(
            title: "Applications",
            content: .hierarchical(visibleRows),
            descriptors: descriptors,
            memberStableKeysByTarget: memberStableKeysByTarget,
            visibleTargets: collectTargets(from: visibleRows)
        )
    }

    private func makeRuntimeGroupsPayload() -> ModeRenderPayload {
        let groups = currentOutput.snapshot.runtimeGroups
        let allRows = groups.map(makeGroupRow)
        let visibleRows = presentationState.visibleOutlineRows(from: allRows, mode: .runtimeGroups)
        let descriptors = makeGroupDescriptors(from: groups)
        let memberStableKeysByTarget = makeMemberStableKeysMap(from: allRows)

        return ModeRenderPayload(
            title: "Runtime Groups",
            content: .hierarchical(visibleRows),
            descriptors: descriptors,
            memberStableKeysByTarget: memberStableKeysByTarget,
            visibleTargets: collectTargets(from: visibleRows)
        )
    }

    private func makeParentTreeRow(node: ParentTreeNode) -> OutlineRowModel {
        let subtitle = node.process.presentation.subtitle ?? "PID \(node.process.identity.pid)"
        let explanation: String? = switch node.disposition {
        case .root:
            nil
        case .orphanRoot:
            "Parent PID \(node.process.identity.ppid) was not sampled."
        case .child:
            nil
        }

        return OutlineRowModel(
            nodeID: node.nodeId,
            target: .process(node.process.identity.stableKey),
            displayName: node.process.presentation.displayName,
            subtitle: subtitle,
            bundleIdentifier: node.process.identity.bundleIdentifier,
            pid: node.process.identity.pid,
            iconLookupPath: node.process.identity.executablePath.isEmpty ? nil : node.process.identity.executablePath,
            cpuPercent: node.inclusiveMetrics.cpuPercent,
            footprintBytes: node.inclusiveMetrics.footprintBytes,
            residentBytes: node.inclusiveMetrics.residentBytes,
            diskReadBytes: node.inclusiveMetrics.diskReadBytes,
            diskWriteBytes: node.inclusiveMetrics.diskWriteBytes,
            memberStableKeys: Set(node.memberStableKeys),
            exclusiveMetrics: node.exclusiveMetrics,
            explanationText: explanation,
            children: node.children.map(makeParentTreeRow)
        )
    }

    private func makeGroupRow(group: GroupSnapshot) -> OutlineRowModel {
        let rootProcess = group.rootIdentity.flatMap { currentOutput.snapshot.process(identity: $0) }
        let childRows = group.memberStableKeys.compactMap { stableKey in
            currentOutput.snapshot.process(stableKey: stableKey).map { process in
                OutlineRowModel(
                    nodeID: "\(group.groupKind.rawValue)-member:\(group.groupId):\(stableKey)",
                    target: .process(stableKey),
                    displayName: process.presentation.displayName,
                    subtitle: process.presentation.subtitle ?? "PID \(process.identity.pid)",
                    bundleIdentifier: process.identity.bundleIdentifier,
                    pid: process.identity.pid,
                    iconLookupPath: process.identity.executablePath.isEmpty ? nil : process.identity.executablePath,
                    cpuPercent: process.metrics.cpuPercent,
                    footprintBytes: process.metrics.footprintBytes,
                    residentBytes: process.metrics.residentBytes,
                    diskReadBytes: process.metrics.diskReadBytes,
                    diskWriteBytes: process.metrics.diskWriteBytes,
                    memberStableKeys: Set([stableKey]),
                    exclusiveMetrics: process.metrics,
                    explanationText: nil,
                    children: []
                )
            }
        }

        let groupSubtitle: String = {
            let processCount = "\(group.memberStableKeys.count) processes"
            guard group.groupKind == .runtime, let rootProcess else {
                return processCount
            }
            let runtimeLabel = rootProcess.presentation.runtimeKind.rawValue.uppercased()
            return "\(runtimeLabel) • \(processCount)"
        }()

        return OutlineRowModel(
            nodeID: "\(group.groupKind.rawValue)-group:\(group.groupId)",
            target: .group(kind: group.groupKind, groupID: group.groupId),
            displayName: group.displayName,
            subtitle: groupSubtitle,
            bundleIdentifier: rootProcess?.identity.bundleIdentifier,
            pid: rootProcess?.identity.pid,
            iconLookupPath: rootProcess?.identity.executablePath.isEmpty == false ? rootProcess?.identity.executablePath : nil,
            cpuPercent: group.inclusiveMetrics.cpuPercent,
            footprintBytes: group.inclusiveMetrics.footprintBytes,
            residentBytes: group.inclusiveMetrics.residentBytes,
            diskReadBytes: group.inclusiveMetrics.diskReadBytes,
            diskWriteBytes: group.inclusiveMetrics.diskWriteBytes,
            memberStableKeys: Set(group.memberStableKeys),
            exclusiveMetrics: group.exclusiveMetrics,
            explanationText: group.groupingExplanation,
            children: childRows
        )
    }

    private func makeDescriptors(from forest: [ParentTreeNode]) -> [SelectionTarget: BrowserSelectionDescriptor] {
        forest.reduce(into: [:]) { partialResult, node in
            appendDescriptor(for: node, into: &partialResult)
        }
    }

    private func appendDescriptor(
        for node: ParentTreeNode,
        into descriptors: inout [SelectionTarget: BrowserSelectionDescriptor]
    ) {
        descriptors[.process(node.process.identity.stableKey)] = .parentTreeNode(node)
        node.children.forEach { appendDescriptor(for: $0, into: &descriptors) }
    }

    private func makeGroupDescriptors(from groups: [GroupSnapshot]) -> [SelectionTarget: BrowserSelectionDescriptor] {
        groups.reduce(into: [:]) { partialResult, group in
            partialResult[.group(kind: group.groupKind, groupID: group.groupId)] = .group(group)
            for stableKey in group.memberStableKeys {
                if let process = currentOutput.snapshot.process(stableKey: stableKey) {
                    partialResult[.process(stableKey)] = .process(process)
                }
            }
        }
    }

    private func makeMemberStableKeysMap(from rows: [OutlineRowModel]) -> [SelectionTarget: Set<String>] {
        rows.reduce(into: [:]) { partialResult, row in
            appendMemberStableKeys(for: row, into: &partialResult)
        }
    }

    private func appendMemberStableKeys(
        for row: OutlineRowModel,
        into memberStableKeysByTarget: inout [SelectionTarget: Set<String>]
    ) {
        memberStableKeysByTarget[row.target] = row.memberStableKeys
        row.children.forEach { appendMemberStableKeys(for: $0, into: &memberStableKeysByTarget) }
    }

    private func collectTargets(from rows: [OutlineRowModel]) -> Set<SelectionTarget> {
        rows.reduce(into: Set<SelectionTarget>()) { partialResult, row in
            partialResult.insert(row.target)
            partialResult.formUnion(collectTargets(from: row.children))
        }
    }

    private func firstVisibleTarget(in content: ProcessBrowserContent) -> SelectionTarget? {
        switch content {
        case let .flat(rows):
            return rows.first?.target
        case let .hierarchical(rows):
            return rows.first?.target
        }
    }

    private func browserSelectionDescriptor(for target: SelectionTarget) -> BrowserSelectionDescriptor? {
        if let descriptor = currentModeDescriptors[target] {
            return descriptor
        }
        if let descriptor = currentSnapshotGroupDescriptors[target] {
            return descriptor
        }

        switch target {
        case let .process(stableKey):
            return currentOutput.snapshot.process(stableKey: stableKey).map(BrowserSelectionDescriptor.process)
        case let .group(kind, groupID):
            return currentOutput.snapshot.groups
                .first { $0.groupKind == kind && $0.groupId == groupID }
                .map(BrowserSelectionDescriptor.group)
        }
    }

    private func defaultMemberStableKeys(for target: SelectionTarget) -> Set<String> {
        switch target {
        case let .process(stableKey):
            return [stableKey]
        case let .group(kind, groupID):
            guard let group = currentOutput.snapshot.groups.first(where: { $0.groupKind == kind && $0.groupId == groupID }) else {
                return []
            }
            return Set(group.memberStableKeys)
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
            watchToggleEnabled: true
        )
    }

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
            partialResult.formUnion(currentModeMemberStableKeysByTarget[target] ?? defaultMemberStableKeys(for: target))
        }
        return stableKeys.compactMap { currentOutput.snapshot.process(stableKey: $0) }
            .sorted { $0.identity.stableKey < $1.identity.stableKey }
    }

    private func executeRequestedAction(_ action: RuleActionKind) {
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

    func setMode(_ mode: SidebarViewMode) {
        selectedMode = mode
        rebuildList()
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

extension PlaceholderViewController: SidebarViewControllerDelegate {
    func sidebarViewController(_ controller: SidebarViewController, didSelect mode: SidebarViewMode) {
        selectedMode = mode
        rebuildList()
    }
}

extension PlaceholderViewController: ProcessListViewControllerDelegate {
    func processListViewController(_ controller: ProcessListViewController, didUpdateSearchQuery query: String) {
        presentationState.searchQuery = query
        rebuildList()
    }

    func processListViewController(_ controller: ProcessListViewController, didUpdateSort sortState: ProcessSortState) {
        presentationState.setSortState(sortState, for: selectedMode)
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
}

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
}

final class SidebarViewController: NSViewController {
    weak var delegate: SidebarViewControllerDelegate?

    private var itemViews: [SidebarViewMode: SidebarModeItemView] = [:]

    override func loadView() {
        let rootView = NSVisualEffectView(frame: .zero)
        rootView.material = .sidebar
        rootView.blendingMode = .behindWindow
        rootView.state = .active
        view = rootView

        let symbolImage = NSImage(
            systemSymbolName: "gauge.with.dots.needle.67percent",
            accessibilityDescription: "Dev Monitor"
        ) ?? NSImage()
        symbolImage.size = NSSize(width: 18, height: 18)

        let symbolView = NSImageView(image: symbolImage)
        symbolView.contentTintColor = .controlAccentColor
        symbolView.translatesAutoresizingMaskIntoConstraints = false

        let symbolBubble = NSView(frame: .zero)
        symbolBubble.wantsLayer = true
        symbolBubble.layer?.cornerRadius = 12
        symbolBubble.layer?.backgroundColor = NSColor.controlAccentColor.withAlphaComponent(0.12).cgColor
        symbolBubble.translatesAutoresizingMaskIntoConstraints = false
        symbolBubble.addSubview(symbolView)

        let appTitleLabel = NSTextField(labelWithString: "Dev Monitor")
        appTitleLabel.font = .systemFont(ofSize: 17, weight: .semibold)

        let appSubtitleLabel = NSTextField(labelWithString: "Developer-focused live process monitoring")
        appSubtitleLabel.font = .systemFont(ofSize: 12, weight: .regular)
        appSubtitleLabel.textColor = .secondaryLabelColor

        let titleStack = NSStackView(views: [appTitleLabel, appSubtitleLabel])
        titleStack.orientation = .vertical
        titleStack.alignment = .leading
        titleStack.spacing = 3

        let headerStack = NSStackView(views: [symbolBubble, titleStack])
        headerStack.orientation = .horizontal
        headerStack.alignment = .centerY
        headerStack.spacing = 12
        headerStack.translatesAutoresizingMaskIntoConstraints = false

        let sectionLabel = NSTextField(labelWithString: "Views")
        sectionLabel.font = .systemFont(ofSize: 11, weight: .semibold)
        sectionLabel.textColor = .secondaryLabelColor

        let sectionStack = NSStackView()
        sectionStack.orientation = .vertical
        sectionStack.spacing = 8
        sectionStack.translatesAutoresizingMaskIntoConstraints = false

        for mode in SidebarViewMode.allCases {
            let itemView = SidebarModeItemView(mode: mode)
            itemView.target = self
            itemView.action = #selector(modePressed(_:))
            itemView.isEnabled = mode.isEnabled
            itemView.isSelected = mode == .flat
            sectionStack.addArrangedSubview(itemView)
            itemViews[mode] = itemView
        }

        let sectionCard = NSView(frame: .zero)
        sectionCard.wantsLayer = true
        sectionCard.layer?.cornerRadius = 16
        sectionCard.layer?.backgroundColor = NSColor.controlBackgroundColor.withAlphaComponent(0.78).cgColor
        sectionCard.layer?.borderColor = NSColor.separatorColor.withAlphaComponent(0.18).cgColor
        sectionCard.layer?.borderWidth = 1
        sectionCard.translatesAutoresizingMaskIntoConstraints = false
        sectionCard.addSubview(sectionStack)

        let contentStack = NSStackView(views: [headerStack, sectionLabel, sectionCard])
        contentStack.orientation = .vertical
        contentStack.spacing = 14
        contentStack.translatesAutoresizingMaskIntoConstraints = false

        view.addSubview(contentStack)

        NSLayoutConstraint.activate([
            symbolBubble.widthAnchor.constraint(equalToConstant: 40),
            symbolBubble.heightAnchor.constraint(equalToConstant: 40),
            symbolView.centerXAnchor.constraint(equalTo: symbolBubble.centerXAnchor),
            symbolView.centerYAnchor.constraint(equalTo: symbolBubble.centerYAnchor),

            sectionStack.topAnchor.constraint(equalTo: sectionCard.topAnchor, constant: 12),
            sectionStack.leadingAnchor.constraint(equalTo: sectionCard.leadingAnchor, constant: 12),
            sectionStack.trailingAnchor.constraint(equalTo: sectionCard.trailingAnchor, constant: -12),
            sectionStack.bottomAnchor.constraint(equalTo: sectionCard.bottomAnchor, constant: -12),

            contentStack.topAnchor.constraint(equalTo: view.topAnchor, constant: 20),
            contentStack.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 14),
            contentStack.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -14),
            contentStack.bottomAnchor.constraint(lessThanOrEqualTo: view.bottomAnchor, constant: -20)
        ])
    }

    @objc
    private func modePressed(_ sender: SidebarModeItemView) {
        let mode = sender.mode
        guard mode.isEnabled else {
            return
        }

        setSelectedMode(mode)
        delegate?.sidebarViewController(self, didSelect: mode)
    }

    func setSelectedMode(_ mode: SidebarViewMode) {
        for (candidate, itemView) in itemViews {
            itemView.isSelected = candidate == mode
        }
    }
}

final class SidebarModeItemView: NSControl {
    let mode: SidebarViewMode

    private let symbolView = NSImageView(frame: .zero)
    private let titleLabel = NSTextField(labelWithString: "")
    private let subtitleLabel = NSTextField(labelWithString: "")
    private var trackingArea: NSTrackingArea?
    private var isHovered = false {
        didSet {
            updateAppearance()
        }
    }

    var isSelected = false {
        didSet {
            updateAppearance()
        }
    }

    override var isEnabled: Bool {
        didSet {
            updateAppearance()
        }
    }

    init(mode: SidebarViewMode) {
        self.mode = mode
        super.init(frame: .zero)

        wantsLayer = true
        layer?.cornerRadius = 12
        translatesAutoresizingMaskIntoConstraints = false

        let symbolImage = NSImage(
            systemSymbolName: mode.symbolName,
            accessibilityDescription: mode.title
        ) ?? NSImage()
        symbolImage.size = NSSize(width: 16, height: 16)
        symbolView.image = symbolImage
        symbolView.translatesAutoresizingMaskIntoConstraints = false

        titleLabel.stringValue = mode.title
        titleLabel.font = .systemFont(ofSize: 13, weight: .semibold)

        subtitleLabel.stringValue = mode.subtitle
        subtitleLabel.font = .systemFont(ofSize: 11, weight: .regular)
        subtitleLabel.lineBreakMode = .byWordWrapping
        subtitleLabel.maximumNumberOfLines = 2

        let textStack = NSStackView(views: [titleLabel, subtitleLabel])
        textStack.orientation = .vertical
        textStack.alignment = .leading
        textStack.spacing = 2
        textStack.translatesAutoresizingMaskIntoConstraints = false

        addSubview(symbolView)
        addSubview(textStack)

        NSLayoutConstraint.activate([
            heightAnchor.constraint(greaterThanOrEqualToConstant: 58),
            symbolView.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 12),
            symbolView.centerYAnchor.constraint(equalTo: centerYAnchor),
            symbolView.widthAnchor.constraint(equalToConstant: 18),
            symbolView.heightAnchor.constraint(equalToConstant: 18),

            textStack.topAnchor.constraint(equalTo: topAnchor, constant: 10),
            textStack.leadingAnchor.constraint(equalTo: symbolView.trailingAnchor, constant: 10),
            textStack.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -12),
            textStack.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -10)
        ])

        updateAppearance()
    }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()

        if let trackingArea {
            removeTrackingArea(trackingArea)
        }

        let trackingArea = NSTrackingArea(
            rect: bounds,
            options: [.mouseEnteredAndExited, .activeInKeyWindow, .inVisibleRect],
            owner: self
        )
        addTrackingArea(trackingArea)
        self.trackingArea = trackingArea
    }

    override func mouseEntered(with event: NSEvent) {
        _ = event
        isHovered = true
    }

    override func mouseExited(with event: NSEvent) {
        _ = event
        isHovered = false
    }

    override func mouseDown(with event: NSEvent) {
        _ = event
        guard isEnabled else {
            return
        }
        sendAction(action, to: target)
    }

    private func updateAppearance() {
        if isSelected {
            layer?.backgroundColor = NSColor.controlAccentColor.withAlphaComponent(0.16).cgColor
            layer?.borderColor = NSColor.controlAccentColor.withAlphaComponent(0.26).cgColor
            layer?.borderWidth = 1
            titleLabel.textColor = .labelColor
            subtitleLabel.textColor = .secondaryLabelColor
            symbolView.contentTintColor = .controlAccentColor
        } else if isHovered, isEnabled {
            layer?.backgroundColor = NSColor.quaternaryLabelColor.withAlphaComponent(0.1).cgColor
            layer?.borderColor = NSColor.separatorColor.withAlphaComponent(0.12).cgColor
            layer?.borderWidth = 1
            titleLabel.textColor = .labelColor
            subtitleLabel.textColor = .secondaryLabelColor
            symbolView.contentTintColor = .secondaryLabelColor
        } else {
            layer?.backgroundColor = NSColor.clear.cgColor
            layer?.borderColor = NSColor.clear.cgColor
            layer?.borderWidth = 0
            titleLabel.textColor = isEnabled ? .labelColor : .secondaryLabelColor
            subtitleLabel.textColor = .secondaryLabelColor
            symbolView.contentTintColor = isEnabled ? .secondaryLabelColor : .tertiaryLabelColor
        }

        alphaValue = isEnabled ? 1 : 0.65
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }
}

final class ProcessListViewController: NSViewController, NSTableViewDataSource, NSTableViewDelegate, NSOutlineViewDataSource, NSOutlineViewDelegate, NSSearchFieldDelegate {
    weak var delegate: ProcessListViewControllerDelegate?

    private let titleLabel = NSTextField(labelWithString: "Flat Processes")
    private let statusLabel = NSTextField(labelWithString: "")
    private let searchField = NSSearchField()
    private let rulesButton = NSButton(title: "Rules", target: nil, action: nil)
    private let pauseButton = NSButton(title: "Pause Refresh", target: nil, action: nil)
    private let footerLabel = NSTextField(labelWithString: "No selection")
    private let tableView = NSTableView()
    private let tableScrollView = NSScrollView()
    private let outlineView = NSOutlineView()
    private let outlineScrollView = NSScrollView()

    private var mode: SidebarViewMode = .flat
    private var rows: [ProcessRowModel] = []
    private var outlineRoots: [OutlineRowModel] = []
    private var outlineRootNodeIDs: [String] = []
    private var outlineRowsByNodeID: [String: OutlineRowModel] = [:]
    private var outlineChildrenByNodeID: [String: [String]] = [:]
    private var visibleTargets: Set<SelectionTarget> = []
    private var visibleSelectedTargets: Set<SelectionTarget> = []
    private var isApplyingSelectionProgrammatically = false
    private var isApplyingSortDescriptorsProgrammatically = false
    private var isApplyingOutlineExpansionProgrammatically = false
    private var iconCache: [String: NSImage] = [:]
    private var outlineExpansionState = OutlineExpansionState()

    private var hasActiveSearchQuery: Bool {
        !searchField.stringValue.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    override func loadView() {
        view = NSView(frame: .zero)
        configureViews()
        configureTable()
        configureOutline()
        layoutViews()
    }

    func render(_ renderState: ProcessListRenderState) {
        mode = renderState.mode
        titleLabel.stringValue = renderState.title
        if searchField.stringValue != renderState.searchQuery {
            searchField.stringValue = renderState.searchQuery
        }
        visibleTargets = renderState.visibleTargets
        visibleSelectedTargets = renderState.visibleSelectedTargets
        syncSortDescriptors(for: renderState.sortState, mode: renderState.mode)

        switch renderState.content {
        case let .flat(newRows):
            let previousStableKeys = rows.map(\.stableKey)
            let newStableKeys = newRows.map(\.stableKey)
            let scrollOrigin = tableScrollView.contentView.bounds.origin

            rows = newRows
            outlineRoots = []
            outlineRootNodeIDs = []
            outlineRowsByNodeID = [:]
            outlineChildrenByNodeID = [:]

            setActiveContentMode(.flat)
            applyTableChanges(from: previousStableKeys, to: newStableKeys)
            restoreFlatSelection()
            restoreScrollOrigin(of: tableScrollView, to: scrollOrigin)
        case let .hierarchical(newRoots):
            let scrollOrigin = outlineScrollView.contentView.bounds.origin

            rows = []
            outlineRoots = newRoots
            rebuildOutlineIndex()

            setActiveContentMode(renderState.mode)
            outlineView.reloadData()
            restoreOutlineExpansion(isSearchActive: !renderState.searchQuery.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            restoreOutlineSelection()
            restoreScrollOrigin(of: outlineScrollView, to: scrollOrigin)
        }

        footerLabel.stringValue = footerText(for: renderState.totals)
        pauseButton.title = renderState.isPaused ? "Resume Refresh" : "Pause Refresh"
        pauseButton.state = renderState.isPaused ? .on : .off

        let timestamp = listTimestampFormatter.string(from: renderState.snapshotTimestamp)
        var statusParts = ["Updated \(timestamp)", "\(renderState.sampledProcessCount) live rows"]
        if renderState.hasPendingPausedUpdate {
            statusParts.append("1 pending refresh")
        }
        statusLabel.stringValue = renderState.statusMessage ?? statusParts.joined(separator: "  •  ")
        statusLabel.invalidateIntrinsicContentSize()
        footerLabel.invalidateIntrinsicContentSize()
        view.layoutSubtreeIfNeeded()
    }

    private func configureViews() {
        titleLabel.font = .systemFont(ofSize: 18, weight: .semibold)

        statusLabel.font = .systemFont(ofSize: 11, weight: .regular)
        statusLabel.textColor = .secondaryLabelColor

        searchField.delegate = self
        searchField.placeholderString = "Search name, path, bundle ID, or PID"

        rulesButton.target = self
        rulesButton.action = #selector(openRulesWorkspace)

        pauseButton.target = self
        pauseButton.action = #selector(togglePause)
        pauseButton.setButtonType(.pushOnPushOff)

        footerLabel.font = .monospacedSystemFont(ofSize: 12, weight: .medium)
    }

    private func configureTable() {
        tableView.headerView = NSTableHeaderView()
        tableView.usesAlternatingRowBackgroundColors = true
        tableView.allowsMultipleSelection = true
        tableView.rowHeight = 26
        tableView.delegate = self
        tableView.dataSource = self
        tableView.columnAutoresizingStyle = .lastColumnOnlyAutoresizingStyle
        configureColumns(for: tableView)

        tableScrollView.documentView = tableView
        tableScrollView.hasVerticalScroller = true
        tableScrollView.borderType = .bezelBorder
        tableScrollView.translatesAutoresizingMaskIntoConstraints = false
    }

    private func configureOutline() {
        outlineView.headerView = NSTableHeaderView()
        outlineView.usesAlternatingRowBackgroundColors = true
        outlineView.allowsMultipleSelection = true
        outlineView.rowHeight = 26
        outlineView.delegate = self
        outlineView.dataSource = self
        outlineView.columnAutoresizingStyle = .lastColumnOnlyAutoresizingStyle
        outlineView.indentationPerLevel = 14
        configureColumns(for: outlineView)
        outlineView.outlineTableColumn = outlineView.tableColumn(withIdentifier: NSUserInterfaceItemIdentifier("name"))
        outlineView.sortDescriptors = [NSSortDescriptor(key: ProcessSortField.footprint.rawValue, ascending: false)]

        outlineScrollView.documentView = outlineView
        outlineScrollView.hasVerticalScroller = true
        outlineScrollView.borderType = .bezelBorder
        outlineScrollView.translatesAutoresizingMaskIntoConstraints = false
        outlineScrollView.isHidden = true
    }

    private func configureColumns(for tableLikeView: NSTableView) {
        let columns: [(identifier: String, title: String, width: CGFloat)] = [
            ("icon", "", 32),
            ("name", "Name", 260),
            ("pid", "PID", 84),
            ("cpu", "CPU", 90),
            ("footprint", "Footprint", 120),
            ("diskRead", "Disk Read", 120),
            ("diskWrite", "Disk Write", 120)
        ]

        for column in columns {
            let tableColumn = NSTableColumn(identifier: NSUserInterfaceItemIdentifier(column.identifier))
            tableColumn.title = column.title
            tableColumn.width = column.width
            tableColumn.minWidth = column.width

            switch column.identifier {
            case "name":
                tableColumn.sortDescriptorPrototype = NSSortDescriptor(key: ProcessSortField.name.rawValue, ascending: true)
            case "pid":
                tableColumn.sortDescriptorPrototype = NSSortDescriptor(key: ProcessSortField.pid.rawValue, ascending: true)
            case "cpu":
                tableColumn.sortDescriptorPrototype = NSSortDescriptor(key: ProcessSortField.cpu.rawValue, ascending: false)
            case "footprint":
                tableColumn.sortDescriptorPrototype = NSSortDescriptor(key: ProcessSortField.footprint.rawValue, ascending: false)
            default:
                break
            }

            tableLikeView.addTableColumn(tableColumn)
        }

        tableLikeView.sortDescriptors = [NSSortDescriptor(key: ProcessSortField.footprint.rawValue, ascending: false)]
    }

    private func layoutViews() {
        let controlsStack = NSStackView(views: [titleLabel, searchField, rulesButton, pauseButton])
        controlsStack.orientation = .horizontal
        controlsStack.alignment = .centerY
        controlsStack.spacing = 12
        controlsStack.translatesAutoresizingMaskIntoConstraints = false
        statusLabel.translatesAutoresizingMaskIntoConstraints = false
        footerLabel.translatesAutoresizingMaskIntoConstraints = false

        statusLabel.setContentCompressionResistancePriority(.required, for: .vertical)
        footerLabel.setContentCompressionResistancePriority(.required, for: .vertical)
        tableScrollView.setContentCompressionResistancePriority(.defaultLow, for: .vertical)
        tableScrollView.setContentHuggingPriority(.defaultLow, for: .vertical)
        outlineScrollView.setContentCompressionResistancePriority(.defaultLow, for: .vertical)
        outlineScrollView.setContentHuggingPriority(.defaultLow, for: .vertical)

        view.addSubview(controlsStack)
        view.addSubview(statusLabel)
        view.addSubview(tableScrollView)
        view.addSubview(outlineScrollView)
        view.addSubview(footerLabel)

        NSLayoutConstraint.activate([
            controlsStack.topAnchor.constraint(equalTo: view.topAnchor, constant: 18),
            controlsStack.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 18),
            controlsStack.trailingAnchor.constraint(lessThanOrEqualTo: view.trailingAnchor, constant: -18),
            searchField.widthAnchor.constraint(greaterThanOrEqualToConstant: 360),
            searchField.widthAnchor.constraint(lessThanOrEqualToConstant: 520),

            statusLabel.topAnchor.constraint(equalTo: controlsStack.bottomAnchor, constant: 8),
            statusLabel.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 18),
            statusLabel.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -18),

            tableScrollView.topAnchor.constraint(equalTo: statusLabel.bottomAnchor, constant: 8),
            tableScrollView.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 18),
            tableScrollView.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -18),
            tableScrollView.bottomAnchor.constraint(equalTo: footerLabel.topAnchor, constant: -10),
            tableScrollView.heightAnchor.constraint(greaterThanOrEqualToConstant: 320),

            outlineScrollView.topAnchor.constraint(equalTo: statusLabel.bottomAnchor, constant: 8),
            outlineScrollView.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 18),
            outlineScrollView.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -18),
            outlineScrollView.bottomAnchor.constraint(equalTo: footerLabel.topAnchor, constant: -10),
            outlineScrollView.heightAnchor.constraint(greaterThanOrEqualToConstant: 320),

            footerLabel.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 18),
            footerLabel.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -18),
            footerLabel.bottomAnchor.constraint(equalTo: view.bottomAnchor, constant: -18)
        ])
    }

    private func setActiveContentMode(_ mode: SidebarViewMode) {
        let usesOutline = mode != .flat
        tableScrollView.isHidden = usesOutline
        outlineScrollView.isHidden = !usesOutline
    }

    private func syncSortDescriptors(for sortState: ProcessSortState, mode: SidebarViewMode) {
        let descriptor = NSSortDescriptor(key: sortState.field.rawValue, ascending: sortState.ascending)
        isApplyingSortDescriptorsProgrammatically = true
        defer { isApplyingSortDescriptorsProgrammatically = false }

        if mode == .flat {
            if tableView.sortDescriptors != [descriptor] {
                tableView.sortDescriptors = [descriptor]
            }
        } else if outlineView.sortDescriptors != [descriptor] {
            outlineView.sortDescriptors = [descriptor]
        }
    }

    private func rebuildOutlineIndex() {
        outlineRowsByNodeID = [:]
        outlineChildrenByNodeID = [:]
        outlineRootNodeIDs = outlineRoots.map(\.nodeID)
        outlineRoots.forEach(indexOutlineRow)
    }

    private func indexOutlineRow(_ row: OutlineRowModel) {
        outlineRowsByNodeID[row.nodeID] = row
        outlineChildrenByNodeID[row.nodeID] = row.children.map(\.nodeID)
        row.children.forEach(indexOutlineRow)
    }

    private func applyTableChanges(from previousStableKeys: [String], to newStableKeys: [String]) {
        guard !previousStableKeys.isEmpty else {
            tableView.reloadData()
            return
        }

        let difference = newStableKeys.difference(from: previousStableKeys)
        let insertionCount = difference.insertions.count
        let removalCount = difference.removals.count

        if insertionCount + removalCount > 120 {
            tableView.reloadData()
            return
        }

        tableView.beginUpdates()

        let removals = difference.removals.sorted { lhs, rhs in
            switch (lhs, rhs) {
            case let (.remove(leftOffset, _, _), .remove(rightOffset, _, _)):
                return leftOffset > rightOffset
            default:
                return false
            }
        }

        for change in removals {
            if case let .remove(offset, _, _) = change {
                tableView.removeRows(at: IndexSet(integer: offset), withAnimation: [.effectFade, .slideUp])
            }
        }

        let insertions = difference.insertions.sorted { lhs, rhs in
            switch (lhs, rhs) {
            case let (.insert(leftOffset, _, _), .insert(rightOffset, _, _)):
                return leftOffset < rightOffset
            default:
                return false
            }
        }

        for change in insertions {
            if case let .insert(offset, _, _) = change {
                tableView.insertRows(at: IndexSet(integer: offset), withAnimation: [.effectFade, .slideDown])
            }
        }

        tableView.endUpdates()
        tableView.reloadData(
            forRowIndexes: IndexSet(integersIn: 0..<rows.count),
            columnIndexes: IndexSet(integersIn: 0..<tableView.tableColumns.count)
        )
    }

    private func restoreFlatSelection() {
        let rowIndexes = rows.enumerated().compactMap { index, row in
            visibleSelectedTargets.contains(row.target) ? index : nil
        }

        isApplyingSelectionProgrammatically = true
        tableView.selectRowIndexes(IndexSet(rowIndexes), byExtendingSelection: false)
        isApplyingSelectionProgrammatically = false
    }

    private func restoreOutlineSelection() {
        let rowIndexes = IndexSet((0..<outlineView.numberOfRows).compactMap { rowIndex in
            guard let nodeID = outlineView.item(atRow: rowIndex) as? String,
                  let row = outlineRowsByNodeID[nodeID] else {
                return nil
            }
            return visibleSelectedTargets.contains(row.target) ? rowIndex : nil
        })

        isApplyingSelectionProgrammatically = true
        outlineView.selectRowIndexes(rowIndexes, byExtendingSelection: false)
        isApplyingSelectionProgrammatically = false
    }

    private func restoreOutlineExpansion(isSearchActive: Bool) {
        let validNodeIDs = Set(outlineRowsByNodeID.keys)
        let nodeIDsToExpand = outlineExpansionState.expansionTargetNodeIDs(
            for: mode,
            visibleRows: outlineRoots,
            validNodeIDs: validNodeIDs,
            rootNodeIDs: outlineRootNodeIDs,
            isSearchActive: isSearchActive
        )

        isApplyingOutlineExpansionProgrammatically = true
        defer { isApplyingOutlineExpansionProgrammatically = false }

        for nodeID in validNodeIDs {
            outlineView.collapseItem(nodeID, collapseChildren: false)
        }
        for nodeID in orderedExpandableNodeIDs(in: outlineRoots, expandedNodeIDs: nodeIDsToExpand) {
            outlineView.expandItem(nodeID, expandChildren: false)
        }
    }

    private func orderedExpandableNodeIDs(
        in rows: [OutlineRowModel],
        expandedNodeIDs: Set<String>
    ) -> [String] {
        rows.reduce(into: [String]()) { partialResult, row in
            guard !row.children.isEmpty else {
                return
            }
            if expandedNodeIDs.contains(row.nodeID) {
                partialResult.append(row.nodeID)
            }
            partialResult.append(contentsOf: orderedExpandableNodeIDs(in: row.children, expandedNodeIDs: expandedNodeIDs))
        }
    }

    private func restoreScrollOrigin(of scrollView: NSScrollView, to origin: CGPoint) {
        scrollView.contentView.scroll(to: origin)
        scrollView.reflectScrolledClipView(scrollView.contentView)
    }

    private func footerText(for totals: SelectionTotals) -> String {
        guard totals.selectedCount > 0 else {
            return "No selection"
        }

        var parts = [
            "\(totals.selectedCount) selected",
            "Footprint \(totals.footprint.text)",
            "Resident \(totals.resident.text)",
            "CPU \(totals.cpu.text)"
        ]

        if totals.hiddenSelectionCount > 0 {
            parts.append("\(totals.hiddenSelectionCount) hidden by search")
        }

        return parts.joined(separator: "  •  ")
    }

    @objc
    private func togglePause() {
        delegate?.processListViewController(self, didChangePauseState: pauseButton.state == .on)
    }

    @objc
    private func openRulesWorkspace() {
        delegate?.processListViewControllerDidRequestRulesWorkspace(self)
    }

    func numberOfRows(in tableView: NSTableView) -> Int {
        rows.count
    }

    func outlineView(_ outlineView: NSOutlineView, numberOfChildrenOfItem item: Any?) -> Int {
        guard let nodeID = item as? String else {
            return outlineRootNodeIDs.count
        }
        return outlineChildrenByNodeID[nodeID]?.count ?? 0
    }

    func outlineView(_ outlineView: NSOutlineView, child index: Int, ofItem item: Any?) -> Any {
        let nodeIDs = (item as? String).flatMap { outlineChildrenByNodeID[$0] } ?? outlineRootNodeIDs
        return nodeIDs[index]
    }

    func outlineView(_ outlineView: NSOutlineView, isItemExpandable item: Any) -> Bool {
        guard let nodeID = item as? String else {
            return false
        }
        return !(outlineChildrenByNodeID[nodeID] ?? []).isEmpty
    }

    func tableView(_ tableView: NSTableView, viewFor tableColumn: NSTableColumn?, row: Int) -> NSView? {
        guard row < rows.count, let tableColumn else {
            return nil
        }
        return view(for: tableColumn, rowModel: rows[row])
    }

    func outlineView(_ outlineView: NSOutlineView, viewFor tableColumn: NSTableColumn?, item: Any) -> NSView? {
        guard let nodeID = item as? String,
              let row = outlineRowsByNodeID[nodeID],
              let tableColumn else {
            return nil
        }
        return view(for: tableColumn, rowModel: row)
    }

    func tableViewSelectionDidChange(_ notification: Notification) {
        guard notification.object as? NSTableView === tableView,
              !isApplyingSelectionProgrammatically else {
            return
        }

        let selectedTargets = Set(tableView.selectedRowIndexes.compactMap { index in
            rows.indices.contains(index) ? rows[index].target : nil
        })
        delegate?.processListViewController(
            self,
            didUpdateVisibleSelection: selectedTargets,
            visibleTargets: visibleTargets
        )
    }

    func outlineViewSelectionDidChange(_ notification: Notification) {
        guard notification.object as? NSOutlineView === outlineView,
              !isApplyingSelectionProgrammatically else {
            return
        }

        let selectedTargets: Set<SelectionTarget> = Set(outlineView.selectedRowIndexes.compactMap { rowIndex in
            guard let nodeID = outlineView.item(atRow: rowIndex) as? String,
                  let row = outlineRowsByNodeID[nodeID] else {
                return nil
            }
            return row.target
        })

        delegate?.processListViewController(
            self,
            didUpdateVisibleSelection: selectedTargets,
            visibleTargets: visibleTargets
        )
    }

    func tableView(_ tableView: NSTableView, sortDescriptorsDidChange oldDescriptors: [NSSortDescriptor]) {
        _ = oldDescriptors
        guard !isApplyingSortDescriptorsProgrammatically else {
            return
        }
        guard let descriptor = tableView.sortDescriptors.first,
              let key = descriptor.key,
              let field = ProcessSortField(rawValue: key) else {
            return
        }

        delegate?.processListViewController(
            self,
            didUpdateSort: ProcessSortState(field: field, ascending: descriptor.ascending)
        )
    }

    func controlTextDidChange(_ obj: Notification) {
        _ = obj
        delegate?.processListViewController(self, didUpdateSearchQuery: searchField.stringValue)
    }

    func outlineViewItemDidExpand(_ notification: Notification) {
        guard !isApplyingOutlineExpansionProgrammatically,
              !hasActiveSearchQuery,
              let nodeID = notification.userInfo?["NSObject"] as? String else {
            return
        }
        outlineExpansionState.recordExpanded(nodeID, in: mode)
    }

    func outlineViewItemDidCollapse(_ notification: Notification) {
        guard !isApplyingOutlineExpansionProgrammatically,
              !hasActiveSearchQuery,
              let nodeID = notification.userInfo?["NSObject"] as? String else {
            return
        }
        outlineExpansionState.recordCollapsed(nodeID, in: mode)
    }

    private func view(for tableColumn: NSTableColumn, rowModel: ProcessRowModel) -> NSView? {
        switch tableColumn.identifier.rawValue {
        case "icon":
            return makeIconView(iconLookupPath: rowModel.iconLookupPath)
        case "name":
            return makeTextCell(
                identifier: "nameCell",
                text: rowModel.displayName,
                tooltip: rowModel.subtitle,
                alignment: .left,
                monospaced: false
            )
        case "pid":
            return makeTextCell(identifier: "pidCell", text: "\(rowModel.identity.pid)", tooltip: nil, alignment: .right, monospaced: true)
        case "cpu":
            return makeTextCell(identifier: "cpuCell", text: formatCPU(rowModel.cpuPercent), tooltip: nil, alignment: .right, monospaced: true)
        case "footprint":
            return makeTextCell(identifier: "footprintCell", text: formatBytes(rowModel.footprintBytes), tooltip: nil, alignment: .right, monospaced: true)
        case "diskRead":
            return makeTextCell(identifier: "diskReadCell", text: formatBytes(rowModel.diskReadBytes), tooltip: nil, alignment: .right, monospaced: true)
        case "diskWrite":
            return makeTextCell(identifier: "diskWriteCell", text: formatBytes(rowModel.diskWriteBytes), tooltip: nil, alignment: .right, monospaced: true)
        default:
            return nil
        }
    }

    private func view(for tableColumn: NSTableColumn, rowModel: OutlineRowModel) -> NSView? {
        let tooltip = [rowModel.subtitle, rowModel.explanationText].compactMap { $0 }.joined(separator: "\n")

        switch tableColumn.identifier.rawValue {
        case "icon":
            return makeIconView(iconLookupPath: rowModel.iconLookupPath)
        case "name":
            return makeTextCell(
                identifier: "outlineNameCell",
                text: rowModel.displayName,
                tooltip: tooltip.isEmpty ? nil : tooltip,
                alignment: .left,
                monospaced: false
            )
        case "pid":
            return makeTextCell(identifier: "outlinePIDCell", text: rowModel.pid.map(String.init) ?? "—", tooltip: nil, alignment: .right, monospaced: true)
        case "cpu":
            return makeTextCell(identifier: "outlineCPUCell", text: formatCPU(rowModel.cpuPercent), tooltip: nil, alignment: .right, monospaced: true)
        case "footprint":
            return makeTextCell(identifier: "outlineFootprintCell", text: formatBytes(rowModel.footprintBytes), tooltip: nil, alignment: .right, monospaced: true)
        case "diskRead":
            return makeTextCell(identifier: "outlineDiskReadCell", text: formatBytes(rowModel.diskReadBytes), tooltip: nil, alignment: .right, monospaced: true)
        case "diskWrite":
            return makeTextCell(identifier: "outlineDiskWriteCell", text: formatBytes(rowModel.diskWriteBytes), tooltip: nil, alignment: .right, monospaced: true)
        default:
            return nil
        }
    }

    private func makeIconView(iconLookupPath: String?) -> NSView {
        let view = NSTableCellView(frame: .zero)
        let imageView = NSImageView(frame: NSRect(x: 8, y: 5, width: 16, height: 16))
        imageView.imageScaling = .scaleProportionallyDown
        imageView.image = icon(for: iconLookupPath)
        view.addSubview(imageView)
        return view
    }

    private func makeTextCell(
        identifier: String,
        text: String,
        tooltip: String?,
        alignment: NSTextAlignment,
        monospaced: Bool
    ) -> NSView {
        let cell = NSTableCellView(frame: .zero)
        let textField = NSTextField(labelWithString: text)
        textField.translatesAutoresizingMaskIntoConstraints = false
        textField.lineBreakMode = .byTruncatingMiddle
        textField.alignment = alignment
        textField.toolTip = tooltip
        textField.font = monospaced ? .monospacedSystemFont(ofSize: 12, weight: .regular) : .systemFont(ofSize: 12, weight: .regular)
        cell.identifier = NSUserInterfaceItemIdentifier(identifier)
        cell.addSubview(textField)
        cell.textField = textField

        NSLayoutConstraint.activate([
            textField.leadingAnchor.constraint(equalTo: cell.leadingAnchor, constant: 6),
            textField.trailingAnchor.constraint(equalTo: cell.trailingAnchor, constant: -6),
            textField.centerYAnchor.constraint(equalTo: cell.centerYAnchor)
        ])
        return cell
    }

    private func icon(for iconLookupPath: String?) -> NSImage {
        if let iconLookupPath,
           let cachedImage = iconCache[iconLookupPath] {
            return cachedImage
        }

        let image: NSImage
        if let iconLookupPath,
           FileManager.default.fileExists(atPath: iconLookupPath) {
            image = NSWorkspace.shared.icon(forFile: iconLookupPath)
        } else {
            image = NSImage(systemSymbolName: "terminal", accessibilityDescription: nil)
                ?? NSImage(named: NSImage.applicationIconName)
                ?? NSImage()
        }

        image.size = NSSize(width: 16, height: 16)
        if let iconLookupPath {
            iconCache[iconLookupPath] = image
        }
        return image
    }
}

final class InspectorViewController: NSViewController {
    weak var delegate: InspectorViewControllerDelegate?

    private let titleLabel = NSTextField(labelWithString: "")
    private let subtitleLabel = NSTextField(labelWithString: "")
    private let copyPathButton = NSButton(title: "Copy Path", target: nil, action: nil)
    private let copyCommandLineButton = NSButton(title: "Copy Command", target: nil, action: nil)
    private lazy var notifyButton = makeActionButton(title: RuleActionKind.notify.title, action: #selector(triggerNotify))
    private lazy var quitButton = makeActionButton(title: RuleActionKind.quit.title, action: #selector(triggerQuit))
    private lazy var forceQuitButton = makeActionButton(title: RuleActionKind.forceQuit.title, action: #selector(triggerForceQuit))
    private lazy var terminateButton = makeActionButton(title: RuleActionKind.terminate.title, action: #selector(triggerTerminate))
    private lazy var killTreeButton = makeActionButton(title: RuleActionKind.killTree.title, action: #selector(triggerKillTree))

    private let memberSummaryView = InspectorFieldView(title: "Selection Summary")
    private let inclusiveFootprintView = InspectorFieldView(title: "Inclusive Footprint")
    private let inclusiveResidentView = InspectorFieldView(title: "Inclusive Resident")
    private let inclusiveCPUView = InspectorFieldView(title: "Inclusive CPU")
    private let exclusiveFootprintView = InspectorFieldView(title: "Exclusive Footprint")
    private let exclusiveResidentView = InspectorFieldView(title: "Exclusive Resident")
    private let exclusiveCPUView = InspectorFieldView(title: "Exclusive CPU")
    private let representativeRootView = InspectorFieldView(title: "Representative Root")
    private let groupingExplanationView = InspectorFieldView(title: "Grouping Explanation")
    private let executablePathView = InspectorFieldView(title: "Executable Path")
    private let bundleIdentifierView = InspectorFieldView(title: "Bundle Identifier")
    private let parentPIDView = InspectorFieldView(title: "Parent PID")
    private let launchTimeView = InspectorFieldView(title: "Launch Time")
    private let rawNameView = InspectorFieldView(title: "Raw Name")
    private let namingConfidenceView = InspectorFieldView(title: "Naming Confidence")
    private let commandLineView = InspectorFieldView(title: "Command Line")
    private let workingDirectoryView = InspectorFieldView(title: "Current Working Directory")
    private let detailScrollView = NSScrollView()
    private let detailDocumentView = NSView(frame: .zero)
    private lazy var watchToggleButton = makeActionButton(title: "Watch", action: #selector(toggleWatch))
    private let diffSummaryView = InspectorFieldView(title: "Snapshot Diff")

    override func loadView() {
        view = NSView(frame: .zero)
        view.wantsLayer = true
        view.layer?.backgroundColor = NSColor.windowBackgroundColor.cgColor

        titleLabel.font = .systemFont(ofSize: 18, weight: .semibold)
        subtitleLabel.font = .systemFont(ofSize: 12, weight: .regular)
        subtitleLabel.textColor = .secondaryLabelColor

        copyPathButton.target = self
        copyPathButton.action = #selector(copyPath)

        copyCommandLineButton.target = self
        copyCommandLineButton.action = #selector(copyCommandLine)

        let actionsStack = NSStackView(views: [copyPathButton, copyCommandLineButton, watchToggleButton])
        actionsStack.orientation = .horizontal
        actionsStack.spacing = 8
        actionsStack.alignment = .centerY

        let destructiveActionsStack = NSStackView(views: [
            notifyButton,
            quitButton,
            forceQuitButton,
            terminateButton,
            killTreeButton
        ])
        destructiveActionsStack.orientation = .horizontal
        destructiveActionsStack.alignment = .centerY
        destructiveActionsStack.distribution = .fillEqually
        destructiveActionsStack.spacing = 6

        let metricsStack = NSStackView(views: [
            inclusiveFootprintView,
            inclusiveResidentView,
            inclusiveCPUView
        ])
        metricsStack.orientation = .vertical
        metricsStack.spacing = 10

        let stickyHeaderStack = NSStackView(views: [
            titleLabel,
            subtitleLabel,
            actionsStack,
            destructiveActionsStack,
            memberSummaryView,
            metricsStack
        ])
        stickyHeaderStack.orientation = .vertical
        stickyHeaderStack.spacing = 12
        stickyHeaderStack.translatesAutoresizingMaskIntoConstraints = false

        let detailStack = NSStackView(views: [
            exclusiveFootprintView,
            exclusiveResidentView,
            exclusiveCPUView,
            representativeRootView,
            groupingExplanationView,
            executablePathView,
            bundleIdentifierView,
            parentPIDView,
            launchTimeView,
            rawNameView,
            namingConfidenceView,
            commandLineView,
            workingDirectoryView,
            diffSummaryView
        ])
        detailStack.orientation = .vertical
        detailStack.spacing = 12
        detailStack.translatesAutoresizingMaskIntoConstraints = false

        let divider = NSBox()
        divider.boxType = .separator
        divider.translatesAutoresizingMaskIntoConstraints = false

        detailDocumentView.translatesAutoresizingMaskIntoConstraints = false
        detailDocumentView.addSubview(detailStack)

        detailScrollView.documentView = detailDocumentView
        detailScrollView.hasVerticalScroller = true
        detailScrollView.autohidesScrollers = false
        detailScrollView.drawsBackground = false
        detailScrollView.borderType = .noBorder
        detailScrollView.translatesAutoresizingMaskIntoConstraints = false

        view.addSubview(stickyHeaderStack)
        view.addSubview(divider)
        view.addSubview(detailScrollView)

        detailScrollView.setContentCompressionResistancePriority(.defaultLow, for: .vertical)
        detailScrollView.setContentHuggingPriority(.defaultLow, for: .vertical)
        stickyHeaderStack.setContentCompressionResistancePriority(.required, for: .vertical)

        NSLayoutConstraint.activate([
            stickyHeaderStack.topAnchor.constraint(equalTo: view.topAnchor, constant: 18),
            stickyHeaderStack.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 18),
            stickyHeaderStack.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -18),

            divider.topAnchor.constraint(equalTo: stickyHeaderStack.bottomAnchor, constant: 14),
            divider.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 18),
            divider.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -18),

            detailScrollView.topAnchor.constraint(equalTo: divider.bottomAnchor, constant: 12),
            detailScrollView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            detailScrollView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            detailScrollView.bottomAnchor.constraint(equalTo: view.bottomAnchor),

            detailStack.topAnchor.constraint(equalTo: detailDocumentView.topAnchor, constant: 6),
            detailStack.leadingAnchor.constraint(equalTo: detailDocumentView.leadingAnchor, constant: 18),
            detailStack.trailingAnchor.constraint(equalTo: detailDocumentView.trailingAnchor, constant: -18),
            detailStack.bottomAnchor.constraint(equalTo: detailDocumentView.bottomAnchor, constant: -18),
            detailDocumentView.widthAnchor.constraint(equalTo: detailScrollView.contentView.widthAnchor)
        ])
    }

    func render(_ model: InspectorModel) {
        titleLabel.stringValue = model.title
        subtitleLabel.stringValue = model.subtitle
        [notifyButton, quitButton, forceQuitButton, terminateButton, killTreeButton].forEach { button in
            button.isEnabled = model.actionsEnabled
        }
        memberSummaryView.value = model.memberSummary
        inclusiveFootprintView.value = model.inclusiveFootprint
        inclusiveResidentView.value = model.inclusiveResident
        inclusiveCPUView.value = model.inclusiveCPU
        exclusiveFootprintView.value = model.exclusiveFootprint
        exclusiveResidentView.value = model.exclusiveResident
        exclusiveCPUView.value = model.exclusiveCPU
        representativeRootView.value = model.representativeRoot
        groupingExplanationView.value = model.groupingExplanation
        executablePathView.value = model.executablePath
        bundleIdentifierView.value = model.bundleIdentifier
        parentPIDView.value = model.parentPID
        launchTimeView.value = model.launchTime
        rawNameView.value = model.rawName
        namingConfidenceView.value = model.namingConfidence
        commandLineView.value = displayValue(for: model.commandLine)
        workingDirectoryView.value = displayValue(for: model.currentWorkingDirectory)
        copyPathButton.isEnabled = model.copyPathValue != nil
        copyCommandLineButton.isEnabled = model.copyCommandLineValue != nil
        watchToggleButton.isHidden = !model.watchToggleEnabled
        watchToggleButton.title = model.isWatched ? "Unwatch" : "Watch"
        if let diff = model.diffSummary {
            diffSummaryView.isHidden = false
            var lines: [String] = []
            lines.append("\(diff.historySpan)")
            if diff.addedCount > 0 { lines.append("+\(diff.addedCount) new") }
            if diff.removedCount > 0 { lines.append("-\(diff.removedCount) exited") }
            for (name, delta) in diff.topGrowth.prefix(3) {
                lines.append("\(name): \(delta)")
            }
            diffSummaryView.value = lines.joined(separator: "\n")
        } else {
            diffSummaryView.isHidden = true
        }
        representedObject = model
    }

    private func makeActionButton(title: String, action: Selector) -> NSButton {
        let button = NSButton(title: title, target: self, action: action)
        button.bezelStyle = .rounded
        return button
    }

    private func displayValue(for state: InspectorContextState) -> String {
        switch state {
        case let .value(value):
            return value
        case let .unavailable(reason):
            return reason
        case .loading:
            return "Loading…"
        }
    }

    @objc
    private func copyPath() {
        delegate?.inspectorViewControllerDidRequestCopyPath(self)
    }

    @objc
    private func copyCommandLine() {
        delegate?.inspectorViewControllerDidRequestCopyCommandLine(self)
    }

    @objc
    private func triggerNotify() {
        delegate?.inspectorViewController(self, didRequestAction: .notify)
    }

    @objc
    private func triggerQuit() {
        delegate?.inspectorViewController(self, didRequestAction: .quit)
    }

    @objc
    private func triggerForceQuit() {
        delegate?.inspectorViewController(self, didRequestAction: .forceQuit)
    }

    @objc
    private func triggerTerminate() {
        delegate?.inspectorViewController(self, didRequestAction: .terminate)
    }

    @objc
    private func triggerKillTree() {
        delegate?.inspectorViewController(self, didRequestAction: .killTree)
    }

    @objc
    private func toggleWatch() {
        delegate?.inspectorViewControllerDidRequestToggleWatch(self)
    }
}

final class InspectorFieldView: NSView {
    private let titleLabel = NSTextField(labelWithString: "")
    private let valueLabel = NSTextField(wrappingLabelWithString: "")

    var value: String = "" {
        didSet {
            valueLabel.stringValue = value
        }
    }

    init(title: String) {
        super.init(frame: .zero)

        titleLabel.stringValue = title
        titleLabel.font = .systemFont(ofSize: 11, weight: .semibold)
        titleLabel.textColor = .secondaryLabelColor
        valueLabel.font = .systemFont(ofSize: 12, weight: .regular)
        valueLabel.maximumNumberOfLines = 0
        valueLabel.lineBreakMode = .byWordWrapping

        let stack = NSStackView(views: [titleLabel, valueLabel])
        stack.orientation = .vertical
        stack.spacing = 4
        stack.translatesAutoresizingMaskIntoConstraints = false
        addSubview(stack)

        NSLayoutConstraint.activate([
            stack.topAnchor.constraint(equalTo: topAnchor),
            stack.leadingAnchor.constraint(equalTo: leadingAnchor),
            stack.trailingAnchor.constraint(equalTo: trailingAnchor),
            stack.bottomAnchor.constraint(equalTo: bottomAnchor)
        ])
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }
}

final class RulesWindowController: NSWindowController {
    private static let artifactWindowSize = NSSize(width: 1320, height: 860)
    private let rulesCoordinator: RulesCoordinator

    init(rulesCoordinator: RulesCoordinator) {
        self.rulesCoordinator = rulesCoordinator
        let viewController = RulesWorkspaceViewController(rulesCoordinator: rulesCoordinator)
        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 1240, height: 780),
            styleMask: [.titled, .closable, .miniaturizable, .resizable],
            backing: .buffered,
            defer: false
        )
        window.center()
        window.title = "Rules & Audit"
        window.contentViewController = viewController
        window.minSize = NSSize(width: 1080, height: 680)
        window.toolbarStyle = .unified
        window.isReleasedWhenClosed = false
        super.init(window: window)
    }

    @MainActor
    func exportWindowPNG(to path: String) throws {
        guard let window else {
            throw RulesWindowExportError.missingWindow
        }

        let exportFrame = NSRect(origin: .zero, size: Self.artifactWindowSize)
        window.setFrame(exportFrame, display: true)
        window.center()
        window.displayIfNeeded()

        guard let targetView = window.contentView else {
            throw RulesWindowExportError.missingContentView
        }

        targetView.layoutSubtreeIfNeeded()
        let bounds = targetView.bounds
        guard let bitmap = targetView.bitmapImageRepForCachingDisplay(in: bounds) else {
            throw RulesWindowExportError.bitmapCreationFailed
        }

        targetView.cacheDisplay(in: bounds, to: bitmap)
        guard let data = bitmap.representation(using: .png, properties: [:]) else {
            throw RulesWindowExportError.encodingFailed
        }

        let url = URL(fileURLWithPath: path)
        try FileManager.default.createDirectory(
            at: url.deletingLastPathComponent(),
            withIntermediateDirectories: true
        )
        try data.write(to: url, options: .atomic)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }
}

private enum RulesWindowExportError: Error {
    case missingWindow
    case missingContentView
    case bitmapCreationFailed
    case encodingFailed
}

final class RulesWorkspaceViewController: NSViewController {
    private let rulesCoordinator: RulesCoordinator
    private let rulesTableView = NSTableView()
    private let previewTableView = NSTableView()
    private let auditTableView = NSTableView()
    private let statusLabel = NSTextField(labelWithString: "")
    private let nameField = NSTextField()
    private let matcherTypePopup = NSPopUpButton()
    private let matcherValueField = NSTextField()
    private let runtimeKindPopup = NSPopUpButton()
    private let actionPopup = NSPopUpButton()
    private let triggerPopup = NSPopUpButton()
    private let cooldownField = NSTextField()
    private let enabledButton = NSButton(checkboxWithTitle: "Enabled", target: nil, action: nil)
    private let dryRunButton = NSButton(checkboxWithTitle: "Dry Run Only", target: nil, action: nil)
    private let confirmButton = NSButton(checkboxWithTitle: "Confirm First", target: nil, action: nil)
    private let requiresSelectionButton = NSButton(checkboxWithTitle: "Requires Selection", target: nil, action: nil)
    private let blockForegroundButton = NSButton(checkboxWithTitle: "Protect Foreground App", target: nil, action: nil)
    private let hiddenOnlyButton = NSButton(checkboxWithTitle: "Hidden Only", target: nil, action: nil)
    private let previewSummaryLabel = NSTextField(labelWithString: "No rule selected.")
    private let addRuleButton = NSButton(title: "Add Rule", target: nil, action: nil)
    private let deleteRuleButton = NSButton(title: "Delete", target: nil, action: nil)
    private let saveRuleButton = NSButton(title: "Save Rule", target: nil, action: nil)

    private var selectedRuleID: UUID?
    private var draftRule: KillRule?
    private var previewEvaluation: RuleEvaluation?

    init(rulesCoordinator: RulesCoordinator) {
        self.rulesCoordinator = rulesCoordinator
        super.init(nibName: nil, bundle: nil)
    }

    override func loadView() {
        view = NSView(frame: .zero)
        view.wantsLayer = true
        view.layer?.backgroundColor = NSColor.windowBackgroundColor.cgColor
        configureTables()
        configureControls()
        layoutViews()
    }

    override func viewDidLoad() {
        super.viewDidLoad()

        rulesCoordinator.onStateDidChange = { [weak self] in
            self?.reloadFromCoordinator()
        }
        reloadFromCoordinator()
    }

    private func configureTables() {
        configureRulesTable()
        configurePreviewTable()
        configureAuditTable()
    }

    private func configureRulesTable() {
        rulesTableView.delegate = self
        rulesTableView.dataSource = self
        rulesTableView.headerView = nil
        rulesTableView.rowHeight = 28
        rulesTableView.usesAlternatingRowBackgroundColors = true

        let nameColumn = NSTableColumn(identifier: NSUserInterfaceItemIdentifier("ruleName"))
        nameColumn.title = "Rule"
        nameColumn.width = 200
        rulesTableView.addTableColumn(nameColumn)
    }

    private func configurePreviewTable() {
        previewTableView.delegate = self
        previewTableView.dataSource = self
        previewTableView.rowHeight = 28
        previewTableView.usesAlternatingRowBackgroundColors = true

        [
            ("matchName", "Match", CGFloat(220)),
            ("matchPID", "PID", CGFloat(84)),
            ("matchAction", "Action", CGFloat(120)),
            ("matchFootprint", "Projected Reclaim", CGFloat(140)),
            ("matchReason", "Reasons", CGFloat(420))
        ].forEach { identifier, title, width in
            let column = NSTableColumn(identifier: NSUserInterfaceItemIdentifier(identifier))
            column.title = title
            column.width = width
            previewTableView.addTableColumn(column)
        }
    }

    private func configureAuditTable() {
        auditTableView.delegate = self
        auditTableView.dataSource = self
        auditTableView.rowHeight = 28
        auditTableView.usesAlternatingRowBackgroundColors = true

        [
            ("auditTime", "Time", CGFloat(150)),
            ("auditRule", "Rule", CGFloat(180)),
            ("auditTarget", "Target", CGFloat(220)),
            ("auditAction", "Action", CGFloat(120)),
            ("auditResult", "Result", CGFloat(110)),
            ("auditDetail", "Detail", CGFloat(420))
        ].forEach { identifier, title, width in
            let column = NSTableColumn(identifier: NSUserInterfaceItemIdentifier(identifier))
            column.title = title
            column.width = width
            auditTableView.addTableColumn(column)
        }
    }

    private func configureControls() {
        nameField.placeholderString = "Rule name"
        matcherValueField.placeholderString = RuleMatcherEditorKind.exactName.placeholder
        cooldownField.placeholderString = "30"

        RuleMatcherEditorKind.allCases.forEach { matcherTypePopup.addItem(withTitle: $0.title) }
        RuleActionKind.allCases.forEach { actionPopup.addItem(withTitle: $0.title) }
        RuleTriggerKind.allCases.forEach { triggerPopup.addItem(withTitle: $0.title) }
        RuntimeKind.allCases.forEach { runtimeKindPopup.addItem(withTitle: $0.rawValue) }

        [nameField, matcherValueField, cooldownField].forEach { control in
            control.target = self
            control.action = #selector(formControlChanged)
        }

        [matcherTypePopup, runtimeKindPopup, actionPopup, triggerPopup].forEach { popup in
            popup.target = self
            popup.action = #selector(formControlChanged)
        }

        [enabledButton, dryRunButton, confirmButton, requiresSelectionButton, blockForegroundButton, hiddenOnlyButton].forEach { button in
            button.target = self
            button.action = #selector(formControlChanged)
        }

        addRuleButton.target = self
        addRuleButton.action = #selector(addRule)

        deleteRuleButton.target = self
        deleteRuleButton.action = #selector(deleteRule)

        saveRuleButton.target = self
        saveRuleButton.action = #selector(saveRule)

        statusLabel.font = .systemFont(ofSize: 11, weight: .regular)
        statusLabel.textColor = .secondaryLabelColor
        previewSummaryLabel.font = .systemFont(ofSize: 12, weight: .medium)
        previewSummaryLabel.textColor = .secondaryLabelColor
    }

    private func layoutViews() {
        let rootSplitView = NSSplitView()
        rootSplitView.isVertical = true
        rootSplitView.dividerStyle = .thin
        rootSplitView.translatesAutoresizingMaskIntoConstraints = false

        let leftContainer = NSView()
        leftContainer.translatesAutoresizingMaskIntoConstraints = false

        let leftButtons = NSStackView(views: [addRuleButton, deleteRuleButton])
        leftButtons.orientation = .horizontal
        leftButtons.spacing = 8
        leftButtons.translatesAutoresizingMaskIntoConstraints = false

        let rulesScrollView = NSScrollView()
        rulesScrollView.documentView = rulesTableView
        rulesScrollView.hasVerticalScroller = true
        rulesScrollView.borderType = .bezelBorder
        rulesScrollView.translatesAutoresizingMaskIntoConstraints = false

        leftContainer.addSubview(leftButtons)
        leftContainer.addSubview(rulesScrollView)

        let rightContainer = NSView()
        rightContainer.translatesAutoresizingMaskIntoConstraints = false

        let formStack = NSStackView(views: [
            makeLabeledRow(title: "Name", view: nameField),
            makeLabeledRow(title: "Matcher", view: matcherTypePopup),
            makeLabeledRow(title: "Matcher Value", view: matcherValueField),
            makeLabeledRow(title: "Runtime Kind", view: runtimeKindPopup),
            makeLabeledRow(title: "Action", view: actionPopup),
            makeLabeledRow(title: "Trigger", view: triggerPopup),
            makeLabeledRow(title: "Cooldown (s)", view: cooldownField),
            checkboxStack(),
            saveRuleButton
        ])
        formStack.orientation = .vertical
        formStack.spacing = 10
        formStack.translatesAutoresizingMaskIntoConstraints = false

        let previewScrollView = NSScrollView()
        previewScrollView.documentView = previewTableView
        previewScrollView.hasVerticalScroller = true
        previewScrollView.borderType = .bezelBorder
        previewScrollView.translatesAutoresizingMaskIntoConstraints = false

        let auditScrollView = NSScrollView()
        auditScrollView.documentView = auditTableView
        auditScrollView.hasVerticalScroller = true
        auditScrollView.borderType = .bezelBorder
        auditScrollView.translatesAutoresizingMaskIntoConstraints = false

        let previewTitle = NSTextField(labelWithString: "Dry-Run Preview")
        previewTitle.font = .systemFont(ofSize: 14, weight: .semibold)
        let auditTitle = NSTextField(labelWithString: "Audit Log")
        auditTitle.font = .systemFont(ofSize: 14, weight: .semibold)

        let contentStack = NSStackView(views: [
            statusLabel,
            formStack,
            previewTitle,
            previewSummaryLabel,
            previewScrollView,
            auditTitle,
            auditScrollView
        ])
        contentStack.orientation = .vertical
        contentStack.spacing = 12
        contentStack.translatesAutoresizingMaskIntoConstraints = false

        let contentScrollView = NSScrollView()
        contentScrollView.borderType = .noBorder
        contentScrollView.hasVerticalScroller = true
        contentScrollView.drawsBackground = false
        contentScrollView.translatesAutoresizingMaskIntoConstraints = false
        contentScrollView.documentView = contentStack

        rightContainer.addSubview(contentScrollView)

        rootSplitView.addArrangedSubview(leftContainer)
        rootSplitView.addArrangedSubview(rightContainer)
        rootSplitView.setHoldingPriority(.defaultHigh, forSubviewAt: 0)

        view.addSubview(rootSplitView)

        NSLayoutConstraint.activate([
            rootSplitView.topAnchor.constraint(equalTo: view.topAnchor, constant: 18),
            rootSplitView.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 18),
            rootSplitView.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -18),
            rootSplitView.bottomAnchor.constraint(equalTo: view.bottomAnchor, constant: -18),

            leftContainer.widthAnchor.constraint(equalToConstant: 260),
            leftButtons.topAnchor.constraint(equalTo: leftContainer.topAnchor),
            leftButtons.leadingAnchor.constraint(equalTo: leftContainer.leadingAnchor),
            leftButtons.trailingAnchor.constraint(lessThanOrEqualTo: leftContainer.trailingAnchor),
            rulesScrollView.topAnchor.constraint(equalTo: leftButtons.bottomAnchor, constant: 10),
            rulesScrollView.leadingAnchor.constraint(equalTo: leftContainer.leadingAnchor),
            rulesScrollView.trailingAnchor.constraint(equalTo: leftContainer.trailingAnchor),
            rulesScrollView.bottomAnchor.constraint(equalTo: leftContainer.bottomAnchor),

            contentScrollView.topAnchor.constraint(equalTo: rightContainer.topAnchor),
            contentScrollView.leadingAnchor.constraint(equalTo: rightContainer.leadingAnchor),
            contentScrollView.trailingAnchor.constraint(equalTo: rightContainer.trailingAnchor),
            contentScrollView.bottomAnchor.constraint(equalTo: rightContainer.bottomAnchor),
            contentStack.widthAnchor.constraint(equalTo: contentScrollView.widthAnchor),
            previewScrollView.heightAnchor.constraint(equalToConstant: 220),
            auditScrollView.heightAnchor.constraint(equalToConstant: 220)
        ])
    }

    private func reloadFromCoordinator() {
        rulesTableView.reloadData()
        auditTableView.reloadData()
        statusLabel.stringValue = rulesCoordinator.lastStatusMessage ?? "Rules default to dry-run and confirmation-first safeguards."

        if let selectedRuleID, rulesCoordinator.rule(id: selectedRuleID) != nil {
            selectRule(with: selectedRuleID, updateSelection: true)
            return
        }

        if let firstRule = rulesCoordinator.rules.first {
            selectRule(with: firstRule.id, updateSelection: true)
        } else {
            selectedRuleID = nil
            draftRule = nil
            previewEvaluation = nil
            previewSummaryLabel.stringValue = "No rules saved. Add a rule to preview matches."
            previewTableView.reloadData()
            clearForm()
        }
    }

    private func selectRule(with id: UUID, updateSelection: Bool) {
        selectedRuleID = id
        let rowIndex = rulesCoordinator.rules.firstIndex { $0.id == id } ?? -1
        if updateSelection, rowIndex >= 0 {
            rulesTableView.selectRowIndexes(IndexSet(integer: rowIndex), byExtendingSelection: false)
        }

        guard let rule = rulesCoordinator.rule(id: id) else {
            return
        }
        applyForm(rule)
        updateDraftAndPreview()
    }

    private func applyForm(_ rule: KillRule) {
        nameField.stringValue = rule.name
        enabledButton.state = rule.enabled ? .on : .off
        dryRunButton.state = rule.safeguards.dryRunOnly ? .on : .off
        confirmButton.state = rule.safeguards.confirmBeforeAction ? .on : .off
        requiresSelectionButton.state = rule.safeguards.requiresSelection ? .on : .off
        blockForegroundButton.state = rule.safeguards.blockForegroundApp ? .on : .off
        hiddenOnlyButton.state = rule.safeguards.hiddenOnly ? .on : .off
        cooldownField.stringValue = String(Int(rule.safeguards.cooldownSeconds))

        let matcherKind = RuleMatcherEditorKind(rule.matcher)
        matcherTypePopup.selectItem(at: matcherKind.index)
        matcherValueField.stringValue = matcherKind.valueText(from: rule.matcher)
        matcherValueField.placeholderString = matcherKind.placeholder

        if case let .runtimeKind(runtimeKind) = rule.matcher {
            runtimeKindPopup.selectItem(withTitle: runtimeKind.rawValue)
        } else {
            runtimeKindPopup.selectItem(withTitle: RuntimeKind.unknown.rawValue)
        }
        runtimeKindPopup.isHidden = !matcherKind.usesRuntimePopup

        actionPopup.selectItem(withTitle: rule.action.title)
        triggerPopup.selectItem(withTitle: rule.trigger.kind.title)
    }

    private func clearForm() {
        nameField.stringValue = ""
        matcherTypePopup.selectItem(at: 0)
        matcherValueField.stringValue = ""
        matcherValueField.placeholderString = RuleMatcherEditorKind.exactName.placeholder
        runtimeKindPopup.selectItem(withTitle: RuntimeKind.unknown.rawValue)
        runtimeKindPopup.isHidden = true
        actionPopup.selectItem(withTitle: RuleActionKind.notify.title)
        triggerPopup.selectItem(withTitle: RuleTriggerKind.manual.title)
        cooldownField.stringValue = "30"
        enabledButton.state = .off
        dryRunButton.state = .on
        confirmButton.state = .on
        requiresSelectionButton.state = .on
        blockForegroundButton.state = .on
        hiddenOnlyButton.state = .off
    }

    private func updateDraftAndPreview() {
        guard let draftRule = makeDraftRule() else {
            self.draftRule = nil
            previewEvaluation = nil
            previewSummaryLabel.stringValue = "Complete the rule fields to preview matches."
            previewTableView.reloadData()
            return
        }

        self.draftRule = draftRule
        let evaluation = rulesCoordinator.preview(for: draftRule)
        previewEvaluation = evaluation

        let projectedBytes = evaluation.matches.reduce(into: Int64(0)) { partialResult, match in
            partialResult += match.projectedFootprintBytes ?? 0
        }
        let projectedText = evaluation.matches.isEmpty ? "0 B" : formatBytes(projectedBytes)
        previewSummaryLabel.stringValue = "\(evaluation.matches.count) match(es) • intended action \(draftRule.action.title) • projected reclaim \(projectedText)"
        previewTableView.reloadData()
    }

    private func makeDraftRule() -> KillRule? {
        let matcherKind = RuleMatcherEditorKind.allCases[safe: matcherTypePopup.indexOfSelectedItem] ?? .exactName
        guard let matcher = matcherKind.makeMatcher(
            rawValue: matcherValueField.stringValue,
            runtimeKindRawValue: runtimeKindPopup.titleOfSelectedItem ?? RuntimeKind.unknown.rawValue
        ) else {
            return nil
        }

        let action = RuleActionKind.allCases.first(where: { $0.title == actionPopup.titleOfSelectedItem }) ?? .notify
        let triggerKind = RuleTriggerKind.allCases.first(where: { $0.title == triggerPopup.titleOfSelectedItem }) ?? .manual
        let cooldownSeconds = TimeInterval(Int(cooldownField.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)) ?? 30)

        return KillRule(
            id: selectedRuleID ?? UUID(),
            name: nameField.stringValue.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                ? "Untitled Rule"
                : nameField.stringValue.trimmingCharacters(in: .whitespacesAndNewlines),
            enabled: enabledButton.state == .on,
            matcher: matcher,
            action: action,
            safeguards: RuleSafeguards(
                confirmBeforeAction: confirmButton.state == .on,
                dryRunOnly: dryRunButton.state == .on,
                requiresSelection: requiresSelectionButton.state == .on,
                cooldownSeconds: cooldownSeconds,
                blockForegroundApp: blockForegroundButton.state == .on,
                hiddenOnly: hiddenOnlyButton.state == .on
            ),
            trigger: RuleTrigger(kind: triggerKind)
        )
    }

    private func checkboxStack() -> NSView {
        let stack = NSStackView(views: [
            enabledButton,
            dryRunButton,
            confirmButton,
            requiresSelectionButton,
            blockForegroundButton,
            hiddenOnlyButton
        ])
        stack.orientation = .vertical
        stack.alignment = .leading
        stack.spacing = 6
        return stack
    }

    private func makeLabeledRow(title: String, view: NSView) -> NSView {
        let label = NSTextField(labelWithString: title)
        label.font = .systemFont(ofSize: 11, weight: .semibold)
        label.textColor = .secondaryLabelColor
        let stack = NSStackView(views: [label, view])
        stack.orientation = .vertical
        stack.alignment = .leading
        stack.spacing = 4
        return stack
    }

    @objc
    private func addRule() {
        let rule = rulesCoordinator.addRule()
        selectRule(with: rule.id, updateSelection: false)
    }

    @objc
    private func deleteRule() {
        guard let selectedRuleID else {
            return
        }
        rulesCoordinator.deleteRule(id: selectedRuleID)
    }

    @objc
    private func saveRule() {
        guard let draftRule else {
            return
        }
        rulesCoordinator.save(rule: draftRule)
        selectedRuleID = draftRule.id
    }

    @objc
    private func formControlChanged() {
        let matcherKind = RuleMatcherEditorKind.allCases[safe: matcherTypePopup.indexOfSelectedItem] ?? .exactName
        matcherValueField.placeholderString = matcherKind.placeholder
        runtimeKindPopup.isHidden = !matcherKind.usesRuntimePopup
        updateDraftAndPreview()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }
}

extension RulesWorkspaceViewController: NSTableViewDataSource, NSTableViewDelegate {
    func numberOfRows(in tableView: NSTableView) -> Int {
        if tableView === rulesTableView {
            return rulesCoordinator.rules.count
        }
        if tableView === previewTableView {
            return previewEvaluation?.matches.count ?? 0
        }
        return rulesCoordinator.auditEntries.count
    }

    func tableViewSelectionDidChange(_ notification: Notification) {
        guard notification.object as? NSTableView === rulesTableView else {
            return
        }
        let row = rulesTableView.selectedRow
        guard rulesCoordinator.rules.indices.contains(row) else {
            return
        }
        selectRule(with: rulesCoordinator.rules[row].id, updateSelection: false)
    }

    func tableView(_ tableView: NSTableView, viewFor tableColumn: NSTableColumn?, row: Int) -> NSView? {
        guard let identifier = tableColumn?.identifier.rawValue else {
            return nil
        }

        if tableView === rulesTableView {
            let rule = rulesCoordinator.rules[row]
            return makeCell(
                text: rule.enabled ? rule.name : "\(rule.name) (disabled)",
                tooltip: "\(rule.action.title) • \(rule.trigger.kind.title)"
            )
        }

        if tableView === previewTableView, let match = previewEvaluation?.matches[row], let draftRule {
            switch identifier {
            case "matchName":
                return makeCell(text: match.displayName, tooltip: match.stableKey)
            case "matchPID":
                return makeCell(text: String(match.pid), tooltip: nil, alignment: .right, monospaced: true)
            case "matchAction":
                return makeCell(text: draftRule.action.title, tooltip: nil)
            case "matchFootprint":
                return makeCell(text: formatBytes(match.projectedFootprintBytes), tooltip: nil, alignment: .right, monospaced: true)
            case "matchReason":
                return makeCell(text: match.reasons.joined(separator: " "), tooltip: match.reasons.joined(separator: "\n"))
            default:
                return nil
            }
        }

        let entry = rulesCoordinator.auditEntries[row]
        switch identifier {
        case "auditTime":
            return makeCell(text: listTimestampFormatter.string(from: entry.timestamp), tooltip: nil, monospaced: true)
        case "auditRule":
            return makeCell(text: entry.ruleName ?? entry.source.capitalized, tooltip: entry.ruleID?.uuidString)
        case "auditTarget":
            return makeCell(text: entry.targetDisplayName, tooltip: entry.targetStableKey)
        case "auditAction":
            return makeCell(text: entry.requestedAction.title, tooltip: entry.trigger?.title)
        case "auditResult":
            return makeCell(text: entry.result.rawValue.capitalized, tooltip: nil)
        case "auditDetail":
            return makeCell(text: entry.detail, tooltip: entry.detail)
        default:
            return nil
        }
    }

    private func makeCell(
        text: String,
        tooltip: String?,
        alignment: NSTextAlignment = .left,
        monospaced: Bool = false
    ) -> NSView {
        let cell = NSTableCellView(frame: .zero)
        let label = NSTextField(labelWithString: text)
        label.translatesAutoresizingMaskIntoConstraints = false
        label.lineBreakMode = .byTruncatingMiddle
        label.alignment = alignment
        label.toolTip = tooltip
        label.font = monospaced
            ? .monospacedSystemFont(ofSize: 12, weight: .regular)
            : .systemFont(ofSize: 12, weight: .regular)
        cell.addSubview(label)

        NSLayoutConstraint.activate([
            label.leadingAnchor.constraint(equalTo: cell.leadingAnchor, constant: 6),
            label.trailingAnchor.constraint(equalTo: cell.trailingAnchor, constant: -6),
            label.centerYAnchor.constraint(equalTo: cell.centerYAnchor)
        ])

        return cell
    }
}

private enum RuleMatcherEditorKind: CaseIterable {
    case exactName
    case regexName
    case bundleIdentifier
    case executablePathContains
    case runtimeKind
    case minimumFootprintBytes
    case ancestorNameContains

    init(_ matcher: RuleMatcher) {
        switch matcher {
        case .exactName:
            self = .exactName
        case .regexName:
            self = .regexName
        case .bundleIdentifier:
            self = .bundleIdentifier
        case .executablePathContains:
            self = .executablePathContains
        case .runtimeKind:
            self = .runtimeKind
        case .minimumFootprintBytes:
            self = .minimumFootprintBytes
        case .ancestorNameContains:
            self = .ancestorNameContains
        }
    }

    var index: Int {
        Self.allCases.firstIndex(of: self) ?? 0
    }

    var title: String {
        switch self {
        case .exactName:
            return RuleMatcher.exactName("").title
        case .regexName:
            return RuleMatcher.regexName("").title
        case .bundleIdentifier:
            return RuleMatcher.bundleIdentifier("").title
        case .executablePathContains:
            return RuleMatcher.executablePathContains("").title
        case .runtimeKind:
            return RuleMatcher.runtimeKind(.unknown).title
        case .minimumFootprintBytes:
            return RuleMatcher.minimumFootprintBytes(0).title
        case .ancestorNameContains:
            return RuleMatcher.ancestorNameContains("").title
        }
    }

    var placeholder: String {
        switch self {
        case .exactName:
            return "Browser Helper"
        case .regexName:
            return ".*Helper.*"
        case .bundleIdentifier:
            return "com.example.app"
        case .executablePathContains:
            return "/Applications/Browser.app"
        case .runtimeKind:
            return "Select a runtime kind"
        case .minimumFootprintBytes:
            return "120 MB"
        case .ancestorNameContains:
            return "Terminal"
        }
    }

    var usesRuntimePopup: Bool {
        self == .runtimeKind
    }

    func valueText(from matcher: RuleMatcher) -> String {
        switch matcher {
        case let .exactName(value),
             let .regexName(value),
             let .bundleIdentifier(value),
             let .executablePathContains(value),
             let .ancestorNameContains(value):
            return value
        case let .minimumFootprintBytes(value):
            return String(value)
        case .runtimeKind:
            return ""
        }
    }

    func makeMatcher(rawValue: String, runtimeKindRawValue: String) -> RuleMatcher? {
        let trimmedValue = rawValue.trimmingCharacters(in: .whitespacesAndNewlines)

        switch self {
        case .exactName:
            return trimmedValue.isEmpty ? nil : .exactName(trimmedValue)
        case .regexName:
            return trimmedValue.isEmpty ? nil : .regexName(trimmedValue)
        case .bundleIdentifier:
            return trimmedValue.isEmpty ? nil : .bundleIdentifier(trimmedValue)
        case .executablePathContains:
            return trimmedValue.isEmpty ? nil : .executablePathContains(trimmedValue)
        case .runtimeKind:
            return RuntimeKind(rawValue: runtimeKindRawValue).map(RuleMatcher.runtimeKind)
        case .minimumFootprintBytes:
            return parseByteValue(trimmedValue).map(RuleMatcher.minimumFootprintBytes)
        case .ancestorNameContains:
            return trimmedValue.isEmpty ? nil : .ancestorNameContains(trimmedValue)
        }
    }

    private func parseByteValue(_ rawValue: String) -> Int64? {
        let trimmed = rawValue.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            return nil
        }

        let tokens = trimmed.lowercased().split(separator: " ")
        guard let firstToken = tokens.first, let numericValue = Double(firstToken) else {
            return Int64(trimmed)
        }

        let multiplier: Double
        switch tokens.dropFirst().first ?? "" {
        case "kb":
            multiplier = 1_024
        case "mb":
            multiplier = 1_048_576
        case "gb":
            multiplier = 1_073_741_824
        default:
            multiplier = 1
        }

        return Int64((numericValue * multiplier).rounded())
    }
}

@MainActor
private let byteCountFormatter: ByteCountFormatter = {
    let formatter = ByteCountFormatter()
    formatter.countStyle = .memory
    formatter.includesUnit = true
    formatter.isAdaptive = true
    formatter.allowedUnits = [.useKB, .useMB, .useGB, .useTB]
    return formatter
}()

@MainActor
private let launchTimeFormatter: DateFormatter = {
    let formatter = DateFormatter()
    formatter.dateStyle = .medium
    formatter.timeStyle = .medium
    return formatter
}()

@MainActor
private let listTimestampFormatter: DateFormatter = {
    let formatter = DateFormatter()
    formatter.timeStyle = .medium
    formatter.dateStyle = .none
    return formatter
}()

@MainActor
private func formatBytes<T: BinaryInteger>(_ value: T?) -> String {
    guard let value else {
        return "—"
    }
    return byteCountFormatter.string(fromByteCount: Int64(value))
}

@MainActor
private func formatBytes(_ value: Int64) -> String {
    byteCountFormatter.string(fromByteCount: value)
}

@MainActor
private func formatCPU(_ value: Double?) -> String {
    guard let value else {
        return "—"
    }
    return String(format: "%.1f%%", value)
}

@MainActor
private func formatCPU(_ value: Double) -> String {
    String(format: "%.1f%%", value)
}

@MainActor
private func inspectorMetricText<T: BinaryInteger>(_ value: T?) -> String {
    guard let value else {
        return "Unavailable"
    }
    return formatBytes(Int64(value))
}

@MainActor
private func inspectorMetricText(_ value: Double?) -> String {
    guard let value else {
        return "Unavailable"
    }
    return formatCPU(value)
}

@MainActor
private func namingConfidenceLabel(_ confidence: NamingConfidence) -> String {
    switch confidence.value {
    case 0.95...:
        return "Exact"
    case 0.6...:
        return "Inferred"
    case 0.01...:
        return "Weak"
    default:
        return "Unknown"
    }
}

@MainActor
private func launchContextUnavailableDescription(_ reason: LaunchContextUnavailableReason) -> String {
    switch reason {
    case .permissionDenied:
        return "Unavailable due to permission restrictions."
    case .exited:
        return "Process exited before launch context could be read."
    case .unsupported:
        return "Launch context is not available for this process type."
    case .unavailable:
        return "Launch context is unavailable."
    case .unknown:
        return "Launch context could not be resolved."
    }
}

private extension Array {
    subscript(safe index: Int) -> Element? {
        indices.contains(index) ? self[index] : nil
    }
}
