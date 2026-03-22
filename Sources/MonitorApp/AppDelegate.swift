import AppKit
import Foundation
import MonitorBridge
import MonitorCore
import MonitorFixtures

struct LiveSnapshotOutput: Sendable {
    var snapshot: AppSnapshot
    var sampledProcessCount: Int
    var metadataSummary: WorkspaceAppMetadataSummary
}

struct RuntimeEnrichmentOutput: Sendable {
    var processes: [ProcessSnapshot]
    var runtimeGroups: [GroupSnapshot]
    var analysesByStableKey: [String: RuntimeProcessAnalysis]
}

private struct Phase4NamingCorpusRecord: Codable, Hashable, Sendable {
    var id: String
    var rawCommandLine: String
    var currentWorkingDirectory: String
    var runtimeKind: RuntimeKind
    var displayName: String
    var subtitle: String?
    var projectName: String?
    var namingConfidence: Double
    var groupId: String
    var groupingExplanation: String
}

struct Phase5RuleFixtureRecord: Codable, Hashable, Sendable {
    var id: String
    var name: String
    var matcher: String
    var action: String
    var trigger: String
    var safeguards: [String]
}

struct SystemTriggerSnapshot: Sendable, Equatable {
    var memoryPressureState: String
    var thermalState: String

    static let nominal = SystemTriggerSnapshot(
        memoryPressureState: "nominal",
        thermalState: "nominal"
    )
}

struct HiddenApplicationSnapshot: Sendable, Equatable {
    var processIDs: Set<Int32>
    var bundleIdentifiers: Set<String>
    var bundlePaths: Set<String>

    static let empty = HiddenApplicationSnapshot(
        processIDs: [],
        bundleIdentifiers: [],
        bundlePaths: []
    )
}

struct FrontmostApplicationSnapshot: Sendable, Equatable {
    var processID: Int32?
    var bundleIdentifier: String?
    var bundlePath: String?

    static let empty = FrontmostApplicationSnapshot(
        processID: nil,
        bundleIdentifier: nil,
        bundlePath: nil
    )
}

private final class IncrementingDateProvider: @unchecked Sendable {
    private let lock = NSLock()
    private var nextDate: Date

    init(start: Date) {
        nextDate = start
    }

    func value() -> Date {
        lock.lock()
        defer { lock.unlock() }
        let current = nextDate
        nextDate = nextDate.addingTimeInterval(1)
        return current
    }
}

@MainActor
final class RulesCoordinator {
    typealias FrontmostApplicationSnapshotProvider = @Sendable () -> FrontmostApplicationSnapshot
    typealias CurrentAppPIDProvider = @Sendable () -> Int32?
    typealias HiddenApplicationSnapshotProvider = @Sendable () -> HiddenApplicationSnapshot

    private let ruleStore: RuleStore
    private let auditStore: AuditStore
    private let ruleEngine: RuleEngine
    private let actionPlanBuilder: ActionPlanBuilder
    private let actionService: MonitorActionService
    private let frontmostApplicationSnapshotProvider: FrontmostApplicationSnapshotProvider
    private let currentAppPIDProvider: CurrentAppPIDProvider
    private let hiddenApplicationSnapshotProvider: HiddenApplicationSnapshotProvider

    private(set) var currentSnapshot: AppSnapshot
    private(set) var rules: [KillRule] = []
    private(set) var auditEntries: [ActionAuditEntry] = []
    private(set) var lastStatusMessage: String?

    var onStateDidChange: (() -> Void)?

    init(
        initialSnapshot: AppSnapshot,
        ruleStore: RuleStore,
        auditStore: AuditStore,
        ruleEngine: RuleEngine = RuleEngine(),
        actionPlanBuilder: ActionPlanBuilder = ActionPlanBuilder(),
        actionService: MonitorActionService,
        frontmostApplicationSnapshotProvider: @escaping FrontmostApplicationSnapshotProvider,
        currentAppPIDProvider: @escaping CurrentAppPIDProvider,
        hiddenApplicationSnapshotProvider: @escaping HiddenApplicationSnapshotProvider
    ) {
        self.currentSnapshot = initialSnapshot
        self.ruleStore = ruleStore
        self.auditStore = auditStore
        self.ruleEngine = ruleEngine
        self.actionPlanBuilder = actionPlanBuilder
        self.actionService = actionService
        self.frontmostApplicationSnapshotProvider = frontmostApplicationSnapshotProvider
        self.currentAppPIDProvider = currentAppPIDProvider
        self.hiddenApplicationSnapshotProvider = hiddenApplicationSnapshotProvider
    }

    func load() {
        do {
            rules = try ruleStore.loadRules().sorted { lhs, rhs in
                lhs.name.localizedCaseInsensitiveCompare(rhs.name) == .orderedAscending
            }
            lastStatusMessage = rules.isEmpty
                ? "No saved rules yet."
                : "Loaded \(rules.count) persisted rules."
        } catch {
            rules = []
            lastStatusMessage = "Rules failed to load: \(error.localizedDescription)"
        }

        reloadAuditEntries()
        notifyStateChange()
    }

    func updateSnapshot(_ snapshot: AppSnapshot) {
        currentSnapshot = snapshot
        notifyStateChange()
    }

    func addRule() -> KillRule {
        let rule = KillRule(
            name: "Node Preview",
            enabled: false,
            matcher: .runtimeKind(.node),
            action: .notify,
            safeguards: RuleSafeguards(),
            trigger: RuleTrigger(kind: .manual)
        )
        rules.append(rule)
        persistRules(statusPrefix: "Added rule")
        return rule
    }

    func deleteRule(id: UUID) {
        rules.removeAll { $0.id == id }
        persistRules(statusPrefix: "Deleted rule")
    }

    func save(rule: KillRule) {
        if let index = rules.firstIndex(where: { $0.id == rule.id }) {
            rules[index] = rule
        } else {
            rules.append(rule)
        }
        rules.sort { lhs, rhs in
            lhs.name.localizedCaseInsensitiveCompare(rhs.name) == .orderedAscending
        }
        persistRules(statusPrefix: "Saved rule")
    }

    func rule(id: UUID?) -> KillRule? {
        guard let id else {
            return nil
        }
        return rules.first { $0.id == id }
    }

    func preview(for rule: KillRule) -> RuleEvaluation {
        var previewRule = rule
        previewRule.enabled = true
        return RuleEvaluation(
            rule: previewRule,
            trigger: previewRule.trigger.kind,
            matches: ruleEngine.matches(for: previewRule, in: currentSnapshot)
        )
    }

    func planManualAction(
        action: RuleActionKind,
        targets: [ProcessSnapshot]
    ) -> ActionPlan {
        let frontmostApplication = frontmostApplicationSnapshotProvider()
        let hiddenApplications = hiddenApplicationSnapshotProvider()
        return actionPlanBuilder.planManualAction(
            action: action,
            targets: targets,
            snapshot: currentSnapshot,
            frontmostPID: frontmostApplication.processID,
            frontmostBundleIdentifier: frontmostApplication.bundleIdentifier,
            frontmostAppBundlePath: frontmostApplication.bundlePath,
            currentAppPID: currentAppPIDProvider(),
            hiddenPIDs: hiddenApplications.processIDs,
            hiddenBundleIdentifiers: hiddenApplications.bundleIdentifiers,
            hiddenAppBundlePaths: hiddenApplications.bundlePaths
        )
    }

    func executeManualAction(
        action: RuleActionKind,
        targets: [ProcessSnapshot]
    ) -> ActionExecutionReport {
        let plan = planManualAction(action: action, targets: targets)
        let report = actionService.execute(
            plan: plan,
            rule: nil,
            source: "manual",
            trigger: .manual,
            allowExecution: true
        )
        reloadAuditEntries()
        lastStatusMessage = manualActionSummary(for: report)
        notifyStateChange()
        return report
    }

    @discardableResult
    func handleTrigger(
        kind: RuleTriggerKind,
        detail: String? = nil
    ) -> [ActionExecutionReport] {
        let evaluations = ruleEngine.evaluate(rules: rules, in: currentSnapshot, trigger: kind)
        var reports: [ActionExecutionReport] = []
        let frontmostApplication = frontmostApplicationSnapshotProvider()
        let hiddenApplications = hiddenApplicationSnapshotProvider()

        for evaluation in evaluations where !evaluation.matches.isEmpty {
            let plan = actionPlanBuilder.plan(
                rule: evaluation.rule,
                matches: evaluation.matches,
                snapshot: currentSnapshot,
                frontmostPID: frontmostApplication.processID,
                frontmostBundleIdentifier: frontmostApplication.bundleIdentifier,
                frontmostAppBundlePath: frontmostApplication.bundlePath,
                currentAppPID: currentAppPIDProvider(),
                hiddenPIDs: hiddenApplications.processIDs,
                hiddenBundleIdentifiers: hiddenApplications.bundleIdentifiers,
                hiddenAppBundlePaths: hiddenApplications.bundlePaths
            )
            let report = actionService.execute(
                plan: plan,
                rule: evaluation.rule,
                source: "trigger",
                trigger: kind,
                allowExecution: false
            )
            reports.append(report)
        }

        reloadAuditEntries()

        if reports.isEmpty {
            lastStatusMessage = "Observed \(kind.title.lowercased()) with no matching rules."
        } else {
            let targetCount = reports.reduce(0) { $0 + $1.outcomes.count }
            if let detail, !detail.isEmpty {
                lastStatusMessage = "Observed \(kind.title.lowercased()): \(detail). Planned \(targetCount) conservative trigger actions."
            } else {
                lastStatusMessage = "Observed \(kind.title.lowercased()). Planned \(targetCount) conservative trigger actions."
            }
        }

        notifyStateChange()
        return reports
    }

    private func persistRules(statusPrefix: String) {
        do {
            try ruleStore.saveRules(rules)
            lastStatusMessage = "\(statusPrefix) successfully."
        } catch {
            lastStatusMessage = "Rules failed to save: \(error.localizedDescription)"
        }
        notifyStateChange()
    }

    private func reloadAuditEntries() {
        do {
            auditEntries = try auditStore.loadEntries().sorted { lhs, rhs in
                if lhs.timestamp != rhs.timestamp {
                    return lhs.timestamp > rhs.timestamp
                }
                return lhs.targetStableKey < rhs.targetStableKey
            }
        } catch {
            auditEntries = []
            lastStatusMessage = "Audit log failed to load: \(error.localizedDescription)"
        }
    }

    private func manualActionSummary(for report: ActionExecutionReport) -> String {
        let executedCount = report.outcomes.filter { $0.status == .executed }.count
        let plannedCount = report.outcomes.filter { $0.status == .planned }.count
        let blockedCount = report.outcomes.filter { $0.status == .blocked || $0.status == .skipped }.count
        let failedCount = report.outcomes.filter { $0.status == .failed }.count

        var parts = ["\(report.plan.requestedAction.title): \(report.outcomes.count) steps"]
        if executedCount > 0 {
            parts.append("\(executedCount) executed")
        }
        if plannedCount > 0 {
            parts.append("\(plannedCount) planned")
        }
        if blockedCount > 0 {
            parts.append("\(blockedCount) blocked")
        }
        if failedCount > 0 {
            parts.append("\(failedCount) failed")
        }
        if !report.plan.warnings.isEmpty {
            parts.append(report.plan.warnings.joined(separator: " "))
        }
        if !report.plan.blockedReasons.isEmpty {
            parts.append(report.plan.blockedReasons.joined(separator: " "))
        }
        return parts.joined(separator: " • ")
    }

    private func notifyStateChange() {
        onStateDidChange?()
    }
}

@MainActor
final class SystemTriggerMonitor {
    private let memoryPressureQueue = DispatchQueue(label: "com.eli.devmonitor.memory-pressure")
    private var memoryPressureSource: DispatchSourceMemoryPressure?
    private var thermalObserver: NSObjectProtocol?

    private(set) var currentSnapshot = SystemTriggerSnapshot.nominal
    var onTrigger: ((RuleTriggerKind, String?) -> Void)?

    func start() {
        currentSnapshot.thermalState = thermalStateLabel(ProcessInfo.processInfo.thermalState)
        registerThermalObserver()
        registerMemoryPressureObserver()
    }

    func stop() {
        thermalObserver.map(NotificationCenter.default.removeObserver)
        thermalObserver = nil
        memoryPressureSource?.setEventHandler {}
        memoryPressureSource?.cancel()
        memoryPressureSource = nil
    }

    func simulateTrigger(_ kind: RuleTriggerKind, detail: String? = nil) {
        applyTrigger(kind, detail: detail)
    }

    private func registerThermalObserver() {
        thermalObserver = NotificationCenter.default.addObserver(
            forName: ProcessInfo.thermalStateDidChangeNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            guard let self else {
                return
            }
            Task { @MainActor [weak self] in
                guard let self else {
                    return
                }
                let thermalState = ProcessInfo.processInfo.thermalState
                currentSnapshot.thermalState = thermalStateLabel(thermalState)

                switch thermalState {
                case .serious:
                    applyTrigger(.thermalSerious, detail: "ProcessInfo thermal state became serious.")
                case .critical:
                    applyTrigger(.thermalCritical, detail: "ProcessInfo thermal state became critical.")
                default:
                    break
                }
            }
        }
    }

    private func registerMemoryPressureObserver() {
        let source = DispatchSource.makeMemoryPressureSource(
            eventMask: [.warning, .critical],
            queue: memoryPressureQueue
        )
        source.setEventHandler { [weak self] in
            guard let self else {
                return
            }

            let data = source.data
            let trigger: RuleTriggerKind
            let detail: String
            let state: String

            if data.contains(.critical) {
                trigger = .memoryPressureCritical
                detail = "Dispatch memory-pressure source emitted a critical event."
                state = "critical"
            } else {
                trigger = .memoryPressureWarning
                detail = "Dispatch memory-pressure source emitted a warning event."
                state = "warning"
            }

            Task { @MainActor [weak self] in
                guard let self else {
                    return
                }
                currentSnapshot.memoryPressureState = state
                applyTrigger(trigger, detail: detail)
            }
        }
        memoryPressureSource = source
        source.resume()
    }

    private func applyTrigger(_ kind: RuleTriggerKind, detail: String?) {
        onTrigger?(kind, detail)
    }
}

private func thermalStateLabel(_ state: ProcessInfo.ThermalState) -> String {
    switch state {
    case .nominal:
        return "nominal"
    case .fair:
        return "fair"
    case .serious:
        return "serious"
    case .critical:
        return "critical"
    @unknown default:
        return "unknown"
    }
}

private func hiddenApplicationSnapshot(from applications: [NSRunningApplication]) -> HiddenApplicationSnapshot {
    HiddenApplicationSnapshot(
        processIDs: Set(applications.map(\.processIdentifier)),
        bundleIdentifiers: Set(applications.compactMap { $0.bundleIdentifier?.lowercased() }),
        bundlePaths: Set(applications.compactMap { $0.bundleURL?.standardizedFileURL.path })
    )
}

private func frontmostApplicationSnapshot(from application: NSRunningApplication?) -> FrontmostApplicationSnapshot {
    FrontmostApplicationSnapshot(
        processID: application?.processIdentifier,
        bundleIdentifier: application?.bundleIdentifier?.lowercased(),
        bundlePath: application?.bundleURL?.standardizedFileURL.path
    )
}

private enum DevMonitorStoragePaths {
    static let applicationSupportDirectory: URL = {
        let baseURL = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? URL(fileURLWithPath: NSHomeDirectory()).appendingPathComponent("Library/Application Support", isDirectory: true)
        return baseURL.appendingPathComponent("DevMonitor", isDirectory: true)
    }()

    static let rulesURL = applicationSupportDirectory.appendingPathComponent("rules.json")
    static let auditURL = applicationSupportDirectory.appendingPathComponent("audit-log.json")
}

protocol SnapshotFeed: AnyObject {
    var onSnapshot: ((LiveSnapshotOutput) -> Void)? { get set }
    var onError: ((Error) -> Void)? { get set }

    func start()
    func stop()
}

final class LiveSnapshotFeed: SnapshotFeed, @unchecked Sendable {
    var onSnapshot: ((LiveSnapshotOutput) -> Void)?
    var onError: ((Error) -> Void)?

    private let sampler: BridgeProcessSampler
    private let metadataCache: WorkspaceAppMetadataCache
    private let runtimeEnrichmentCoordinator: RuntimeEnrichmentCoordinator
    private let systemTriggerSnapshotProvider: @Sendable () async -> SystemTriggerSnapshot
    private let cpuCalculator: ProcessCPUPercentCalculator
    private let sampleInterval: TimeInterval
    private let publishCoalescingInterval: TimeInterval
    private let sampleQueue = DispatchQueue(label: "com.eli.devmonitor.snapshot-feed", qos: .utility)
    private var timer: DispatchSourceTimer?
    private var previousCPUSample: CPUSampleState?
    private var isSampling = false
    private var isAppFrontmost = true
    var prioritizedStableKeys: Set<String> = []

    @MainActor
    private var pendingOutput: LiveSnapshotOutput?
    @MainActor
    private var lastDeliveredAt = Date.distantPast
    @MainActor
    private var hasScheduledPendingDelivery = false

    init(
        metadataCache: WorkspaceAppMetadataCache,
        runtimeEnrichmentCoordinator: RuntimeEnrichmentCoordinator,
        systemTriggerSnapshotProvider: @escaping @Sendable () async -> SystemTriggerSnapshot = { .nominal },
        sampler: BridgeProcessSampler = BridgeProcessSampler(),
        cpuCalculator: ProcessCPUPercentCalculator = ProcessCPUPercentCalculator(),
        sampleInterval: TimeInterval = 1.0,
        publishCoalescingInterval: TimeInterval = 0.5
    ) {
        self.metadataCache = metadataCache
        self.runtimeEnrichmentCoordinator = runtimeEnrichmentCoordinator
        self.systemTriggerSnapshotProvider = systemTriggerSnapshotProvider
        self.sampler = sampler
        self.cpuCalculator = cpuCalculator
        self.sampleInterval = sampleInterval
        self.publishCoalescingInterval = publishCoalescingInterval
    }

    func start() {
        guard timer == nil else {
            return
        }

        let timer = DispatchSource.makeTimerSource(queue: sampleQueue)
        timer.schedule(deadline: .now() + sampleInterval, repeating: sampleInterval)
        timer.setEventHandler { [weak self] in
            self?.performSampleCycle()
        }
        self.timer = timer
        timer.resume()
    }

    func stop() {
        timer?.setEventHandler {}
        timer?.cancel()
        timer = nil

        sampleQueue.async { [weak self] in
            self?.previousCPUSample = nil
            self?.isSampling = false
        }

        Task { @MainActor [weak self] in
            self?.pendingOutput = nil
            self?.hasScheduledPendingDelivery = false
        }
    }

    func setForegroundMode(_ isForeground: Bool) {
        sampleQueue.async { [weak self] in
            guard let self, self.isAppFrontmost != isForeground else { return }
            self.isAppFrontmost = isForeground

            guard self.timer != nil else { return }
            self.timer?.cancel()

            let interval = isForeground ? self.sampleInterval : self.sampleInterval * 3
            let newTimer = DispatchSource.makeTimerSource(queue: self.sampleQueue)
            newTimer.schedule(deadline: .now() + (isForeground ? 0 : interval), repeating: interval)
            newTimer.setEventHandler { [weak self] in
                self?.performSampleCycle()
            }
            self.timer = newTimer
            newTimer.resume()
        }
    }

    private func performSampleCycle() {
        guard !isSampling else {
            return
        }
        isSampling = true
        defer { isSampling = false }

        do {
            let inventory = try sampler.sampleInventory()
            let hostCounters = try sampler.sampleHostCPUCounters()
            let rawProcesses = inventory.rows.map(ProcessSnapshot.init(bridgeSample:))
            let cpuResult = cpuCalculator.applying(
                to: rawProcesses,
                sampledAt: inventory.sampledAt,
                hostTotalTicks: hostCounters.totalTicks,
                previous: previousCPUSample
            )
            previousCPUSample = cpuResult.nextState

            let capturedPrioritizedKeys = prioritizedStableKeys
            Task { @MainActor [weak self] in
                guard let self else {
                    return
                }

                let output = buildLiveSnapshotOutput(
                    inventory: inventory,
                    processes: cpuResult.processes,
                    metadataCache: metadataCache,
                    runtimeEnrichmentCoordinator: runtimeEnrichmentCoordinator,
                    systemTriggerSnapshot: await systemTriggerSnapshotProvider(),
                    phaseNote: "phase-4 live snapshot",
                    prioritizedStableKeys: capturedPrioritizedKeys
                )
                publish(output)
            }
        } catch {
            DispatchQueue.main.async { [weak self] in
                self?.onError?(error)
            }
        }
    }

    @MainActor
    private func publish(_ output: LiveSnapshotOutput) {
        let now = Date()
        let timeSinceLastDelivery = now.timeIntervalSince(lastDeliveredAt)
        let remainingCoalescingDelay = publishCoalescingInterval - timeSinceLastDelivery

        guard remainingCoalescingDelay > 0 else {
            lastDeliveredAt = now
            onSnapshot?(output)
            return
        }

        pendingOutput = output
        guard !hasScheduledPendingDelivery else {
            return
        }

        hasScheduledPendingDelivery = true
        DispatchQueue.main.asyncAfter(deadline: .now() + remainingCoalescingDelay) { [weak self] in
            guard let self else {
                return
            }

            Task { @MainActor [weak self] in
                guard let self else {
                    return
                }

                hasScheduledPendingDelivery = false
                guard let pendingOutput else {
                    return
                }

                self.pendingOutput = nil
                self.lastDeliveredAt = Date()
                self.onSnapshot?(pendingOutput)
            }
        }
    }
}

final class RuntimeEnrichmentCoordinator: @unchecked Sendable {
    private let lock = NSLock()
    private let launchContextProvider: ProcessLaunchContextProvider
    private let analyzer: RuntimeProcessAnalyzer
    private let groupingStrategy: RuntimeGroupingStrategy
    private let projectRootInferrer: ProjectRootInferrer
    private let workQueue = DispatchQueue(label: "com.eli.devmonitor.runtime-enrichment", qos: .utility)
    private let warmLimit: Int

    private var analysesByStableKey: [String: RuntimeProcessAnalysis] = [:]
    private var pendingStableKeys: Set<String> = []

    init(
        launchContextProvider: ProcessLaunchContextProvider,
        analyzer: RuntimeProcessAnalyzer = RuntimeProcessAnalyzer(),
        groupingStrategy: RuntimeGroupingStrategy = RuntimeGroupingStrategy(),
        projectRootInferrer: ProjectRootInferrer = ProjectRootInferrer(),
        warmLimit: Int = 40
    ) {
        self.launchContextProvider = launchContextProvider
        self.analyzer = analyzer
        self.groupingStrategy = groupingStrategy
        self.projectRootInferrer = projectRootInferrer
        self.warmLimit = max(warmLimit, 1)
    }

    func apply(to processes: [ProcessSnapshot], prioritizedStableKeys: Set<String> = []) -> RuntimeEnrichmentOutput {
        pruneCaches(retaining: Set(processes.map { $0.identity.stableKey }))

        lock.lock()
        let cachedAnalyses = analysesByStableKey
        let pendingStableKeys = pendingStableKeys
        lock.unlock()

        var liveAnalyses: [String: RuntimeProcessAnalysis] = [:]
        liveAnalyses.reserveCapacity(processes.count)

        for process in processes {
            if let cachedAnalysis = cachedAnalyses[process.identity.stableKey] {
                liveAnalyses[process.identity.stableKey] = cachedAnalysis
            } else {
                liveAnalyses[process.identity.stableKey] = analyzer.analyze(process: process)
            }
        }

        let warmCandidates = processes
            .sorted { lhs, rhs in
                let leftPrioritized = prioritizedStableKeys.contains(lhs.identity.stableKey)
                let rightPrioritized = prioritizedStableKeys.contains(rhs.identity.stableKey)
                if leftPrioritized != rightPrioritized {
                    return leftPrioritized
                }
                let leftFootprint = lhs.metrics.footprintBytes ?? .min
                let rightFootprint = rhs.metrics.footprintBytes ?? .min
                if leftFootprint != rightFootprint {
                    return leftFootprint > rightFootprint
                }
                return lhs.identity.stableKey < rhs.identity.stableKey
            }
            .filter { process in
                guard let fallbackAnalysis = liveAnalyses[process.identity.stableKey] else {
                    return false
                }
                return shouldWarm(process: process, fallbackAnalysis: fallbackAnalysis)
                    && cachedAnalyses[process.identity.stableKey] == nil
                    && !pendingStableKeys.contains(process.identity.stableKey)
            }

        enqueueWarmup(for: Array(warmCandidates.prefix(warmLimit)))

        let enrichedProcesses = processes.map { process in
            let analysis = liveAnalyses[process.identity.stableKey] ?? analyzer.analyze(process: process)
            return analysis.applying(to: process)
        }
        let runtimeGroups = groupingStrategy.groups(
            for: enrichedProcesses,
            analysesByStableKey: liveAnalyses
        )

        return RuntimeEnrichmentOutput(
            processes: enrichedProcesses,
            runtimeGroups: runtimeGroups,
            analysesByStableKey: liveAnalyses
        )
    }

    private func pruneCaches(retaining stableKeys: Set<String>) {
        lock.lock()
        analysesByStableKey = analysesByStableKey.filter { stableKeys.contains($0.key) }
        pendingStableKeys.formIntersection(stableKeys)
        lock.unlock()
    }

    private func enqueueWarmup(for processes: [ProcessSnapshot]) {
        for process in processes {
            let stableKey = process.identity.stableKey

            lock.lock()
            let shouldSchedule = analysesByStableKey[stableKey] == nil && !pendingStableKeys.contains(stableKey)
            if shouldSchedule {
                pendingStableKeys.insert(stableKey)
            }
            lock.unlock()

            guard shouldSchedule else {
                continue
            }

            workQueue.async { [launchContextProvider, analyzer, projectRootInferrer] in
                let launchContext = launchContextProvider.launchContext(for: process.identity)
                let analysis = analyzer.analyze(
                    process: process,
                    launchContext: launchContext,
                    projectRootInferrer: projectRootInferrer
                )

                self.lock.lock()
                self.analysesByStableKey[stableKey] = analysis
                self.pendingStableKeys.remove(stableKey)
                self.lock.unlock()
            }
        }
    }

    private func shouldWarm(process: ProcessSnapshot, fallbackAnalysis: RuntimeProcessAnalysis) -> Bool {
        if process.identity.uid == 0 {
            return false
        }

        switch fallbackAnalysis.runtimeKind {
        case .app, .browserHelper, .system:
            return false
        case .java, .node, .python, .genericCLI, .unknown:
            break
        }

        let interestingBasenames = Set([
            "java",
            "gradle",
            "gradlew",
            "node",
            "nodejs",
            "python",
            "python3",
            "ruby",
            "npm",
            "pnpm",
            "yarn",
            "tsx",
            "ts-node",
            "nodemon",
            "vite",
            "next",
            "bash",
            "zsh",
            "sh"
        ])

        if interestingBasenames.contains(process.identity.basename.lowercased()) {
            return true
        }

        return (process.metrics.footprintBytes ?? 0) > 16_000_000
    }
}

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private var windowController: PlaceholderWindowController?
    private var snapshotFeed: SnapshotFeed?
    private let systemTriggerMonitor = SystemTriggerMonitor()
    private lazy var metadataCache = WorkspaceAppMetadataCache()
    private let launchConfiguration: LaunchConfiguration
    private let launchContextProvider = LiveProcessLaunchContextProvider()
    private lazy var runtimeEnrichmentCoordinator = RuntimeEnrichmentCoordinator(
        launchContextProvider: launchContextProvider
    )
    private lazy var rulesCoordinator = RulesCoordinator(
        initialSnapshot: MockSnapshotCatalog.placeholderSnapshot,
        ruleStore: JSONRuleStore(url: DevMonitorStoragePaths.rulesURL),
        auditStore: JSONAuditStore(url: DevMonitorStoragePaths.auditURL),
        actionService: MonitorActionService(
            executor: BridgeActionExecutor(),
            auditStore: JSONAuditStore(url: DevMonitorStoragePaths.auditURL)
        ),
        frontmostApplicationSnapshotProvider: {
            frontmostApplicationSnapshot(from: NSWorkspace.shared.frontmostApplication)
        },
        currentAppPIDProvider: {
            ProcessInfo.processInfo.processIdentifier
        },
        hiddenApplicationSnapshotProvider: {
            hiddenApplicationSnapshot(from: NSWorkspace.shared.runningApplications.filter(\.isHidden))
        }
    )

    init(launchConfiguration: LaunchConfiguration = .fromCommandLine()) {
        self.launchConfiguration = launchConfiguration
        super.init()
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        _ = notification

        systemTriggerMonitor.onTrigger = { [weak self] trigger, detail in
            self?.rulesCoordinator.handleTrigger(kind: trigger, detail: detail)
        }
        systemTriggerMonitor.start()
        rulesCoordinator.load()

        NSWorkspace.shared.notificationCenter.addObserver(
            self,
            selector: #selector(appDidBecomeActive),
            name: NSWorkspace.didActivateApplicationNotification,
            object: nil
        )
        NSWorkspace.shared.notificationCenter.addObserver(
            self,
            selector: #selector(appDidDeactivate),
            name: NSWorkspace.didDeactivateApplicationNotification,
            object: nil
        )

        do {
            let inventory = try BridgeProcessSampler().sampleInventory()
            let hostCounters = try BridgeProcessSampler().sampleHostCPUCounters()
            let rawProcesses = inventory.rows.map(ProcessSnapshot.init(bridgeSample:))
            let cpuResult = ProcessCPUPercentCalculator().applying(
                to: rawProcesses,
                sampledAt: inventory.sampledAt,
                hostTotalTicks: hostCounters.totalTicks,
                previous: nil
            )

            let initialOutput = buildLiveSnapshotOutput(
                inventory: inventory,
                processes: cpuResult.processes,
                metadataCache: metadataCache,
                runtimeEnrichmentCoordinator: runtimeEnrichmentCoordinator,
                systemTriggerSnapshot: systemTriggerMonitor.currentSnapshot,
                phaseNote: "phase-4 initial snapshot"
            )
            rulesCoordinator.updateSnapshot(initialOutput.snapshot)

            if let dumpPath = launchConfiguration.dumpProcessesJSONPath {
                try writeProcessDump(inventory, to: dumpPath)
            }

            if let exportPath = launchConfiguration.exportSnapshotJSONPath {
                try writeSnapshotExport(initialOutput.snapshot, to: exportPath)
            }

            if let exportDirectory = launchConfiguration.exportPhase3GoldensDirectory {
                try writePhase3GoldenArtifacts(to: exportDirectory)
            }

            if let exportDirectory = launchConfiguration.exportPhase4GoldensDirectory {
                try writePhase4GoldenArtifacts(to: exportDirectory)
            }

            if launchConfiguration.runsHeadless {
                NSApp.terminate(nil)
                return
            }

            let snapshotFeed = LiveSnapshotFeed(
                metadataCache: metadataCache,
                runtimeEnrichmentCoordinator: runtimeEnrichmentCoordinator,
                systemTriggerSnapshotProvider: { [weak self] in
                    await MainActor.run {
                        self?.systemTriggerMonitor.currentSnapshot ?? .nominal
                    }
                }
            )
            let controller = PlaceholderWindowController(
                initialOutput: initialOutput,
                snapshotFeed: snapshotFeed,
                launchContextProvider: launchContextProvider,
                rulesCoordinator: rulesCoordinator,
                initialMode: launchConfiguration.initialViewMode
            )
            controller.showWindow(nil)
            windowController = controller
            self.snapshotFeed = snapshotFeed
            snapshotFeed.start()
            scheduleArtifactExportsIfNeeded(using: controller)
            NSApp.activate(ignoringOtherApps: true)
        } catch {
            if launchConfiguration.runsHeadless {
                fputs("MonitorApp debug hook failed: \(error.localizedDescription)\n", stderr)
                NSApp.terminate(nil)
                return
            }

            let fallbackOutput = LiveSnapshotOutput(
                snapshot: MockSnapshotCatalog.placeholderSnapshot,
                sampledProcessCount: 0,
                metadataSummary: metadataCache.summary(limit: 4)
            )
            rulesCoordinator.updateSnapshot(fallbackOutput.snapshot)

            let snapshotFeed = LiveSnapshotFeed(
                metadataCache: metadataCache,
                runtimeEnrichmentCoordinator: runtimeEnrichmentCoordinator,
                systemTriggerSnapshotProvider: { [weak self] in
                    await MainActor.run {
                        self?.systemTriggerMonitor.currentSnapshot ?? .nominal
                    }
                }
            )
            let controller = PlaceholderWindowController(
                initialOutput: fallbackOutput,
                snapshotFeed: snapshotFeed,
                launchContextProvider: launchContextProvider,
                rulesCoordinator: rulesCoordinator,
                initialMode: launchConfiguration.initialViewMode
            )
            controller.showWindow(nil)
            windowController = controller
            self.snapshotFeed = snapshotFeed
            snapshotFeed.start()
            scheduleArtifactExportsIfNeeded(using: controller)
            NSApp.activate(ignoringOtherApps: true)
        }
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        _ = sender
        return true
    }

    func applicationWillTerminate(_ notification: Notification) {
        _ = notification
        snapshotFeed?.stop()
        systemTriggerMonitor.stop()
    }

    @objc
    private func appDidBecomeActive(_ notification: Notification) {
        guard let app = notification.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication,
              app.processIdentifier == ProcessInfo.processInfo.processIdentifier else {
            return
        }
        (snapshotFeed as? LiveSnapshotFeed)?.setForegroundMode(true)
    }

    @objc
    private func appDidDeactivate(_ notification: Notification) {
        guard let app = notification.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication,
              app.processIdentifier == ProcessInfo.processInfo.processIdentifier else {
            return
        }
        (snapshotFeed as? LiveSnapshotFeed)?.setForegroundMode(false)
    }

    private func writeProcessDump(_ inventory: BridgeProcessInventory, to path: String) throws {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        let data = try encoder.encode(inventory)
        try data.write(to: URL(fileURLWithPath: path), options: .atomic)
    }

    private func writeSnapshotExport(_ snapshot: AppSnapshot, to path: String) throws {
        let data = try SnapshotExportEncoder.encode(snapshot: snapshot, prettyPrinted: true)
        try data.write(to: URL(fileURLWithPath: path), options: .atomic)
    }

    private func writePhase3GoldenArtifacts(to directory: String) throws {
        let relatedProcesses = ProcessRelationshipResolver().applying(to: MockSnapshotCatalog.placeholderProcesses)
        let applicationGroups = ApplicationGroupingStrategy().groups(for: relatedProcesses)
        let snapshot = DefaultSnapshotBuilder().buildSnapshot(
            timestamp: MockSnapshotCatalog.placeholderSnapshot.timestamp,
            processes: relatedProcesses,
            groups: applicationGroups,
            systemMetrics: MockSnapshotCatalog.placeholderSnapshot.systemMetrics
        )
        let parentTree = ParentTreeBuilder().buildForest(from: snapshot.sortedProcesses)
        let exportedGroups = snapshot.exported().groups.filter { $0.groupKind == .application }

        let directoryURL = URL(fileURLWithPath: directory)
        try FileManager.default.createDirectory(at: directoryURL, withIntermediateDirectories: true)
        try ParentTreeExportEncoder.encode(forest: parentTree, prettyPrinted: true)
            .write(to: directoryURL.appendingPathComponent("p3-parent-tree-golden.json"), options: .atomic)
        let groupsData = try JSONEncoder.prettyPrintedSorted.encode(exportedGroups)
        try groupsData.write(to: directoryURL.appendingPathComponent("p3-app-groups-golden.json"), options: .atomic)
    }

    private func writePhase4GoldenArtifacts(to directory: String) throws {
        let analyzer = RuntimeProcessAnalyzer()
        let projectRootInferrer = ProjectRootInferrer()
        let analyses = Dictionary(uniqueKeysWithValues: RuntimeNamingSpecimenCatalog.phase4.map { specimen in
            (
                specimen.process.identity.stableKey,
                analyzer.analyze(
                    process: specimen.process,
                    launchContext: specimen.launchContext,
                    projectRootInferrer: projectRootInferrer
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
        let corpusRecords = RuntimeNamingSpecimenCatalog.phase4.map { specimen -> Phase4NamingCorpusRecord in
            let analysis = analyses[specimen.process.identity.stableKey] ?? analyzer.analyze(process: specimen.process)
            let commandLine: String
            switch specimen.launchContext.commandLine {
            case let .available(value):
                commandLine = value
            case .unavailable:
                commandLine = ""
            }

            let currentWorkingDirectory: String
            switch specimen.launchContext.currentWorkingDirectory {
            case let .available(value):
                currentWorkingDirectory = value
            case .unavailable:
                currentWorkingDirectory = ""
            }

            return Phase4NamingCorpusRecord(
                id: specimen.id,
                rawCommandLine: commandLine,
                currentWorkingDirectory: currentWorkingDirectory,
                runtimeKind: analysis.runtimeKind,
                displayName: analysis.displayName,
                subtitle: analysis.subtitle,
                projectName: analysis.projectName,
                namingConfidence: analysis.namingConfidence.value,
                groupId: analysis.groupAnchor.groupID,
                groupingExplanation: analysis.groupAnchor.explanation
            )
        }

        let directoryURL = URL(fileURLWithPath: directory)
        try FileManager.default.createDirectory(at: directoryURL, withIntermediateDirectories: true)

        let corpusData = try JSONEncoder.prettyPrintedSorted.encode(corpusRecords.sorted { $0.id < $1.id })
        try corpusData.write(to: directoryURL.appendingPathComponent("p4-naming-corpus.json"), options: .atomic)

        let snapshot = DefaultSnapshotBuilder().buildSnapshot(
            timestamp: RuntimeNamingSpecimenCatalog.phase4.first?.process.identity.startTime ?? Date(),
            processes: ProcessRelationshipResolver().applying(to: enrichedProcesses),
            groups: runtimeGroups,
            systemMetrics: SystemMetrics(notes: ["phase-4 golden export"])
        )
        let runtimeGroupData = try JSONEncoder.prettyPrintedSorted.encode(snapshot.exported().groups.filter { $0.groupKind == .runtime })
        try runtimeGroupData.write(to: directoryURL.appendingPathComponent("p4-runtime-groups-golden.json"), options: .atomic)
    }

    private func writePhase5Artifacts(
        to directory: String,
        using controller: PlaceholderWindowController
    ) throws {
        _ = controller
        let directoryURL = URL(fileURLWithPath: directory)
        try FileManager.default.createDirectory(at: directoryURL, withIntermediateDirectories: true)
        let artifactSnapshot = makePhase5ArtifactSnapshot()
        let fixtureRules = makePhase5ArtifactRules()
        let stagingDirectoryURL = directoryURL.appendingPathComponent(".phase5-artifact-state", isDirectory: true)

        try? FileManager.default.removeItem(at: stagingDirectoryURL)
        try FileManager.default.createDirectory(at: stagingDirectoryURL, withIntermediateDirectories: true)

        let ruleStore = JSONRuleStore(url: stagingDirectoryURL.appendingPathComponent("rules.json"))
        let auditStore = JSONAuditStore(url: stagingDirectoryURL.appendingPathComponent("audit.json"))
        try ruleStore.saveRules(fixtureRules)

        let timestampProvider = IncrementingDateProvider(start: Date(timeIntervalSince1970: 1_710_000_000))
        let artifactCoordinator = RulesCoordinator(
            initialSnapshot: artifactSnapshot,
            ruleStore: ruleStore,
            auditStore: auditStore,
            actionService: MonitorActionService(
                executor: StubActionExecutor(),
                auditStore: auditStore,
                dateProvider: timestampProvider.value
            ),
            frontmostApplicationSnapshotProvider: { .empty },
            currentAppPIDProvider: { nil },
            hiddenApplicationSnapshotProvider: { .empty }
        )
        artifactCoordinator.load()
        artifactCoordinator.updateSnapshot(artifactSnapshot)

        let nodeTarget = artifactSnapshot.sortedProcesses.first(where: { $0.presentation.runtimeKind == .node })
            ?? artifactSnapshot.sortedProcesses.first
        let manualReport = nodeTarget.map {
            artifactCoordinator.executeManualAction(action: .notify, targets: [$0])
        }
        let triggerReports = artifactCoordinator.handleTrigger(
            kind: .memoryPressureCritical,
            detail: "Simulated critical memory pressure for Phase 5 artifact export."
        )

        let fixtureRulesData = try JSONEncoder.prettyPrintedSorted.encode(
            fixtureRules.map(makePhase5FixtureRecord(from:))
        )
        try fixtureRulesData.write(to: directoryURL.appendingPathComponent("p5-rule-fixtures.json"), options: .atomic)

        let auditData = try JSONEncoder.prettyPrintedSorted.encode(artifactCoordinator.auditEntries)
        try auditData.write(to: directoryURL.appendingPathComponent("p5-audit-sample.json"), options: .atomic)

        let rulesWindowController = RulesWindowController(rulesCoordinator: artifactCoordinator)
        try rulesWindowController.exportWindowPNG(to: directoryURL.appendingPathComponent("p5-rule-editor.png").path)

        let actionNote = """
        # Phase 5 Action Backend Demo

        - Snapshot source: Phase 4 runtime specimens enriched into a live-style artifact snapshot.
        - Manual safety check: \(manualReport.map { "\($0.plan.requestedAction.title) generated \($0.outcomes.count) step(s)." } ?? "No manual target was available.")
        - Trigger safety check: simulated `\(RuleTriggerKind.memoryPressureCritical.title)` and recorded \(triggerReports.reduce(0) { $0 + $1.outcomes.count }) planned step(s) without executing destructive actions.
        - Executor: `StubActionExecutor`, so fixture action planning and audit persistence are verified without touching real processes.
        """
        try actionNote.write(
            to: directoryURL.appendingPathComponent("p5-action-backend-note.md"),
            atomically: true,
            encoding: .utf8
        )

        let triggerNote = """
        # Phase 5 Trigger Demo

        - Trigger: `\(RuleTriggerKind.memoryPressureCritical.title)`
        - Default rule safeguards: dry-run on, confirmation on, foreground protection on, cooldown 30 seconds.
        - Conservative behavior: trigger handling always executed with `allowExecution = false`, so matching rules become planned audit entries rather than live kills.
        - Evidence: `p5-audit-sample.json` includes planned trigger outcomes alongside manual fixture checks.
        """
        try triggerNote.write(
            to: directoryURL.appendingPathComponent("p5-trigger-demo-note.md"),
            atomically: true,
            encoding: .utf8
        )

        try? FileManager.default.removeItem(at: stagingDirectoryURL)
    }

    private func writePhase6Artifacts(
        to directory: String,
        using controller: PlaceholderWindowController
    ) throws {
        let directoryURL = URL(fileURLWithPath: directory)
        try FileManager.default.createDirectory(at: directoryURL, withIntermediateDirectories: true)

        let vc = controller.contentViewController as? PlaceholderViewController

        // Export screenshots for each view mode
        let modes: [(SidebarViewMode, String)] = [
            (.flat, "p6-flat-list.png"),
            (.parentTree, "p6-parent-tree.png"),
            (.applicationGroups, "p6-app-groups.png"),
            (.runtimeGroups, "p6-runtime-groups.png")
        ]
        for (mode, filename) in modes {
            vc?.setMode(mode)
            controller.window?.displayIfNeeded()
            try controller.exportWindowPNG(to: directoryURL.appendingPathComponent(filename).path)
        }

        // Export diagnostics bundle
        let diagnosticsDir = directoryURL.appendingPathComponent("p6-t4-diagnostics-sample")
        try vc?.writeDiagnosticsBundle(to: diagnosticsDir.path)
    }

    private func makePhase5ArtifactSnapshot() -> AppSnapshot {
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
        let syntheticRoot = ProcessSnapshot(
            identity: ProcessIdentity(
                pid: 8_801,
                startTime: Date(timeIntervalSince1970: 1_710_000_010),
                uid: 501,
                ppid: 1,
                pgid: 8_801,
                sessionId: 8_801,
                executablePath: "/usr/local/bin/dev-monitor-memory-hog",
                basename: "dev-monitor-memory-hog"
            ),
            metrics: ProcessMetrics(
                footprintBytes: 150_000_000,
                residentBytes: 120_000_000
            ),
            presentation: ProcessPresentation(
                displayName: "Memory Hog Fixture",
                subtitle: "Synthetic Phase 5 artifact process",
                runtimeKind: .genericCLI,
                namingConfidence: .high,
                projectName: "dev-monitor-memory-hog"
            )
        )
        let syntheticChild = ProcessSnapshot(
            identity: ProcessIdentity(
                pid: 8_802,
                startTime: Date(timeIntervalSince1970: 1_710_000_011),
                uid: 501,
                ppid: 8_801,
                pgid: 8_801,
                sessionId: 8_801,
                executablePath: "/usr/local/bin/dev-monitor-memory-hog-worker",
                basename: "dev-monitor-memory-hog-worker"
            ),
            metrics: ProcessMetrics(
                footprintBytes: 24_000_000,
                residentBytes: 18_000_000
            ),
            presentation: ProcessPresentation(
                displayName: "Memory Hog Worker",
                subtitle: "Synthetic Phase 5 artifact process",
                runtimeKind: .genericCLI,
                namingConfidence: .medium,
                projectName: "dev-monitor-memory-hog"
            )
        )
        let relatedProcesses = ProcessRelationshipResolver().applying(to: enrichedProcesses + [syntheticRoot, syntheticChild])

        return DefaultSnapshotBuilder().buildSnapshot(
            timestamp: Date(timeIntervalSince1970: 1_710_000_000),
            processes: relatedProcesses,
            groups: runtimeGroups,
            systemMetrics: SystemMetrics(
                memoryPressureState: "critical",
                thermalState: "serious",
                notes: ["phase-5 artifact export"]
            )
        )
    }

    private func makePhase5ArtifactRules() -> [KillRule] {
        [
            KillRule(
                id: UUID(uuidString: "11111111-1111-1111-1111-111111111111") ?? UUID(),
                name: "Node Preview",
                enabled: true,
                matcher: .runtimeKind(.node),
                action: .notify,
                safeguards: RuleSafeguards(),
                trigger: RuleTrigger(kind: .manual)
            ),
            KillRule(
                id: UUID(uuidString: "22222222-2222-2222-2222-222222222222") ?? UUID(),
                name: "Runtime Pressure Review",
                enabled: true,
                matcher: .minimumFootprintBytes(120_000_000),
                action: .killTree,
                safeguards: RuleSafeguards(
                    confirmBeforeAction: true,
                    dryRunOnly: true,
                    requiresSelection: false,
                    cooldownSeconds: 30,
                    blockForegroundApp: true,
                    hiddenOnly: false
                ),
                trigger: RuleTrigger(kind: .memoryPressureCritical)
            )
        ]
    }

    private func makePhase5FixtureRecord(from rule: KillRule) -> Phase5RuleFixtureRecord {
        Phase5RuleFixtureRecord(
            id: rule.id.uuidString,
            name: rule.name,
            matcher: makeMatcherLabel(for: rule.matcher),
            action: rule.action.title,
            trigger: rule.trigger.kind.title,
            safeguards: makeSafeguardLabels(for: rule.safeguards)
        )
    }

    private func makeSafeguardLabels(for safeguards: RuleSafeguards) -> [String] {
        var labels: [String] = []
        if safeguards.dryRunOnly {
            labels.append("dry-run")
        }
        if safeguards.confirmBeforeAction {
            labels.append("confirm")
        }
        if safeguards.requiresSelection {
            labels.append("requires-selection")
        }
        if safeguards.blockForegroundApp {
            labels.append("foreground-protection")
        }
        if safeguards.hiddenOnly {
            labels.append("hidden-only")
        }
        labels.append("cooldown=\(Int(safeguards.cooldownSeconds))s")
        return labels
    }

    private func makeMatcherLabel(for matcher: RuleMatcher) -> String {
        switch matcher {
        case let .exactName(value):
            return "exactName=\(value)"
        case let .regexName(value):
            return "regexName=\(value)"
        case let .bundleIdentifier(value):
            return "bundleIdentifier=\(value)"
        case let .executablePathContains(value):
            return "executablePathContains=\(value)"
        case let .runtimeKind(value):
            return "runtimeKind=\(value.rawValue)"
        case let .minimumFootprintBytes(value):
            return "minimumFootprintBytes=\(value)"
        case let .ancestorNameContains(value):
            return "ancestorNameContains=\(value)"
        }
    }

    private func scheduleArtifactExportsIfNeeded(using controller: PlaceholderWindowController) {
        guard
            launchConfiguration.exportUIScreenshotPath != nil
                || launchConfiguration.exportPhase5GoldensDirectory != nil
                || launchConfiguration.exportDiagnosticsPath != nil
                || launchConfiguration.exportPhase6GoldensDirectory != nil
        else {
            return
        }

        DispatchQueue.main.asyncAfter(deadline: .now() + 4.0) {
            do {
                if let exportPath = self.launchConfiguration.exportUIScreenshotPath {
                    try controller.exportWindowPNG(to: exportPath)
                }
                if let exportDirectory = self.launchConfiguration.exportPhase5GoldensDirectory {
                    try self.writePhase5Artifacts(
                        to: exportDirectory,
                        using: controller
                    )
                }
                if let diagnosticsPath = self.launchConfiguration.exportDiagnosticsPath {
                    try (controller.contentViewController as? PlaceholderViewController)?
                        .writeDiagnosticsBundle(to: diagnosticsPath)
                }
                if let exportDirectory = self.launchConfiguration.exportPhase6GoldensDirectory {
                    try self.writePhase6Artifacts(
                        to: exportDirectory,
                        using: controller
                    )
                }
            } catch {
                fputs("MonitorApp artifact export failed: \(error.localizedDescription)\n", stderr)
            }
            NSApp.terminate(nil)
        }
    }
}

struct LaunchConfiguration {
    var dumpProcessesJSONPath: String?
    var exportSnapshotJSONPath: String?
    var exportUIScreenshotPath: String?
    var exportPhase3GoldensDirectory: String?
    var exportPhase4GoldensDirectory: String?
    var exportPhase5GoldensDirectory: String?
    var exportDiagnosticsPath: String?
    var exportPhase6GoldensDirectory: String?
    var initialViewMode: SidebarViewMode = .flat

    static func fromCommandLine(arguments: [String] = CommandLine.arguments) -> LaunchConfiguration {
        var configuration = LaunchConfiguration()
        var index = 1

        while index < arguments.count {
            switch arguments[index] {
            case "--dump-processes-json":
                index += 1
                if index < arguments.count {
                    configuration.dumpProcessesJSONPath = arguments[index]
                }
            case "--export-snapshot-json":
                index += 1
                if index < arguments.count {
                    configuration.exportSnapshotJSONPath = arguments[index]
                }
            case "--export-ui-screenshot":
                index += 1
                if index < arguments.count {
                    configuration.exportUIScreenshotPath = arguments[index]
                }
            case "--export-phase3-goldens":
                index += 1
                if index < arguments.count {
                    configuration.exportPhase3GoldensDirectory = arguments[index]
                }
            case "--export-phase4-goldens":
                index += 1
                if index < arguments.count {
                    configuration.exportPhase4GoldensDirectory = arguments[index]
                }
            case "--export-phase5-goldens":
                index += 1
                if index < arguments.count {
                    configuration.exportPhase5GoldensDirectory = arguments[index]
                }
            case "--export-diagnostics":
                index += 1
                if index < arguments.count {
                    configuration.exportDiagnosticsPath = arguments[index]
                }
            case "--export-phase6-goldens":
                index += 1
                if index < arguments.count {
                    configuration.exportPhase6GoldensDirectory = arguments[index]
                }
            case "--initial-view-mode":
                index += 1
                if index < arguments.count {
                    configuration.initialViewMode = SidebarViewMode(commandLineValue: arguments[index]) ?? .flat
                }
            default:
                break
            }
            index += 1
        }

        return configuration
    }

    var runsHeadless: Bool {
        dumpProcessesJSONPath != nil
            || exportSnapshotJSONPath != nil
            || exportPhase3GoldensDirectory != nil
            || exportPhase4GoldensDirectory != nil
    }
}

@MainActor
private func buildLiveSnapshotOutput(
    inventory: BridgeProcessInventory,
    processes: [ProcessSnapshot],
    metadataCache: WorkspaceAppMetadataCache,
    runtimeEnrichmentCoordinator: RuntimeEnrichmentCoordinator,
    systemTriggerSnapshot: SystemTriggerSnapshot,
    phaseNote: String,
    prioritizedStableKeys: Set<String> = []
) -> LiveSnapshotOutput {
    metadataCache.reconcile(with: processes)

    let appMetadataByStableKey = metadataCache.appMetadataByStableKey()
    let mergedProcesses = processes.map { process in
        process.merging(appMetadata: appMetadataByStableKey[process.identity.stableKey])
    }
    let relatedProcesses = ProcessRelationshipResolver().applying(to: mergedProcesses)
    let runtimeEnrichment = runtimeEnrichmentCoordinator.apply(to: relatedProcesses, prioritizedStableKeys: prioritizedStableKeys)
    let applicationGroups = ApplicationGroupingStrategy().groups(for: runtimeEnrichment.processes)
    let groups = applicationGroups + runtimeEnrichment.runtimeGroups

    let snapshot = DefaultSnapshotBuilder().buildSnapshot(
        timestamp: inventory.sampledAt,
        processes: runtimeEnrichment.processes,
        groups: groups,
        systemMetrics: SystemMetrics(
            memoryPressureState: systemTriggerSnapshot.memoryPressureState,
            thermalState: systemTriggerSnapshot.thermalState,
            notes: [
                phaseNote,
                "requested_pid_count=\(inventory.requestedPIDCount)",
                "dropped_pid_count=\(inventory.droppedPIDCount)",
                "metrics_failures=\(inventory.failures.filter { $0.stage == .metrics }.count)",
                "runtime_group_count=\(runtimeEnrichment.runtimeGroups.count)",
                "runtime_analysis_count=\(runtimeEnrichment.analysesByStableKey.count)",
                "memory_pressure=\(systemTriggerSnapshot.memoryPressureState)",
                "thermal_state=\(systemTriggerSnapshot.thermalState)"
            ]
        )
    )

    return LiveSnapshotOutput(
        snapshot: snapshot,
        sampledProcessCount: inventory.collectedPIDCount,
        metadataSummary: metadataCache.summary(limit: 4)
    )
}

public protocol WorkspaceAppMetadataSource {
    var processIdentifier: Int32 { get }
    var localizedName: String? { get }
    var bundleIdentifier: String? { get }
    var bundleURL: URL? { get }
    var executableURL: URL? { get }
}

extension NSRunningApplication: WorkspaceAppMetadataSource {}

public struct WorkspaceAppMetadataRecord: Codable, Hashable, Sendable {
    public var localizedName: String?
    public var bundleIdentifier: String?
    public var bundleURL: URL?
    public var executableURL: URL?
    public var iconToken: String

    public init(
        localizedName: String?,
        bundleIdentifier: String?,
        bundleURL: URL?,
        executableURL: URL?,
        iconToken: String
    ) {
        self.localizedName = localizedName
        self.bundleIdentifier = bundleIdentifier
        self.bundleURL = bundleURL
        self.executableURL = executableURL
        self.iconToken = iconToken
    }

    public var displayName: String {
        if let localizedName, !localizedName.isEmpty {
            return localizedName
        }
        if let bundleIdentifier, !bundleIdentifier.isEmpty {
            return bundleIdentifier
        }
        if let executableName = executableURL?.lastPathComponent, !executableName.isEmpty {
            return executableName
        }
        return "Unknown app"
    }
}

public struct WorkspaceAppMetadataSummary: Codable, Hashable, Sendable {
    public var trackedCount: Int
    public var resolvedCount: Int
    public var previewNames: [String]

    public init(trackedCount: Int, resolvedCount: Int, previewNames: [String]) {
        self.trackedCount = trackedCount
        self.resolvedCount = resolvedCount
        self.previewNames = previewNames
    }
}

private extension JSONEncoder {
    static var prettyPrintedSorted: JSONEncoder {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        return encoder
    }
}

@MainActor
public final class WorkspaceAppMetadataCache {
    private let workspace: NSWorkspace
    private let notificationCenter: NotificationCenter
    private var observationTokens: [NSObjectProtocol] = []

    private var stagedMetadataByPID: [Int32: WorkspaceAppMetadataRecord] = [:]
    private var resolvedMetadataByIdentity: [ProcessIdentity: WorkspaceAppMetadataRecord] = [:]

    public init(
        workspace: NSWorkspace = .shared,
        notificationCenter: NotificationCenter? = nil,
        seedImmediately: Bool = true,
        observeImmediately: Bool = true
    ) {
        self.workspace = workspace
        self.notificationCenter = notificationCenter ?? workspace.notificationCenter

        if seedImmediately {
            seedFromRunningApplications()
        }
        if observeImmediately {
            startObserving()
        }
    }

    public var trackedCount: Int {
        stagedMetadataByPID.count
    }

    public var resolvedCount: Int {
        resolvedMetadataByIdentity.count
    }

    public func seedFromRunningApplications() {
        seed(from: workspace.runningApplications)
    }

    public func seed<Applications: Sequence>(from applications: Applications) where Applications.Element: WorkspaceAppMetadataSource {
        for application in applications {
            upsert(application)
        }
    }

    public func reconcile(with processes: [ProcessSnapshot]) {
        let identitiesByPID = Dictionary(uniqueKeysWithValues: processes.map { ($0.identity.pid, $0.identity) })
        var reconciled: [ProcessIdentity: WorkspaceAppMetadataRecord] = [:]
        reconciled.reserveCapacity(identitiesByPID.count)

        for (pid, identity) in identitiesByPID {
            guard let metadata = stagedMetadataByPID[pid] else {
                continue
            }
            reconciled[identity] = metadata
        }

        resolvedMetadataByIdentity = reconciled
    }

    public func metadata(for pid: Int32) -> WorkspaceAppMetadataRecord? {
        if let resolved = resolvedMetadataByIdentity.first(where: { $0.key.pid == pid })?.value {
            return resolved
        }
        return stagedMetadataByPID[pid]
    }

    public func metadata(for identity: ProcessIdentity) -> WorkspaceAppMetadataRecord? {
        if let resolved = resolvedMetadataByIdentity[identity] {
            return resolved
        }
        return stagedMetadataByPID[identity.pid]
    }

    public func appMetadataByStableKey() -> [String: AppMetadataRecord] {
        Dictionary(uniqueKeysWithValues: resolvedMetadataByIdentity.map { identity, metadata in
            (
                identity.stableKey,
                AppMetadataRecord(
                    localizedName: metadata.localizedName,
                    bundleIdentifier: metadata.bundleIdentifier,
                    bundleURL: metadata.bundleURL,
                    executableURL: metadata.executableURL,
                    iconToken: metadata.iconToken
                )
            )
        })
    }

    public func summary(limit: Int = 4) -> WorkspaceAppMetadataSummary {
        let stableByPID = Dictionary(uniqueKeysWithValues: resolvedMetadataByIdentity.map { ($0.key.pid, $0.value) })

        let stablePreview = stableByPID
            .sorted { lhs, rhs in recordSortKey(lhs.value, pid: lhs.key) < recordSortKey(rhs.value, pid: rhs.key) }
            .map { $0.value.displayName }

        let stagedPreview = stagedMetadataByPID
            .sorted { recordSortKey($0.value, pid: $0.key) < recordSortKey($1.value, pid: $1.key) }
            .filter { stableByPID[$0.key] == nil }
            .map { $0.value.displayName }

        return WorkspaceAppMetadataSummary(
            trackedCount: trackedCount,
            resolvedCount: resolvedCount,
            previewNames: Array((stablePreview + stagedPreview).prefix(limit))
        )
    }

    public func startObserving() {
        guard observationTokens.isEmpty else {
            return
        }

        let launchToken = notificationCenter.addObserver(
            forName: NSWorkspace.didLaunchApplicationNotification,
            object: nil,
            queue: .main
        ) { [weak self] notification in
            guard let application = notification.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication else {
                return
            }

            Task { @MainActor [weak self] in
                self?.upsert(application)
            }
        }

        let terminateToken = notificationCenter.addObserver(
            forName: NSWorkspace.didTerminateApplicationNotification,
            object: nil,
            queue: .main
        ) { [weak self] notification in
            guard let application = notification.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication else {
                return
            }

            Task { @MainActor [weak self] in
                self?.removeMetadata(forPID: application.processIdentifier)
            }
        }

        observationTokens = [launchToken, terminateToken]
    }

    public func stopObserving() {
        guard !observationTokens.isEmpty else {
            return
        }

        for token in observationTokens {
            notificationCenter.removeObserver(token)
        }
        observationTokens.removeAll()
    }

    private func upsert<Application: WorkspaceAppMetadataSource>(_ application: Application) {
        stagedMetadataByPID[application.processIdentifier] = makeRecord(from: application)
    }

    private func removeMetadata(forPID pid: Int32) {
        stagedMetadataByPID.removeValue(forKey: pid)
        resolvedMetadataByIdentity = resolvedMetadataByIdentity.filter { $0.key.pid != pid }
    }

    private func makeRecord<Application: WorkspaceAppMetadataSource>(from application: Application) -> WorkspaceAppMetadataRecord {
        WorkspaceAppMetadataRecord(
            localizedName: application.localizedName,
            bundleIdentifier: application.bundleIdentifier,
            bundleURL: application.bundleURL,
            executableURL: application.executableURL,
            iconToken: iconToken(from: application)
        )
    }

    private func iconToken<Application: WorkspaceAppMetadataSource>(from application: Application) -> String {
        if let bundleIdentifier = application.bundleIdentifier, !bundleIdentifier.isEmpty {
            return "bundle-id:\(bundleIdentifier)"
        }
        if let bundleURL = application.bundleURL?.path, !bundleURL.isEmpty {
            return "bundle-url:\(bundleURL)"
        }
        if let executableURL = application.executableURL?.path, !executableURL.isEmpty {
            return "executable-url:\(executableURL)"
        }
        return "pid:\(application.processIdentifier)"
    }

    private func recordSortKey(_ record: WorkspaceAppMetadataRecord, pid: Int32) -> String {
        "\(record.displayName.lowercased())|\(pid)"
    }
}
