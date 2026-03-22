import Foundation

public struct NamingConfidence: Codable, Hashable, Sendable {
    public var value: Double

    public init(value: Double) {
        self.value = value
    }

    public static let unknown = NamingConfidence(value: 0)
    public static let low = NamingConfidence(value: 0.25)
    public static let medium = NamingConfidence(value: 0.5)
    public static let high = NamingConfidence(value: 0.85)
    public static let certain = NamingConfidence(value: 1)
}

public enum RuntimeKind: String, Codable, Hashable, Sendable, CaseIterable {
    case unknown
    case app
    case java
    case node
    case python
    case browserHelper
    case genericCLI
    case system
}

public enum GroupKind: String, Codable, Hashable, Sendable {
    case flat
    case parentTree
    case application
    case runtime
}

public enum RuleActionKind: String, Codable, Hashable, Sendable, CaseIterable {
    case notify
    case forceQuit
    case terminate
    case quit
    case killTree
}

public enum RuleTriggerKind: String, Codable, Hashable, Sendable, CaseIterable {
    case manual
    case thresholdExceeded
    case watchListMatch
    case memoryPressureWarning
    case memoryPressureCritical
    case thermalSerious
    case thermalCritical
}

public struct RuleSafeguards: Codable, Hashable, Sendable {
    public var confirmBeforeAction: Bool
    public var dryRunOnly: Bool
    public var requiresSelection: Bool
    public var cooldownSeconds: TimeInterval
    public var blockForegroundApp: Bool
    public var hiddenOnly: Bool

    public init(
        confirmBeforeAction: Bool = true,
        dryRunOnly: Bool = true,
        requiresSelection: Bool = true,
        cooldownSeconds: TimeInterval = 30,
        blockForegroundApp: Bool = true,
        hiddenOnly: Bool = false
    ) {
        self.confirmBeforeAction = confirmBeforeAction
        self.dryRunOnly = dryRunOnly
        self.requiresSelection = requiresSelection
        self.cooldownSeconds = cooldownSeconds
        self.blockForegroundApp = blockForegroundApp
        self.hiddenOnly = hiddenOnly
    }
}

public enum RuleMatcher: Codable, Hashable, Sendable {
    case exactName(String)
    case regexName(String)
    case executablePathContains(String)
    case bundleIdentifier(String)
    case runtimeKind(RuntimeKind)
    case minimumFootprintBytes(Int64)
    case ancestorNameContains(String)
}

public struct RuleTrigger: Codable, Hashable, Sendable {
    public var kind: RuleTriggerKind
    public var detail: String?

    public init(kind: RuleTriggerKind, detail: String? = nil) {
        self.kind = kind
        self.detail = detail
    }
}

public struct KillRule: Codable, Hashable, Sendable {
    public var id: UUID
    public var name: String
    public var enabled: Bool
    public var matcher: RuleMatcher
    public var action: RuleActionKind
    public var safeguards: RuleSafeguards
    public var trigger: RuleTrigger

    public init(
        id: UUID = UUID(),
        name: String = "New Rule",
        enabled: Bool = true,
        matcher: RuleMatcher,
        action: RuleActionKind,
        safeguards: RuleSafeguards = RuleSafeguards(),
        trigger: RuleTrigger = RuleTrigger(kind: .manual)
    ) {
        self.id = id
        self.name = name
        self.enabled = enabled
        self.matcher = matcher
        self.action = action
        self.safeguards = safeguards
        self.trigger = trigger
    }
}

public struct ProcessIdentity: Codable, Hashable, Sendable {
    public var pid: Int32
    public var startTime: Date
    public var uid: UInt32
    public var ppid: Int32
    public var pgid: Int32
    public var sessionId: Int32
    public var executablePath: String
    public var basename: String
    public var bundleIdentifier: String?

    public init(
        pid: Int32,
        startTime: Date,
        uid: UInt32,
        ppid: Int32,
        pgid: Int32,
        sessionId: Int32,
        executablePath: String,
        basename: String,
        bundleIdentifier: String? = nil
    ) {
        self.pid = pid
        self.startTime = startTime
        self.uid = uid
        self.ppid = ppid
        self.pgid = pgid
        self.sessionId = sessionId
        self.executablePath = executablePath
        self.basename = basename
        self.bundleIdentifier = bundleIdentifier
    }
}

public extension ProcessIdentity {
    var stableKey: String {
        let micros = Int64((startTime.timeIntervalSince1970 * 1_000_000).rounded())
        return "\(pid)-\(micros)"
    }
}

public struct ProcessMetrics: Codable, Hashable, Sendable {
    public var cpuPercent: Double?
    public var cpuUserTime: TimeInterval?
    public var cpuSystemTime: TimeInterval?
    public var footprintBytes: Int64?
    public var residentBytes: Int64?
    public var virtualBytes: Int64?
    public var diskReadBytes: Int64?
    public var diskWriteBytes: Int64?
    public var energyNanojoules: Int64?
    public var threadCount: Int?
    public var fdCount: Int?

    public init(
        cpuPercent: Double? = nil,
        cpuUserTime: TimeInterval? = nil,
        cpuSystemTime: TimeInterval? = nil,
        footprintBytes: Int64? = nil,
        residentBytes: Int64? = nil,
        virtualBytes: Int64? = nil,
        diskReadBytes: Int64? = nil,
        diskWriteBytes: Int64? = nil,
        energyNanojoules: Int64? = nil,
        threadCount: Int? = nil,
        fdCount: Int? = nil
    ) {
        self.cpuPercent = cpuPercent
        self.cpuUserTime = cpuUserTime
        self.cpuSystemTime = cpuSystemTime
        self.footprintBytes = footprintBytes
        self.residentBytes = residentBytes
        self.virtualBytes = virtualBytes
        self.diskReadBytes = diskReadBytes
        self.diskWriteBytes = diskWriteBytes
        self.energyNanojoules = energyNanojoules
        self.threadCount = threadCount
        self.fdCount = fdCount
    }
}

public struct ProcessPresentation: Codable, Hashable, Sendable {
    public var displayName: String
    public var subtitle: String?
    public var runtimeKind: RuntimeKind
    public var namingConfidence: NamingConfidence
    public var projectName: String?
    public var iconToken: String?
    public var groupHints: [String]

    public init(
        displayName: String,
        subtitle: String? = nil,
        runtimeKind: RuntimeKind = .unknown,
        namingConfidence: NamingConfidence = .unknown,
        projectName: String? = nil,
        iconToken: String? = nil,
        groupHints: [String] = []
    ) {
        self.displayName = displayName
        self.subtitle = subtitle
        self.runtimeKind = runtimeKind
        self.namingConfidence = namingConfidence
        self.projectName = projectName
        self.iconToken = iconToken
        self.groupHints = groupHints
    }
}

public struct AppMetadataRecord: Codable, Hashable, Sendable {
    public var localizedName: String?
    public var bundleIdentifier: String?
    public var bundleURL: URL?
    public var executableURL: URL?
    public var iconToken: String?

    public init(
        localizedName: String? = nil,
        bundleIdentifier: String? = nil,
        bundleURL: URL? = nil,
        executableURL: URL? = nil,
        iconToken: String? = nil
    ) {
        self.localizedName = localizedName
        self.bundleIdentifier = bundleIdentifier
        self.bundleURL = bundleURL
        self.executableURL = executableURL
        self.iconToken = iconToken
    }
}

public enum LaunchContextUnavailableReason: String, Codable, Hashable, Sendable {
    case permissionDenied
    case exited
    case unsupported
    case unavailable
    case unknown
}

public enum ProcessLaunchContextField: Codable, Hashable, Sendable {
    case available(String)
    case unavailable(LaunchContextUnavailableReason)
}

public struct ProcessLaunchContext: Codable, Hashable, Sendable {
    public var commandLine: ProcessLaunchContextField
    public var currentWorkingDirectory: ProcessLaunchContextField

    public init(
        commandLine: ProcessLaunchContextField,
        currentWorkingDirectory: ProcessLaunchContextField
    ) {
        self.commandLine = commandLine
        self.currentWorkingDirectory = currentWorkingDirectory
    }
}

public protocol ProcessLaunchContextProvider: Sendable {
    func launchContext(for identity: ProcessIdentity) -> ProcessLaunchContext
}

public struct ProcessSnapshot: Codable, Hashable, Sendable {
    public var identity: ProcessIdentity
    public var metrics: ProcessMetrics
    public var presentation: ProcessPresentation
    public var parent: ProcessIdentity?
    public var children: [ProcessIdentity]
    public var tags: [String]

    public init(
        identity: ProcessIdentity,
        metrics: ProcessMetrics = ProcessMetrics(),
        presentation: ProcessPresentation,
        parent: ProcessIdentity? = nil,
        children: [ProcessIdentity] = [],
        tags: [String] = []
    ) {
        self.identity = identity
        self.metrics = metrics
        self.presentation = presentation
        self.parent = parent
        self.children = children
        self.tags = tags
    }
}

public extension ProcessSnapshot {
    func merging(appMetadata: AppMetadataRecord?) -> ProcessSnapshot {
        guard let appMetadata else {
            return self
        }

        var mergedIdentity = identity
        if mergedIdentity.bundleIdentifier == nil {
            mergedIdentity.bundleIdentifier = appMetadata.bundleIdentifier
        }

        var mergedPresentation = presentation
        if let localizedName = appMetadata.localizedName, !localizedName.isEmpty {
            mergedPresentation.displayName = localizedName
        }
        if mergedPresentation.projectName == nil, let bundleURL = appMetadata.bundleURL {
            mergedPresentation.projectName = bundleURL.deletingPathExtension().lastPathComponent
        }
        if mergedPresentation.iconToken == nil {
            mergedPresentation.iconToken = appMetadata.iconToken
        }

        if let executableURL = appMetadata.executableURL, presentation.subtitle == nil {
            mergedPresentation.subtitle = executableURL.path
        } else if let bundleURL = appMetadata.bundleURL, presentation.subtitle == nil {
            mergedPresentation.subtitle = bundleURL.path
        }

        return ProcessSnapshot(
            identity: mergedIdentity,
            metrics: metrics,
            presentation: mergedPresentation,
            parent: parent,
            children: children,
            tags: tags
        )
    }
}

public struct GroupSnapshot: Codable, Hashable, Sendable {
    public var groupId: String
    public var groupKind: GroupKind
    public var displayName: String
    public var memberIdentities: [ProcessIdentity]
    public var inclusiveMetrics: ProcessMetrics
    public var exclusiveMetrics: ProcessMetrics?
    public var rootIdentity: ProcessIdentity?
    public var explanation: String?

    public init(
        groupId: String,
        groupKind: GroupKind,
        displayName: String,
        memberIdentities: [ProcessIdentity],
        inclusiveMetrics: ProcessMetrics,
        exclusiveMetrics: ProcessMetrics? = nil,
        rootIdentity: ProcessIdentity? = nil,
        explanation: String? = nil
    ) {
        self.groupId = groupId
        self.groupKind = groupKind
        self.displayName = displayName
        self.memberIdentities = memberIdentities
        self.inclusiveMetrics = inclusiveMetrics
        self.exclusiveMetrics = exclusiveMetrics
        self.rootIdentity = rootIdentity
        self.explanation = explanation
    }
}

public struct ProcessRelationshipResolver: Sendable {
    public init() {}

    public func applying(to processes: [ProcessSnapshot]) -> [ProcessSnapshot] {
        let identitiesByPID = Dictionary(uniqueKeysWithValues: processes.map { ($0.identity.pid, $0.identity) })
        let childrenByParentPID = Dictionary(grouping: processes, by: { $0.identity.ppid })

        return processes.map { process in
            let parentIdentity = identitiesByPID[process.identity.ppid]
            let childIdentities = (childrenByParentPID[process.identity.pid] ?? [])
                .map(\.identity)
                .sorted { $0.stableKey < $1.stableKey }

            return ProcessSnapshot(
                identity: process.identity,
                metrics: process.metrics,
                presentation: process.presentation,
                parent: parentIdentity,
                children: childIdentities,
                tags: process.tags
            )
        }
    }
}

public struct ProcessMetricsAggregator: Sendable {
    public init() {}

    public func inclusiveMetrics(for processes: [ProcessSnapshot]) -> ProcessMetrics {
        ProcessMetrics(
            cpuPercent: aggregate(processes.compactMap { $0.metrics.cpuPercent }),
            cpuUserTime: aggregate(processes.compactMap { $0.metrics.cpuUserTime }),
            cpuSystemTime: aggregate(processes.compactMap { $0.metrics.cpuSystemTime }),
            footprintBytes: aggregate(processes.compactMap { $0.metrics.footprintBytes }),
            residentBytes: aggregate(processes.compactMap { $0.metrics.residentBytes }),
            virtualBytes: aggregate(processes.compactMap { $0.metrics.virtualBytes }),
            diskReadBytes: aggregate(processes.compactMap { $0.metrics.diskReadBytes }),
            diskWriteBytes: aggregate(processes.compactMap { $0.metrics.diskWriteBytes }),
            energyNanojoules: aggregate(processes.compactMap { $0.metrics.energyNanojoules }),
            threadCount: aggregate(processes.compactMap { $0.metrics.threadCount }),
            fdCount: aggregate(processes.compactMap { $0.metrics.fdCount })
        )
    }

    public func inclusiveMetrics(for memberStableKeys: Set<String>, in snapshot: AppSnapshot) -> ProcessMetrics {
        inclusiveMetrics(
            for: memberStableKeys.compactMap { snapshot.process(stableKey: $0) }
        )
    }

    public func exclusiveMetrics(for rootIdentity: ProcessIdentity?, in snapshot: AppSnapshot) -> ProcessMetrics? {
        guard let rootIdentity else {
            return nil
        }
        return snapshot.process(identity: rootIdentity)?.metrics
    }

    public func exclusiveMetrics(for process: ProcessSnapshot?) -> ProcessMetrics? {
        process?.metrics
    }

    private func aggregate<T: AdditiveArithmetic>(_ values: [T]) -> T? {
        guard !values.isEmpty else {
            return nil
        }
        return values.reduce(.zero, +)
    }
}

public enum ParentTreeNodeDisposition: String, Codable, Hashable, Sendable {
    case root
    case orphanRoot
    case child
}

public struct ParentTreeNode: Codable, Hashable, Sendable {
    public var nodeId: String
    public var process: ProcessSnapshot
    public var disposition: ParentTreeNodeDisposition
    public var memberStableKeys: [String]
    public var inclusiveMetrics: ProcessMetrics
    public var exclusiveMetrics: ProcessMetrics?
    public var children: [ParentTreeNode]

    public init(
        nodeId: String,
        process: ProcessSnapshot,
        disposition: ParentTreeNodeDisposition,
        memberStableKeys: [String],
        inclusiveMetrics: ProcessMetrics,
        exclusiveMetrics: ProcessMetrics?,
        children: [ParentTreeNode]
    ) {
        self.nodeId = nodeId
        self.process = process
        self.disposition = disposition
        self.memberStableKeys = memberStableKeys
        self.inclusiveMetrics = inclusiveMetrics
        self.exclusiveMetrics = exclusiveMetrics
        self.children = children
    }
}

public struct ParentTreeBuilder: Sendable {
    private let relationshipResolver: ProcessRelationshipResolver
    private let metricsAggregator: ProcessMetricsAggregator

    public init(
        relationshipResolver: ProcessRelationshipResolver = ProcessRelationshipResolver(),
        metricsAggregator: ProcessMetricsAggregator = ProcessMetricsAggregator()
    ) {
        self.relationshipResolver = relationshipResolver
        self.metricsAggregator = metricsAggregator
    }

    public func buildForest(from processes: [ProcessSnapshot]) -> [ParentTreeNode] {
        let relatedProcesses = relationshipResolver.applying(to: processes)
        let processesByStableKey = Dictionary(uniqueKeysWithValues: relatedProcesses.map { ($0.identity.stableKey, $0) })
        let childrenByParentStableKey = Dictionary(grouping: relatedProcesses, by: { $0.parent?.stableKey })

        let rootProcesses = relatedProcesses.filter { process in
            process.parent == nil
        }

        return rootProcesses
            .map { process in
                buildNode(
                    process: process,
                    rootStableKey: process.identity.stableKey,
                    processesByStableKey: processesByStableKey,
                    childrenByParentStableKey: childrenByParentStableKey
                )
            }
            .sorted(by: compareNodes)
    }

    private func buildNode(
        process: ProcessSnapshot,
        rootStableKey: String,
        processesByStableKey: [String: ProcessSnapshot],
        childrenByParentStableKey: [String?: [ProcessSnapshot]]
    ) -> ParentTreeNode {
        let childNodes = (childrenByParentStableKey[process.identity.stableKey] ?? [])
            .map { child in
                buildNode(
                    process: child,
                    rootStableKey: rootStableKey,
                    processesByStableKey: processesByStableKey,
                    childrenByParentStableKey: childrenByParentStableKey
                )
            }
            .sorted(by: compareNodes)

        let disposition = disposition(for: process)
        let nodeId = makeNodeID(for: process, rootStableKey: rootStableKey, disposition: disposition)
        let memberStableKeys = ([process.identity.stableKey] + childNodes.flatMap(\.memberStableKeys)).uniquedSorted()
        let inclusiveMetrics = metricsAggregator.inclusiveMetrics(
            for: memberStableKeys.compactMap { processesByStableKey[$0] }
        )

        return ParentTreeNode(
            nodeId: nodeId,
            process: process,
            disposition: disposition,
            memberStableKeys: memberStableKeys,
            inclusiveMetrics: inclusiveMetrics,
            exclusiveMetrics: metricsAggregator.exclusiveMetrics(for: process),
            children: childNodes
        )
    }

    private func disposition(for process: ProcessSnapshot) -> ParentTreeNodeDisposition {
        guard process.parent == nil else {
            return .child
        }
        return process.identity.ppid <= 1 ? .root : .orphanRoot
    }

    private func makeNodeID(
        for process: ProcessSnapshot,
        rootStableKey: String,
        disposition: ParentTreeNodeDisposition
    ) -> String {
        switch disposition {
        case .root:
            return "parent-tree:root:\(process.identity.stableKey)"
        case .orphanRoot:
            return "parent-tree:orphan:\(process.identity.stableKey)"
        case .child:
            return "parent-tree:\(rootStableKey):\(process.identity.stableKey)"
        }
    }

    private func compareNodes(_ lhs: ParentTreeNode, _ rhs: ParentTreeNode) -> Bool {
        let leftFootprint = lhs.inclusiveMetrics.footprintBytes ?? Int64.min
        let rightFootprint = rhs.inclusiveMetrics.footprintBytes ?? Int64.min
        if leftFootprint != rightFootprint {
            return leftFootprint > rightFootprint
        }

        let nameComparison = lhs.process.presentation.displayName.localizedCaseInsensitiveCompare(rhs.process.presentation.displayName)
        if nameComparison != .orderedSame {
            return nameComparison == .orderedAscending
        }

        return lhs.process.identity.stableKey < rhs.process.identity.stableKey
    }
}

public struct ApplicationGroupingStrategy: GroupingStrategy, Sendable {
    private let relationshipResolver: ProcessRelationshipResolver
    private let metricsAggregator: ProcessMetricsAggregator

    public init(
        relationshipResolver: ProcessRelationshipResolver = ProcessRelationshipResolver(),
        metricsAggregator: ProcessMetricsAggregator = ProcessMetricsAggregator()
    ) {
        self.relationshipResolver = relationshipResolver
        self.metricsAggregator = metricsAggregator
    }

    public func groups(for processes: [ProcessSnapshot]) -> [GroupSnapshot] {
        let relatedProcesses = relationshipResolver.applying(to: processes)
        let processesByStableKey = Dictionary(uniqueKeysWithValues: relatedProcesses.map { ($0.identity.stableKey, $0) })
        let directAnchorByStableKey = Dictionary(uniqueKeysWithValues: relatedProcesses.compactMap { process in
            directAnchor(for: process).map { (process.identity.stableKey, $0) }
        })

        let anchorByStableKey = Dictionary(uniqueKeysWithValues: relatedProcesses.map { process in
            (
                process.identity.stableKey,
                resolvedAnchor(
                    for: process,
                    processesByStableKey: processesByStableKey,
                    directAnchorByStableKey: directAnchorByStableKey
                )
            )
        })

        return Dictionary(grouping: relatedProcesses, by: { anchorByStableKey[$0.identity.stableKey] ?? .singleton($0.identity.stableKey) })
            .map { anchor, members in
                let memberSet = Set(members.map(\.identity.stableKey))
                let representative = representativeProcess(
                    from: members,
                    memberStableKeys: memberSet,
                    directAnchorByStableKey: directAnchorByStableKey
                )
                let sortedMembers = members.sorted(by: compareProcesses)

                return GroupSnapshot(
                    groupId: anchor.groupID,
                    groupKind: .application,
                    displayName: representative?.presentation.displayName ?? anchor.displayName,
                    memberIdentities: sortedMembers.map(\.identity),
                    inclusiveMetrics: metricsAggregator.inclusiveMetrics(for: sortedMembers),
                    exclusiveMetrics: metricsAggregator.exclusiveMetrics(for: representative),
                    rootIdentity: representative?.identity
                )
            }
            .sorted { $0.groupId < $1.groupId }
    }

    private func directAnchor(for process: ProcessSnapshot) -> ApplicationGroupAnchor? {
        if let bundleIdentifier = process.identity.bundleIdentifier?.trimmingCharacters(in: .whitespacesAndNewlines),
           !bundleIdentifier.isEmpty {
            return .bundleIdentifier(bundleIdentifier)
        }

        if let bundlePath = canonicalAppBundlePath(for: process) {
            return .bundlePath(bundlePath)
        }

        return nil
    }

    private func resolvedAnchor(
        for process: ProcessSnapshot,
        processesByStableKey: [String: ProcessSnapshot],
        directAnchorByStableKey: [String: ApplicationGroupAnchor]
    ) -> ApplicationGroupAnchor {
        if let directAnchor = directAnchorByStableKey[process.identity.stableKey] {
            if case .bundleIdentifier = directAnchor {
                return directAnchor
            }

            if isHelperLike(process), let ancestorAnchor = ancestorAnchor(for: process, processesByStableKey: processesByStableKey, directAnchorByStableKey: directAnchorByStableKey) {
                return ancestorAnchor
            }

            return directAnchor
        }

        if isHelperLike(process), let ancestorAnchor = ancestorAnchor(for: process, processesByStableKey: processesByStableKey, directAnchorByStableKey: directAnchorByStableKey) {
            return ancestorAnchor
        }

        return .singleton(process.identity.stableKey)
    }

    private func ancestorAnchor(
        for process: ProcessSnapshot,
        processesByStableKey: [String: ProcessSnapshot],
        directAnchorByStableKey: [String: ApplicationGroupAnchor]
    ) -> ApplicationGroupAnchor? {
        var cursor = process.parent
        while let parentIdentity = cursor {
            if let anchor = directAnchorByStableKey[parentIdentity.stableKey] {
                return anchor
            }
            cursor = processesByStableKey[parentIdentity.stableKey]?.parent
        }
        return nil
    }

    private func canonicalAppBundlePath(for process: ProcessSnapshot) -> String? {
        appBundlePath(in: process.identity.executablePath)
            ?? appBundlePath(in: process.presentation.subtitle)
    }

    private func appBundlePath(in candidate: String?) -> String? {
        guard let candidate, !candidate.isEmpty else {
            return nil
        }

        let components = URL(fileURLWithPath: candidate).standardized.pathComponents
        guard let appIndex = components.firstIndex(where: { $0.hasSuffix(".app") }) else {
            return nil
        }

        return NSString.path(withComponents: Array(components.prefix(appIndex + 1)))
    }

    private func representativeProcess(
        from members: [ProcessSnapshot],
        memberStableKeys: Set<String>,
        directAnchorByStableKey: [String: ApplicationGroupAnchor]
    ) -> ProcessSnapshot? {
        members.min { lhs, rhs in
            representativeRank(
                for: lhs,
                memberStableKeys: memberStableKeys,
                directAnchorByStableKey: directAnchorByStableKey
            ) < representativeRank(
                for: rhs,
                memberStableKeys: memberStableKeys,
                directAnchorByStableKey: directAnchorByStableKey
            )
        }
    }

    private func representativeRank(
        for process: ProcessSnapshot,
        memberStableKeys: Set<String>,
        directAnchorByStableKey: [String: ApplicationGroupAnchor]
    ) -> (Int, Int, String, String) {
        let parentInGroup = process.parent.map { memberStableKeys.contains($0.stableKey) } ?? false
        let appRank = process.presentation.runtimeKind == .app ? 0 : 1
        let directRank = directAnchorByStableKey[process.identity.stableKey] == nil ? 1 : 0
        let rootRank = parentInGroup ? 1 : 0
        return (
            rootRank,
            appRank + directRank,
            process.presentation.displayName.lowercased(),
            process.identity.stableKey
        )
    }

    private func isHelperLike(_ process: ProcessSnapshot) -> Bool {
        if process.presentation.runtimeKind == .browserHelper {
            return true
        }

        let candidate = [
            process.presentation.displayName as String?,
            process.identity.basename as String?,
            process.presentation.subtitle
        ]
        .compactMap { $0?.lowercased() }
        .joined(separator: " ")

        return [
            "helper",
            "renderer",
            "gpu",
            "utility",
            "service",
            "plugin",
            "worker",
            "broker",
            "crashpad",
            "monitor"
        ].contains { candidate.contains($0) }
    }

    private func compareProcesses(_ lhs: ProcessSnapshot, _ rhs: ProcessSnapshot) -> Bool {
        let nameComparison = lhs.presentation.displayName.localizedCaseInsensitiveCompare(rhs.presentation.displayName)
        if nameComparison != .orderedSame {
            return nameComparison == .orderedAscending
        }
        return lhs.identity.stableKey < rhs.identity.stableKey
    }
}

public struct RuntimeClassification: Codable, Hashable, Sendable {
    public var kind: RuntimeKind
    public var confidence: NamingConfidence
    public var groupHints: [String]

    public init(
        kind: RuntimeKind,
        confidence: NamingConfidence,
        groupHints: [String] = []
    ) {
        self.kind = kind
        self.confidence = confidence
        self.groupHints = groupHints
    }
}

public enum ProjectRootCandidateSource: String, Codable, Hashable, Sendable {
    case workingDirectory
    case scriptPath
    case classPath
    case jarPath
    case commandArgument
}

public enum ProjectRootInferenceSource: String, Codable, Hashable, Sendable {
    case packageJSON
    case gitDirectory
    case gradleSettings
    case gradleBuildFile
    case workingDirectoryFallback
    case scriptPathAncestor
    case classpathAncestor
    case jarAncestor
    case commandArgumentAncestor
}

public struct ProjectRootCandidate: Codable, Hashable, Sendable {
    public var path: String
    public var source: ProjectRootCandidateSource

    public init(path: String, source: ProjectRootCandidateSource) {
        self.path = path
        self.source = source
    }
}

public struct ProjectRootInference: Codable, Hashable, Sendable {
    public var rootPath: String
    public var projectName: String
    public var source: ProjectRootInferenceSource
    public var confidence: NamingConfidence
    public var explanation: String

    public init(
        rootPath: String,
        projectName: String,
        source: ProjectRootInferenceSource,
        confidence: NamingConfidence,
        explanation: String
    ) {
        self.rootPath = rootPath
        self.projectName = projectName
        self.source = source
        self.confidence = confidence
        self.explanation = explanation
    }
}

public struct ProjectRootPathStatus: Hashable, Sendable {
    public var exists: Bool
    public var isDirectory: Bool

    public init(exists: Bool, isDirectory: Bool) {
        self.exists = exists
        self.isDirectory = isDirectory
    }
}

public enum RuntimeGroupAnchorKind: String, Codable, Hashable, Sendable {
    case projectRoot
    case javaJar
    case javaMainClass
    case scriptPath
    case task
    case singleton
}

public struct RuntimeGroupAnchor: Codable, Hashable, Sendable {
    public var kind: RuntimeGroupAnchorKind
    public var identifier: String
    public var displayName: String
    public var explanation: String

    public init(
        kind: RuntimeGroupAnchorKind,
        identifier: String,
        displayName: String,
        explanation: String
    ) {
        self.kind = kind
        self.identifier = identifier
        self.displayName = displayName
        self.explanation = explanation
    }

    public var groupID: String {
        "runtime:\(kind.rawValue):\(identifier)"
    }
}

public struct RuntimeProcessAnalysis: Codable, Hashable, Sendable {
    public var stableKey: String
    public var runtimeKind: RuntimeKind
    public var displayName: String
    public var subtitle: String?
    public var namingConfidence: NamingConfidence
    public var projectName: String?
    public var groupHints: [String]
    public var groupAnchor: RuntimeGroupAnchor

    public init(
        stableKey: String,
        runtimeKind: RuntimeKind,
        displayName: String,
        subtitle: String?,
        namingConfidence: NamingConfidence,
        projectName: String?,
        groupHints: [String],
        groupAnchor: RuntimeGroupAnchor
    ) {
        self.stableKey = stableKey
        self.runtimeKind = runtimeKind
        self.displayName = displayName
        self.subtitle = subtitle
        self.namingConfidence = namingConfidence
        self.projectName = projectName
        self.groupHints = groupHints
        self.groupAnchor = groupAnchor
    }
}

public extension RuntimeProcessAnalysis {
    func applying(to process: ProcessSnapshot) -> ProcessSnapshot {
        var presentation = process.presentation
        presentation.displayName = displayName
        presentation.runtimeKind = runtimeKind
        presentation.namingConfidence = namingConfidence
        presentation.projectName = projectName ?? presentation.projectName
        if let subtitle {
            presentation.subtitle = subtitle
        }
        presentation.groupHints = Array(Set(presentation.groupHints + groupHints)).sorted()

        return ProcessSnapshot(
            identity: process.identity,
            metrics: process.metrics,
            presentation: presentation,
            parent: process.parent,
            children: process.children,
            tags: process.tags
        )
    }
}

public struct ShellCommandLineParser: Sendable {
    public init() {}

    public func parse(_ commandLine: String) -> [String] {
        enum QuoteState {
            case none
            case single
            case double
        }

        var arguments: [String] = []
        var current = ""
        var state: QuoteState = .none
        var isEscaping = false

        for scalar in commandLine.unicodeScalars {
            let character = Character(scalar)

            if isEscaping {
                current.append(character)
                isEscaping = false
                continue
            }

            switch character {
            case "\\":
                if state == .single {
                    current.append(character)
                } else {
                    isEscaping = true
                }
            case "\"":
                switch state {
                case .none:
                    state = .double
                case .double:
                    state = .none
                case .single:
                    current.append(character)
                }
            case "'":
                switch state {
                case .none:
                    state = .single
                case .single:
                    state = .none
                case .double:
                    current.append(character)
                }
            case " ", "\t", "\n":
                if state == .none {
                    if !current.isEmpty {
                        arguments.append(current)
                        current.removeAll(keepingCapacity: true)
                    }
                } else {
                    current.append(character)
                }
            default:
                current.append(character)
            }
        }

        if isEscaping {
            current.append("\\")
        }
        if !current.isEmpty {
            arguments.append(current)
        }

        return arguments
    }
}

public final class ProjectRootInferrer: @unchecked Sendable {
    public typealias PathStatusResolver = @Sendable (String) -> ProjectRootPathStatus

    private let lock = NSLock()
    private var cache: [String: ProjectRootInference?] = [:]
    private let pathStatusResolver: PathStatusResolver
    private let maxDepth: Int

    public init(
        maxDepth: Int = 8,
        pathStatusResolver: @escaping PathStatusResolver = ProjectRootInferrer.defaultPathStatus
    ) {
        self.maxDepth = max(maxDepth, 1)
        self.pathStatusResolver = pathStatusResolver
    }

    public func infer(from candidates: [ProjectRootCandidate]) -> ProjectRootInference? {
        var bestMatch: (inference: ProjectRootInference, candidateSource: ProjectRootCandidateSource)?

        for candidate in candidates {
            let cacheKey = "\(candidate.source.rawValue):\(standardizedPath(candidate.path))"

            lock.lock()
            if let cached = cache[cacheKey] {
                lock.unlock()
                if let cached {
                    if let currentBest = bestMatch {
                        if projectRootInferenceRank(for: cached, candidateSource: candidate.source)
                            > projectRootInferenceRank(for: currentBest.inference, candidateSource: currentBest.candidateSource) {
                            bestMatch = (cached, candidate.source)
                        }
                    } else {
                        bestMatch = (cached, candidate.source)
                    }
                }
                continue
            }
            lock.unlock()

            let inference = inferSingle(candidate)

            lock.lock()
            cache[cacheKey] = inference
            lock.unlock()

            if let inference {
                if let currentBest = bestMatch {
                    if projectRootInferenceRank(for: inference, candidateSource: candidate.source)
                        > projectRootInferenceRank(for: currentBest.inference, candidateSource: currentBest.candidateSource) {
                        bestMatch = (inference, candidate.source)
                    }
                } else {
                    bestMatch = (inference, candidate.source)
                }
            }
        }

        return bestMatch?.inference
    }

    private func inferSingle(_ candidate: ProjectRootCandidate) -> ProjectRootInference? {
        let standardizedCandidatePath = standardizedPath(candidate.path)
        guard !standardizedCandidatePath.isEmpty else {
            return nil
        }

        let candidateStatus = pathStatusResolver(standardizedCandidatePath)
        var currentDirectory = searchDirectory(
            for: standardizedCandidatePath,
            status: candidateStatus
        )

        for _ in 0..<maxDepth {
            if let inference = markerInference(in: currentDirectory) {
                return inference
            }

            let parentDirectory = URL(fileURLWithPath: currentDirectory).deletingLastPathComponent().path
            if parentDirectory == currentDirectory {
                break
            }
            currentDirectory = parentDirectory
        }

        return fallbackInference(
            for: standardizedCandidatePath,
            candidateSource: candidate.source,
            candidateStatus: candidateStatus
        )
    }

    private func markerInference(in directoryPath: String) -> ProjectRootInference? {
        let packageJSONPath = NSString.path(withComponents: [directoryPath, "package.json"])
        if pathStatusResolver(packageJSONPath).exists {
            return ProjectRootInference(
                rootPath: directoryPath,
                projectName: URL(fileURLWithPath: directoryPath).lastPathComponent,
                source: .packageJSON,
                confidence: .high,
                explanation: "Grouped by project root inferred from package.json at \(directoryPath)."
            )
        }

        let workspacePath = NSString.path(withComponents: [directoryPath, "pnpm-workspace.yaml"])
        if pathStatusResolver(workspacePath).exists {
            return ProjectRootInference(
                rootPath: directoryPath,
                projectName: URL(fileURLWithPath: directoryPath).lastPathComponent,
                source: .packageJSON,
                confidence: .high,
                explanation: "Grouped by project root inferred from pnpm-workspace.yaml at \(directoryPath)."
            )
        }

        let settingsGradleKTSPath = NSString.path(withComponents: [directoryPath, "settings.gradle.kts"])
        if pathStatusResolver(settingsGradleKTSPath).exists {
            return ProjectRootInference(
                rootPath: directoryPath,
                projectName: URL(fileURLWithPath: directoryPath).lastPathComponent,
                source: .gradleSettings,
                confidence: .high,
                explanation: "Grouped by project root inferred from settings.gradle.kts at \(directoryPath)."
            )
        }

        let settingsGradlePath = NSString.path(withComponents: [directoryPath, "settings.gradle"])
        if pathStatusResolver(settingsGradlePath).exists {
            return ProjectRootInference(
                rootPath: directoryPath,
                projectName: URL(fileURLWithPath: directoryPath).lastPathComponent,
                source: .gradleSettings,
                confidence: .high,
                explanation: "Grouped by project root inferred from settings.gradle at \(directoryPath)."
            )
        }

        let buildGradleKTSPath = NSString.path(withComponents: [directoryPath, "build.gradle.kts"])
        if pathStatusResolver(buildGradleKTSPath).exists {
            return ProjectRootInference(
                rootPath: directoryPath,
                projectName: URL(fileURLWithPath: directoryPath).lastPathComponent,
                source: .gradleBuildFile,
                confidence: .medium,
                explanation: "Grouped by project root inferred from build.gradle.kts at \(directoryPath)."
            )
        }

        let buildGradlePath = NSString.path(withComponents: [directoryPath, "build.gradle"])
        if pathStatusResolver(buildGradlePath).exists {
            return ProjectRootInference(
                rootPath: directoryPath,
                projectName: URL(fileURLWithPath: directoryPath).lastPathComponent,
                source: .gradleBuildFile,
                confidence: .medium,
                explanation: "Grouped by project root inferred from build.gradle at \(directoryPath)."
            )
        }

        let gitDirectoryPath = NSString.path(withComponents: [directoryPath, ".git"])
        if pathStatusResolver(gitDirectoryPath).exists {
            return ProjectRootInference(
                rootPath: directoryPath,
                projectName: URL(fileURLWithPath: directoryPath).lastPathComponent,
                source: .gitDirectory,
                confidence: .medium,
                explanation: "Grouped by project root inferred from .git at \(directoryPath)."
            )
        }

        return nil
    }

    private func fallbackInference(
        for candidatePath: String,
        candidateSource: ProjectRootCandidateSource,
        candidateStatus: ProjectRootPathStatus
    ) -> ProjectRootInference? {
        var fallbackDirectory = searchDirectory(for: candidatePath, status: candidateStatus)

        while isGenericBuildDirectory(fallbackDirectory) {
            let parentDirectory = URL(fileURLWithPath: fallbackDirectory).deletingLastPathComponent().path
            if parentDirectory == fallbackDirectory {
                break
            }
            fallbackDirectory = parentDirectory
        }

        guard
            !fallbackDirectory.isEmpty,
            fallbackDirectory != "/",
            !URL(fileURLWithPath: fallbackDirectory).lastPathComponent.isEmpty
        else {
            return nil
        }

        let source: ProjectRootInferenceSource
        let explanation: String

        switch candidateSource {
        case .workingDirectory:
            source = .workingDirectoryFallback
            explanation = "Grouped by working directory fallback at \(fallbackDirectory)."
        case .scriptPath:
            source = .scriptPathAncestor
            explanation = "Grouped by script-path ancestry at \(fallbackDirectory)."
        case .classPath:
            source = .classpathAncestor
            explanation = "Grouped by classpath ancestry at \(fallbackDirectory)."
        case .jarPath:
            source = .jarAncestor
            explanation = "Grouped by jar-path ancestry at \(fallbackDirectory)."
        case .commandArgument:
            source = .commandArgumentAncestor
            explanation = "Grouped by command-argument ancestry at \(fallbackDirectory)."
        }

        return ProjectRootInference(
            rootPath: fallbackDirectory,
            projectName: URL(fileURLWithPath: fallbackDirectory).lastPathComponent,
            source: source,
            confidence: .low,
            explanation: explanation
        )
    }

    private func searchDirectory(
        for candidatePath: String,
        status: ProjectRootPathStatus
    ) -> String {
        if status.isDirectory {
            return candidatePath
        }
        return URL(fileURLWithPath: candidatePath).deletingLastPathComponent().path
    }

    private func isGenericBuildDirectory(_ path: String) -> Bool {
        let genericNames = Set([
            "build",
            ".build",
            "dist",
            "out",
            "classes",
            "java",
            "main",
            "resources",
            "bin",
            "scripts"
        ])
        return genericNames.contains(URL(fileURLWithPath: path).lastPathComponent.lowercased())
    }

    public static func defaultPathStatus(_ path: String) -> ProjectRootPathStatus {
        var isDirectory = ObjCBool(false)
        let exists = FileManager.default.fileExists(atPath: path, isDirectory: &isDirectory)
        return ProjectRootPathStatus(exists: exists, isDirectory: isDirectory.boolValue)
    }
}

public struct RuntimeProcessAnalyzer: Sendable {
    private let commandLineParser: ShellCommandLineParser

    public init(commandLineParser: ShellCommandLineParser = ShellCommandLineParser()) {
        self.commandLineParser = commandLineParser
    }

    public func analyze(
        process: ProcessSnapshot,
        launchContext: ProcessLaunchContext? = nil,
        projectRootInferrer: ProjectRootInferrer? = nil
    ) -> RuntimeProcessAnalysis {
        let runtimeContext = RuntimeResolvedLaunchContext(
            launchContext: launchContext,
            parser: commandLineParser
        )
        let classification = classify(process: process, runtimeContext: runtimeContext)
        let projectRoot = projectRootInferrer.flatMap {
            inferProjectRoot(
                for: process,
                runtimeContext: runtimeContext,
                with: $0
            )
        }

        switch classification.kind {
        case .app:
            return makeAppAnalysis(
                process: process,
                classification: classification
            )
        case .browserHelper:
            return makeBrowserHelperAnalysis(
                process: process,
                classification: classification
            )
        case .java:
            return makeJavaAnalysis(
                process: process,
                runtimeContext: runtimeContext,
                classification: classification,
                projectRoot: projectRoot
            )
        case .node:
            return makeNodeAnalysis(
                process: process,
                runtimeContext: runtimeContext,
                classification: classification,
                projectRoot: projectRoot
            )
        case .python:
            return makePythonAnalysis(
                process: process,
                runtimeContext: runtimeContext,
                classification: classification,
                projectRoot: projectRoot
            )
        case .genericCLI:
            return makeGenericCLIAnalysis(
                process: process,
                runtimeContext: runtimeContext,
                classification: classification,
                projectRoot: projectRoot
            )
        case .system:
            return makeSystemAnalysis(
                process: process,
                classification: classification
            )
        case .unknown:
            return makeFallbackAnalysis(
                process: process,
                runtimeKind: .unknown,
                displayName: fallbackDisplayName(for: process),
                subtitle: process.presentation.subtitle,
                confidence: classification.confidence,
                projectName: projectRoot?.projectName,
                groupHints: classification.groupHints,
                groupAnchor: singletonAnchor(for: process, explanation: "No trustworthy runtime anchor was found, so this process stays a singleton.")
            )
        }
    }

    public func classify(
        process: ProcessSnapshot,
        launchContext: ProcessLaunchContext? = nil
    ) -> RuntimeClassification {
        classify(
            process: process,
            runtimeContext: RuntimeResolvedLaunchContext(
                launchContext: launchContext,
                parser: commandLineParser
            )
        )
    }

    private func classify(
        process: ProcessSnapshot,
        runtimeContext: RuntimeResolvedLaunchContext
    ) -> RuntimeClassification {
        let executablePath = process.identity.executablePath.lowercased()
        let basename = process.identity.basename.lowercased()
        let bundleIdentifier = process.identity.bundleIdentifier?.lowercased()
        let arguments = runtimeContext.arguments.map { $0.lowercased() }
        let combinedText = ([process.presentation.displayName, process.presentation.subtitle, process.identity.basename, process.identity.executablePath, bundleIdentifier, runtimeContext.commandLine]
            .compactMap { $0?.lowercased() })
            .joined(separator: " ")

        if isBrowserHelperLike(process: process, combinedText: combinedText) {
            return RuntimeClassification(
                kind: .browserHelper,
                confidence: .high,
                groupHints: ["browser", "helper"]
            )
        }

        if hasAppIdentity(process: process) {
            return RuntimeClassification(
                kind: .app,
                confidence: process.identity.bundleIdentifier == nil ? .high : .certain,
                groupHints: ["application"]
            )
        }

        if isJavaRuntime(executablePath: executablePath, basename: basename, arguments: arguments, combinedText: combinedText) {
            var hints = ["java"]
            if combinedText.contains("gradle") {
                hints.append("gradle")
            }
            if combinedText.contains("spring") {
                hints.append("spring")
            }
            return RuntimeClassification(kind: .java, confidence: .high, groupHints: hints)
        }

        if isNodeRuntime(executablePath: executablePath, basename: basename, arguments: arguments, combinedText: combinedText) {
            var hints = ["node"]
            if let wrapper = detectNodeWrapper(arguments: runtimeContext.arguments) {
                hints.append(wrapper.rawValue)
            }
            return RuntimeClassification(kind: .node, confidence: .high, groupHints: hints)
        }

        if isPythonRuntime(executablePath: executablePath, basename: basename, arguments: arguments) {
            return RuntimeClassification(kind: .python, confidence: .high, groupHints: ["python"])
        }

        if isSystemProcess(process: process, executablePath: executablePath, bundleIdentifier: bundleIdentifier) {
            return RuntimeClassification(kind: .system, confidence: .medium, groupHints: ["system"])
        }

        if !runtimeContext.arguments.isEmpty || runtimeContext.currentWorkingDirectory != nil || !process.identity.executablePath.isEmpty {
            return RuntimeClassification(kind: .genericCLI, confidence: .medium, groupHints: ["cli"])
        }

        return RuntimeClassification(kind: .unknown, confidence: .unknown, groupHints: [])
    }

    private func inferProjectRoot(
        for process: ProcessSnapshot,
        runtimeContext: RuntimeResolvedLaunchContext,
        with inferrer: ProjectRootInferrer
    ) -> ProjectRootInference? {
        var candidates: [ProjectRootCandidate] = []

        if let currentWorkingDirectory = runtimeContext.currentWorkingDirectory {
            candidates.append(ProjectRootCandidate(path: currentWorkingDirectory, source: .workingDirectory))
        }

        for candidate in runtimeArgumentCandidates(for: process, runtimeContext: runtimeContext) {
            candidates.append(candidate)
        }

        guard !candidates.isEmpty else {
            return nil
        }

        return inferrer.infer(from: candidates.uniqued(by: { "\($0.source.rawValue):\($0.path)" }))
    }

    private func runtimeArgumentCandidates(
        for process: ProcessSnapshot,
        runtimeContext: RuntimeResolvedLaunchContext
    ) -> [ProjectRootCandidate] {
        var candidates: [ProjectRootCandidate] = []
        let arguments = runtimeContext.arguments

        if let jarPath = javaJarPath(arguments: arguments) {
            candidates.append(ProjectRootCandidate(
                path: resolveRuntimePath(jarPath, currentWorkingDirectory: runtimeContext.currentWorkingDirectory),
                source: .jarPath
            ))
        }

        if let classPathArgument = javaClasspathArgument(arguments: arguments) {
            for path in classPathArgument.split(separator: ":").map(String.init) where looksLikePath(path) {
                candidates.append(ProjectRootCandidate(
                    path: resolveRuntimePath(path, currentWorkingDirectory: runtimeContext.currentWorkingDirectory),
                    source: .classPath
                ))
            }
        }

        if let scriptPath = directScriptPath(arguments: arguments) {
            candidates.append(ProjectRootCandidate(
                path: resolveRuntimePath(scriptPath, currentWorkingDirectory: runtimeContext.currentWorkingDirectory),
                source: .scriptPath
            ))
        }

        for path in commandArgumentPaths(arguments: arguments) {
            candidates.append(ProjectRootCandidate(
                path: resolveRuntimePath(path, currentWorkingDirectory: runtimeContext.currentWorkingDirectory),
                source: .commandArgument
            ))
        }

        if process.presentation.runtimeKind == .app || hasAppIdentity(process: process) {
            return candidates
        }

        return candidates
    }

    private func makeAppAnalysis(
        process: ProcessSnapshot,
        classification: RuntimeClassification
    ) -> RuntimeProcessAnalysis {
        let explanation = "No runtime-specific grouping was applied because this process is app-backed."
        return makeFallbackAnalysis(
            process: process,
            runtimeKind: .app,
            displayName: fallbackDisplayName(for: process),
            subtitle: process.presentation.subtitle,
            confidence: maxConfidence(process.presentation.namingConfidence, classification.confidence),
            projectName: process.presentation.projectName,
            groupHints: classification.groupHints,
            groupAnchor: singletonAnchor(for: process, explanation: explanation)
        )
    }

    private func makeBrowserHelperAnalysis(
        process: ProcessSnapshot,
        classification: RuntimeClassification
    ) -> RuntimeProcessAnalysis {
        makeFallbackAnalysis(
            process: process,
            runtimeKind: .browserHelper,
            displayName: fallbackDisplayName(for: process),
            subtitle: process.presentation.subtitle,
            confidence: maxConfidence(process.presentation.namingConfidence, classification.confidence),
            projectName: process.presentation.projectName,
            groupHints: classification.groupHints,
            groupAnchor: singletonAnchor(
                for: process,
                explanation: "Browser helpers stay singleton in runtime mode so they are not confused with Node workloads."
            )
        )
    }

    private func makeSystemAnalysis(
        process: ProcessSnapshot,
        classification: RuntimeClassification
    ) -> RuntimeProcessAnalysis {
        makeFallbackAnalysis(
            process: process,
            runtimeKind: .system,
            displayName: fallbackDisplayName(for: process),
            subtitle: process.presentation.subtitle,
            confidence: maxConfidence(process.presentation.namingConfidence, classification.confidence),
            projectName: process.presentation.projectName,
            groupHints: classification.groupHints,
            groupAnchor: singletonAnchor(
                for: process,
                explanation: "System processes stay singleton in runtime mode."
            )
        )
    }

    private func makeJavaAnalysis(
        process: ProcessSnapshot,
        runtimeContext: RuntimeResolvedLaunchContext,
        classification: RuntimeClassification,
        projectRoot: ProjectRootInference?
    ) -> RuntimeProcessAnalysis {
        var hints = classification.groupHints

        if isGradleDaemon(arguments: runtimeContext.arguments) {
            hints.append("daemon")
            return makeFallbackAnalysis(
                process: process,
                runtimeKind: .java,
                displayName: "Gradle Daemon",
                subtitle: projectRoot?.rootPath ?? process.presentation.subtitle,
                confidence: .high,
                projectName: projectRoot?.projectName,
                groupHints: hints,
                groupAnchor: projectRoot.map(projectRootAnchor) ?? RuntimeGroupAnchor(
                    kind: .task,
                    identifier: "gradle-daemon",
                    displayName: "Gradle Daemon",
                    explanation: "Grouped by the Gradle daemon runtime because no project-root anchor was available."
                )
            )
        }

        if let jarPath = javaJarPath(arguments: runtimeContext.arguments) {
            let resolvedJarPath = resolveRuntimePath(
                jarPath,
                currentWorkingDirectory: runtimeContext.currentWorkingDirectory
            )
            let jarName = URL(fileURLWithPath: resolvedJarPath).deletingPathExtension().lastPathComponent
            let displayName = projectRoot.map { humanizeIdentifier($0.projectName) } ?? humanizeIdentifier(jarName)
            let subtitle = projectRoot?.rootPath ?? resolvedJarPath
            let anchor = projectRoot.map(projectRootAnchor) ?? RuntimeGroupAnchor(
                kind: .javaJar,
                identifier: standardizedPath(resolvedJarPath),
                displayName: displayName,
                explanation: "Grouped by launched jar \(standardizedPath(resolvedJarPath))."
            )
            hints.append("jar")

            return makeFallbackAnalysis(
                process: process,
                runtimeKind: .java,
                displayName: displayName,
                subtitle: subtitle,
                confidence: projectRoot == nil ? .high : maxConfidence(.high, projectRoot?.confidence ?? .unknown),
                projectName: projectRoot?.projectName,
                groupHints: hints,
                groupAnchor: anchor
            )
        }

        let mainClass = javaMainClass(arguments: runtimeContext.arguments)
        let isSpring = hasSpringBootSignal(arguments: runtimeContext.arguments, projectRoot: projectRoot)
        if isSpring {
            hints.append("spring")
            let displayName = projectRoot.map { humanizeIdentifier($0.projectName) } ?? "Spring Boot"
            let subtitle = mainClass ?? projectRoot?.rootPath ?? process.presentation.subtitle
            let anchor = projectRoot.map(projectRootAnchor) ?? RuntimeGroupAnchor(
                kind: .task,
                identifier: "spring-boot:\(process.identity.stableKey)",
                displayName: displayName,
                explanation: "Spring Boot launch stayed singleton because no stable project root was available."
            )
            return makeFallbackAnalysis(
                process: process,
                runtimeKind: .java,
                displayName: displayName,
                subtitle: subtitle,
                confidence: .high,
                projectName: projectRoot?.projectName,
                groupHints: hints,
                groupAnchor: anchor
            )
        }

        if let mainClass {
            let mainClassLeaf = mainClass.split(separator: ".").last.map(String.init) ?? mainClass
            let displayName = projectRoot.map { humanizeIdentifier($0.projectName) } ?? humanizeIdentifier(mainClassLeaf)
            let anchor = projectRoot.map(projectRootAnchor) ?? RuntimeGroupAnchor(
                kind: .javaMainClass,
                identifier: mainClass,
                displayName: displayName,
                explanation: "Grouped by Java main class \(mainClass)."
            )
            hints.append("main-class")

            return makeFallbackAnalysis(
                process: process,
                runtimeKind: .java,
                displayName: displayName,
                subtitle: mainClass,
                confidence: projectRoot == nil ? .medium : maxConfidence(.medium, projectRoot?.confidence ?? .unknown),
                projectName: projectRoot?.projectName,
                groupHints: hints,
                groupAnchor: anchor
            )
        }

        if let projectRoot {
            return makeFallbackAnalysis(
                process: process,
                runtimeKind: .java,
                displayName: humanizeIdentifier(projectRoot.projectName),
                subtitle: projectRoot.rootPath,
                confidence: projectRoot.confidence,
                projectName: projectRoot.projectName,
                groupHints: hints,
                groupAnchor: projectRootAnchor(projectRoot)
            )
        }

        return makeFallbackAnalysis(
            process: process,
            runtimeKind: .java,
            displayName: "Java",
            subtitle: runtimeContext.commandLine ?? process.presentation.subtitle,
            confidence: .low,
            projectName: nil,
            groupHints: hints,
            groupAnchor: singletonAnchor(
                for: process,
                explanation: "No stable Java project or artifact anchor was available, so this runtime stays a singleton."
            )
        )
    }

    private func makeNodeAnalysis(
        process: ProcessSnapshot,
        runtimeContext: RuntimeResolvedLaunchContext,
        classification: RuntimeClassification,
        projectRoot: ProjectRootInference?
    ) -> RuntimeProcessAnalysis {
        var hints = classification.groupHints
        let wrapper = detectNodeWrapper(arguments: runtimeContext.arguments)
        let scriptPath = directScriptPath(arguments: runtimeContext.arguments).map {
            resolveRuntimePath($0, currentWorkingDirectory: runtimeContext.currentWorkingDirectory)
        }
        let projectDisplayName = projectRoot.map { humanizeIdentifier($0.projectName) }
        let projectAnchor = projectRoot.map(projectRootAnchor)

        if let wrapper {
            hints.append(wrapper.rawValue)
            let wrapperScriptName = nodeWrapperScriptName(wrapper: wrapper, arguments: runtimeContext.arguments)
            let displayName = wrapperDisplayName(
                wrapper: wrapper,
                scriptName: wrapperScriptName,
                projectDisplayName: projectDisplayName
            )
            let subtitle = projectRoot?.rootPath ?? scriptPath ?? runtimeContext.commandLine ?? process.presentation.subtitle
            return makeFallbackAnalysis(
                process: process,
                runtimeKind: .node,
                displayName: displayName,
                subtitle: subtitle,
                confidence: projectRoot == nil ? .high : maxConfidence(.high, projectRoot?.confidence ?? .unknown),
                projectName: projectRoot?.projectName,
                groupHints: hints,
                groupAnchor: projectAnchor ?? scriptPath.map {
                    RuntimeGroupAnchor(
                        kind: .scriptPath,
                        identifier: standardizedPath($0),
                        displayName: displayName,
                        explanation: "Grouped by Node script path \(standardizedPath($0))."
                    )
                } ?? singletonAnchor(
                    for: process,
                    explanation: "No stable Node project or script anchor was available, so this runtime stays a singleton."
                )
            )
        }

        if let scriptPath {
            let displayName = preferredScriptDisplayName(
                scriptPath: scriptPath,
                projectDisplayName: projectDisplayName
            )
            return makeFallbackAnalysis(
                process: process,
                runtimeKind: .node,
                displayName: displayName,
                subtitle: projectRoot?.rootPath ?? standardizedPath(scriptPath),
                confidence: projectRoot == nil ? .medium : maxConfidence(.medium, projectRoot?.confidence ?? .unknown),
                projectName: projectRoot?.projectName,
                groupHints: hints,
                groupAnchor: projectAnchor ?? RuntimeGroupAnchor(
                    kind: .scriptPath,
                    identifier: standardizedPath(scriptPath),
                    displayName: displayName,
                    explanation: "Grouped by Node script path \(standardizedPath(scriptPath))."
                )
            )
        }

        if let projectRoot {
            return makeFallbackAnalysis(
                process: process,
                runtimeKind: .node,
                displayName: humanizeIdentifier(projectRoot.projectName),
                subtitle: projectRoot.rootPath,
                confidence: projectRoot.confidence,
                projectName: projectRoot.projectName,
                groupHints: hints,
                groupAnchor: projectRootAnchor(projectRoot)
            )
        }

        return makeFallbackAnalysis(
            process: process,
            runtimeKind: .node,
            displayName: "Node",
            subtitle: runtimeContext.commandLine ?? process.presentation.subtitle,
            confidence: .low,
            projectName: nil,
            groupHints: hints,
            groupAnchor: singletonAnchor(
                for: process,
                explanation: "No stable Node project or script anchor was available, so this runtime stays a singleton."
            )
        )
    }

    private func makePythonAnalysis(
        process: ProcessSnapshot,
        runtimeContext: RuntimeResolvedLaunchContext,
        classification: RuntimeClassification,
        projectRoot: ProjectRootInference?
    ) -> RuntimeProcessAnalysis {
        let scriptPath = directScriptPath(arguments: runtimeContext.arguments).map {
            resolveRuntimePath($0, currentWorkingDirectory: runtimeContext.currentWorkingDirectory)
        }
        let displayName = scriptPath.map {
            preferredScriptDisplayName(
                scriptPath: $0,
                projectDisplayName: projectRoot.map { humanizeIdentifier($0.projectName) }
            )
        } ?? projectRoot.map { humanizeIdentifier($0.projectName) } ?? "Python"

        return makeFallbackAnalysis(
            process: process,
            runtimeKind: .python,
            displayName: displayName,
            subtitle: projectRoot?.rootPath ?? scriptPath ?? runtimeContext.commandLine ?? process.presentation.subtitle,
            confidence: projectRoot == nil ? .medium : maxConfidence(.medium, projectRoot?.confidence ?? .unknown),
            projectName: projectRoot?.projectName,
            groupHints: classification.groupHints,
            groupAnchor: projectRoot.map(projectRootAnchor) ?? scriptPath.map {
                RuntimeGroupAnchor(
                    kind: .scriptPath,
                    identifier: standardizedPath($0),
                    displayName: displayName,
                    explanation: "Grouped by Python script path \(standardizedPath($0))."
                )
            } ?? singletonAnchor(
                for: process,
                explanation: "No stable Python project or script anchor was available, so this runtime stays a singleton."
            )
        )
    }

    private func makeGenericCLIAnalysis(
        process: ProcessSnapshot,
        runtimeContext: RuntimeResolvedLaunchContext,
        classification: RuntimeClassification,
        projectRoot: ProjectRootInference?
    ) -> RuntimeProcessAnalysis {
        let scriptPath = directScriptPath(arguments: runtimeContext.arguments).map {
            resolveRuntimePath($0, currentWorkingDirectory: runtimeContext.currentWorkingDirectory)
        }
        let displayName = scriptPath.map {
            preferredScriptDisplayName(
                scriptPath: $0,
                projectDisplayName: projectRoot.map { humanizeIdentifier($0.projectName) }
            )
        } ?? projectRoot.map { humanizeIdentifier($0.projectName) } ?? humanizeIdentifier(process.identity.basename)

        return makeFallbackAnalysis(
            process: process,
            runtimeKind: .genericCLI,
            displayName: displayName,
            subtitle: projectRoot?.rootPath ?? scriptPath ?? runtimeContext.commandLine ?? process.presentation.subtitle,
            confidence: projectRoot == nil ? classification.confidence : maxConfidence(classification.confidence, projectRoot?.confidence ?? .unknown),
            projectName: projectRoot?.projectName,
            groupHints: classification.groupHints,
            groupAnchor: projectRoot.map(projectRootAnchor) ?? scriptPath.map {
                RuntimeGroupAnchor(
                    kind: .scriptPath,
                    identifier: standardizedPath($0),
                    displayName: displayName,
                    explanation: "Grouped by script path \(standardizedPath($0))."
                )
            } ?? singletonAnchor(
                for: process,
                explanation: "No trustworthy runtime project or script anchor was found, so this CLI stays a singleton."
            )
        )
    }

    private func makeFallbackAnalysis(
        process: ProcessSnapshot,
        runtimeKind: RuntimeKind,
        displayName: String,
        subtitle: String?,
        confidence: NamingConfidence,
        projectName: String?,
        groupHints: [String],
        groupAnchor: RuntimeGroupAnchor
    ) -> RuntimeProcessAnalysis {
        RuntimeProcessAnalysis(
            stableKey: process.identity.stableKey,
            runtimeKind: runtimeKind,
            displayName: displayName,
            subtitle: subtitle,
            namingConfidence: confidence,
            projectName: projectName,
            groupHints: Array(Set(groupHints)).sorted(),
            groupAnchor: groupAnchor
        )
    }

    private func projectRootAnchor(_ projectRoot: ProjectRootInference) -> RuntimeGroupAnchor {
        RuntimeGroupAnchor(
            kind: .projectRoot,
            identifier: standardizedPath(projectRoot.rootPath),
            displayName: humanizeIdentifier(projectRoot.projectName),
            explanation: projectRoot.explanation
        )
    }

    private func singletonAnchor(for process: ProcessSnapshot, explanation: String) -> RuntimeGroupAnchor {
        RuntimeGroupAnchor(
            kind: .singleton,
            identifier: process.identity.stableKey,
            displayName: fallbackDisplayName(for: process),
            explanation: explanation
        )
    }

    private func fallbackDisplayName(for process: ProcessSnapshot) -> String {
        let candidate = process.presentation.displayName.trimmingCharacters(in: .whitespacesAndNewlines)
        if !candidate.isEmpty {
            return candidate
        }
        return humanizeIdentifier(process.identity.basename)
    }

    private func hasAppIdentity(process: ProcessSnapshot) -> Bool {
        process.identity.bundleIdentifier != nil
            || canonicalAppBundlePath(in: process.identity.executablePath) != nil
            || canonicalAppBundlePath(in: process.presentation.subtitle) != nil
    }

    private func isBrowserHelperLike(process: ProcessSnapshot, combinedText: String) -> Bool {
        guard hasAppIdentity(process: process) else {
            return false
        }
        let browserTokens = ["chrome", "chromium", "firefox", "safari", "arc", "brave", "edge"]
        let helperTokens = ["helper", "renderer", "gpu", "utility", "plugin", "broker", "crashpad"]
        return browserTokens.contains { combinedText.contains($0) }
            && helperTokens.contains { combinedText.contains($0) }
    }

    private func isJavaRuntime(
        executablePath: String,
        basename: String,
        arguments: [String],
        combinedText: String
    ) -> Bool {
        if basename == "java" || basename == "javaw" || basename == "gradle" || basename == "gradlew" {
            return true
        }
        if executablePath.hasSuffix("/java") || executablePath.hasSuffix("/javaw") {
            return true
        }
        if arguments.contains("-jar") || arguments.contains("-cp") || arguments.contains("-classpath") {
            return true
        }
        return combinedText.contains("org.gradle.launcher.daemon")
            || combinedText.contains("gradledaemon")
            || combinedText.contains("spring.boot")
            || combinedText.contains("org.springframework.boot")
    }

    private func isNodeRuntime(
        executablePath: String,
        basename: String,
        arguments: [String],
        combinedText: String
    ) -> Bool {
        let directExecutables = Set([
            "node",
            "nodejs",
            "npm",
            "npx",
            "pnpm",
            "yarn",
            "tsx",
            "ts-node",
            "nodemon",
            "vite",
            "next"
        ])
        if directExecutables.contains(basename) || executablePath.hasSuffix("/node") || executablePath.hasSuffix("/nodejs") {
            return true
        }
        if detectNodeWrapper(arguments: arguments) != nil {
            return true
        }
        return combinedText.contains("npm-cli.js")
            || combinedText.contains("pnpm")
            || combinedText.contains("yarn")
            || combinedText.contains("tsx")
            || combinedText.contains("ts-node")
            || combinedText.contains("nodemon")
            || combinedText.contains("vite")
            || combinedText.contains("next")
    }

    private func isPythonRuntime(
        executablePath: String,
        basename: String,
        arguments: [String]
    ) -> Bool {
        if basename.hasPrefix("python")
            || basename == "pip"
            || basename == "pip3"
            || basename == "poetry"
            || basename == "uv" {
            return true
        }
        if executablePath.contains("/python") || executablePath.hasSuffix("/pip") {
            return true
        }
        return arguments.contains { argument in
            let lowercased = argument.lowercased()
            return lowercased.hasSuffix(".py") || lowercased == "-m"
        }
    }

    private func isSystemProcess(
        process: ProcessSnapshot,
        executablePath: String,
        bundleIdentifier: String?
    ) -> Bool {
        if process.identity.uid == 0 {
            return true
        }
        if let bundleIdentifier, bundleIdentifier.hasPrefix("com.apple.") {
            return executablePath.hasPrefix("/system/")
                || executablePath.hasPrefix("/usr/libexec/")
                || executablePath.hasPrefix("/sbin/")
        }
        return executablePath.hasPrefix("/system/library/")
            || executablePath.hasPrefix("/usr/libexec/")
            || executablePath.hasPrefix("/sbin/")
    }
}

public struct RuntimeGroupingStrategy: GroupingStrategy, Sendable {
    private let relationshipResolver: ProcessRelationshipResolver
    private let metricsAggregator: ProcessMetricsAggregator

    public init(
        relationshipResolver: ProcessRelationshipResolver = ProcessRelationshipResolver(),
        metricsAggregator: ProcessMetricsAggregator = ProcessMetricsAggregator()
    ) {
        self.relationshipResolver = relationshipResolver
        self.metricsAggregator = metricsAggregator
    }

    public func groups(for processes: [ProcessSnapshot]) -> [GroupSnapshot] {
        let analysesByStableKey = Dictionary(
            uniqueKeysWithValues: processes.map { process in
                (
                    process.identity.stableKey,
                    RuntimeProcessAnalysis(
                        stableKey: process.identity.stableKey,
                        runtimeKind: process.presentation.runtimeKind,
                        displayName: process.presentation.displayName,
                        subtitle: process.presentation.subtitle,
                        namingConfidence: process.presentation.namingConfidence,
                        projectName: process.presentation.projectName,
                        groupHints: process.presentation.groupHints,
                        groupAnchor: RuntimeGroupAnchor(
                            kind: .singleton,
                            identifier: process.identity.stableKey,
                            displayName: process.presentation.displayName,
                            explanation: "No runtime grouping facts were available, so this process stays a singleton."
                        )
                    )
                )
            }
        )
        return groups(for: processes, analysesByStableKey: analysesByStableKey)
    }

    public func groups(
        for processes: [ProcessSnapshot],
        analysesByStableKey: [String: RuntimeProcessAnalysis]
    ) -> [GroupSnapshot] {
        let relatedProcesses = relationshipResolver.applying(to: processes)
        let groupedProcesses = Dictionary(grouping: relatedProcesses) { process in
            analysesByStableKey[process.identity.stableKey]?.groupAnchor ?? RuntimeGroupAnchor(
                kind: .singleton,
                identifier: process.identity.stableKey,
                displayName: process.presentation.displayName,
                explanation: "No runtime grouping facts were available, so this process stays a singleton."
            )
        }

        return groupedProcesses
            .map { anchor, members in
                let memberStableKeys = Set(members.map { $0.identity.stableKey })
                let representative = representativeProcess(
                    from: members,
                    memberStableKeys: memberStableKeys
                )
                let sortedMembers = members.sorted(by: compareProcesses)

                return GroupSnapshot(
                    groupId: anchor.groupID,
                    groupKind: .runtime,
                    displayName: anchor.displayName,
                    memberIdentities: sortedMembers.map(\.identity),
                    inclusiveMetrics: metricsAggregator.inclusiveMetrics(for: sortedMembers),
                    exclusiveMetrics: metricsAggregator.exclusiveMetrics(for: representative),
                    rootIdentity: representative?.identity,
                    explanation: anchor.explanation
                )
            }
            .sorted { $0.groupId < $1.groupId }
    }

    private func representativeProcess(
        from members: [ProcessSnapshot],
        memberStableKeys: Set<String>
    ) -> ProcessSnapshot? {
        members.min { lhs, rhs in
            representativeRank(for: lhs, memberStableKeys: memberStableKeys)
                < representativeRank(for: rhs, memberStableKeys: memberStableKeys)
        }
    }

    private func representativeRank(
        for process: ProcessSnapshot,
        memberStableKeys: Set<String>
    ) -> (Int, Int, String, String) {
        let parentInGroup = process.parent.map { memberStableKeys.contains($0.stableKey) } ?? false
        let rootRank = parentInGroup ? 1 : 0
        let genericRank = process.presentation.runtimeKind == .genericCLI ? 1 : 0
        return (
            rootRank,
            genericRank,
            process.presentation.displayName.lowercased(),
            process.identity.stableKey
        )
    }

    private func compareProcesses(_ lhs: ProcessSnapshot, _ rhs: ProcessSnapshot) -> Bool {
        let nameComparison = lhs.presentation.displayName.localizedCaseInsensitiveCompare(rhs.presentation.displayName)
        if nameComparison != .orderedSame {
            return nameComparison == .orderedAscending
        }
        return lhs.identity.stableKey < rhs.identity.stableKey
    }
}

private struct RuntimeResolvedLaunchContext {
    var commandLine: String?
    var arguments: [String]
    var currentWorkingDirectory: String?

    init(launchContext: ProcessLaunchContext?, parser: ShellCommandLineParser) {
        if case let .available(commandLine)? = launchContext?.commandLine {
            self.commandLine = commandLine
            self.arguments = parser.parse(commandLine)
        } else {
            self.commandLine = nil
            self.arguments = []
        }

        if case let .available(currentWorkingDirectory)? = launchContext?.currentWorkingDirectory {
            self.currentWorkingDirectory = standardizedPath(currentWorkingDirectory)
        } else {
            self.currentWorkingDirectory = nil
        }
    }
}

private enum NodeWrapper: String {
    case npm
    case pnpm
    case yarn
    case tsx
    case tsNode = "ts-node"
    case nodemon
    case vite
    case next
}

private func detectNodeWrapper(arguments: [String]) -> NodeWrapper? {
    for argument in arguments.map({ $0.lowercased() }) {
        if argument.contains("npm-cli.js") || argument == "npm" {
            return .npm
        }
        if argument.contains("pnpm") {
            return .pnpm
        }
        if argument.contains("yarn") {
            return .yarn
        }
        if argument.contains("tsx") {
            return .tsx
        }
        if argument.contains("ts-node") {
            return .tsNode
        }
        if argument.contains("nodemon") {
            return .nodemon
        }
        if argument == "vite" || argument.hasSuffix("/vite") {
            return .vite
        }
        if argument == "next" || argument.hasSuffix("/next") {
            return .next
        }
    }
    return nil
}

private func nodeWrapperScriptName(wrapper: NodeWrapper, arguments: [String]) -> String? {
    let lowercasedArguments = arguments.map { $0.lowercased() }

    switch wrapper {
    case .npm:
        if let runIndex = lowercasedArguments.firstIndex(of: "run"), lowercasedArguments.indices.contains(runIndex + 1) {
            return arguments[runIndex + 1]
        }
    case .pnpm, .yarn:
        let flagsWithValues = Set(["--dir", "--prefix", "-c", "-C"])
        var shouldSkipNextValue = false

        for index in arguments.indices.dropFirst() {
            let token = lowercasedArguments[index]
            if shouldSkipNextValue {
                shouldSkipNextValue = false
                continue
            }
            if flagsWithValues.contains(token) {
                shouldSkipNextValue = true
                continue
            }
            if token.hasPrefix("-") {
                continue
            }
            if token.contains(wrapper.rawValue) {
                continue
            }
            if isNodeRuntimeExecutableArgument(arguments[index]) {
                continue
            }
            if token.hasSuffix(".cjs") || token.hasSuffix(".mjs") || token.hasSuffix(".js") {
                continue
            }
            return arguments[index]
        }
    case .tsx, .tsNode, .nodemon, .vite, .next:
        break
    }

    return nil
}

private func wrapperDisplayName(
    wrapper: NodeWrapper,
    scriptName: String?,
    projectDisplayName: String?
) -> String {
    let wrapperName: String
    switch wrapper {
    case .npm:
        wrapperName = "NPM"
    case .pnpm:
        wrapperName = "PNPM"
    case .yarn:
        wrapperName = "Yarn"
    case .tsx:
        wrapperName = "TSX"
    case .tsNode:
        wrapperName = "ts-node"
    case .nodemon:
        wrapperName = "Nodemon"
    case .vite:
        wrapperName = "Vite"
    case .next:
        wrapperName = "Next"
    }

    if let scriptName, !scriptName.isEmpty {
        return "\(wrapperName) \(humanizeIdentifier(scriptName))"
    }
    if let projectDisplayName {
        return projectDisplayName
    }
    return wrapperName
}

private func preferredScriptDisplayName(
    scriptPath: String,
    projectDisplayName: String?
) -> String {
    let scriptName = URL(fileURLWithPath: scriptPath).deletingPathExtension().lastPathComponent
    let genericScriptNames = Set(["index", "main", "app", "server", "dev-server", "dev", "start"])
    if let projectDisplayName, genericScriptNames.contains(scriptName.lowercased()) {
        return projectDisplayName
    }
    return humanizeIdentifier(scriptName)
}

private func javaJarPath(arguments: [String]) -> String? {
    guard let jarIndex = arguments.firstIndex(of: "-jar"), arguments.indices.contains(jarIndex + 1) else {
        return nil
    }
    return arguments[jarIndex + 1].trimmingCharacters(in: .whitespacesAndNewlines)
}

private func javaClasspathArgument(arguments: [String]) -> String? {
    guard let classPathIndex = arguments.firstIndex(where: { $0 == "-cp" || $0 == "-classpath" }),
          arguments.indices.contains(classPathIndex + 1) else {
        return nil
    }
    return arguments[classPathIndex + 1]
}

private func javaMainClass(arguments: [String]) -> String? {
    var index = 1
    while index < arguments.count {
        let token = arguments[index]
        if token == "-cp" || token == "-classpath" || token == "-jar" || token == "--class-path" {
            index += 2
            continue
        }
        if token.hasPrefix("-D") || token.hasPrefix("-X") || token.hasPrefix("-agent") || token.hasPrefix("--add-") {
            index += 1
            continue
        }
        if token.hasPrefix("-") {
            index += 1
            continue
        }
        return token
    }
    return nil
}

private func isGradleDaemon(arguments: [String]) -> Bool {
    arguments.contains { argument in
        let lowercased = argument.lowercased()
        return lowercased.contains("org.gradle.launcher.daemon.bootstrap.gradledaemon")
            || lowercased.contains("gradledaemon")
    }
}

private func hasSpringBootSignal(arguments: [String], projectRoot: ProjectRootInference?) -> Bool {
    if projectRoot?.projectName.lowercased().contains("spring") == true {
        return true
    }

    return arguments.contains { argument in
        let lowercased = argument.lowercased()
        return lowercased.contains("spring.boot")
            || lowercased.contains("org.springframework.boot")
            || lowercased.contains("bootrun")
    }
}

private func directScriptPath(arguments: [String]) -> String? {
    let ignoredExtensions = Set([".js", ".mjs", ".cjs", ".ts", ".tsx", ".py", ".rb"])
    for argument in arguments.dropFirst() {
        if argument.hasPrefix("-") {
            continue
        }
        let trimmedArgument = argument.trimmingCharacters(in: .whitespacesAndNewlines)
        let lowercased = trimmedArgument.lowercased()
        if lowercased.contains("npm-cli.js")
            || lowercased.contains("pnpm")
            || lowercased.contains("yarn")
            || lowercased.contains("tsx")
            || lowercased.contains("ts-node")
            || lowercased.contains("nodemon")
            || lowercased == "run" {
            continue
        }
        if ignoredExtensions.contains(where: { lowercased.hasSuffix($0) }) {
            return trimmedArgument
        }
    }
    return nil
}

private func commandArgumentPaths(arguments: [String]) -> [String] {
    let pathLikeFlags = Set(["--dir", "--prefix", "-p"])
    var paths: [String] = []

    for (index, argument) in arguments.enumerated() {
        if pathLikeFlags.contains(argument), arguments.indices.contains(index + 1) {
            paths.append(arguments[index + 1].trimmingCharacters(in: .whitespacesAndNewlines))
            continue
        }
        if looksLikePath(argument) {
            paths.append(argument.trimmingCharacters(in: .whitespacesAndNewlines))
        }
    }

    return paths
}

private func looksLikePath(_ value: String) -> Bool {
    value.hasPrefix("/")
        || value.hasPrefix("./")
        || value.hasPrefix("../")
        || value.hasSuffix(".jar")
        || value.hasSuffix(".js")
        || value.hasSuffix(".mjs")
        || value.hasSuffix(".cjs")
        || value.hasSuffix(".ts")
        || value.hasSuffix(".tsx")
        || value.hasSuffix(".py")
        || value.hasSuffix(".rb")
}

private func projectRootInferenceRank(
    for inference: ProjectRootInference,
    candidateSource: ProjectRootCandidateSource
) -> (Int, Int, Int, Int, String) {
    let inferenceSourceScore: Int
    switch inference.source {
    case .packageJSON:
        inferenceSourceScore = 90
    case .gradleSettings:
        inferenceSourceScore = 85
    case .gradleBuildFile:
        inferenceSourceScore = 75
    case .workingDirectoryFallback:
        inferenceSourceScore = 65
    case .scriptPathAncestor:
        inferenceSourceScore = 55
    case .classpathAncestor:
        inferenceSourceScore = 50
    case .jarAncestor:
        inferenceSourceScore = 45
    case .commandArgumentAncestor:
        inferenceSourceScore = 40
    case .gitDirectory:
        inferenceSourceScore = 20
    }

    let candidateSourceScore: Int
    switch candidateSource {
    case .workingDirectory:
        candidateSourceScore = 40
    case .scriptPath:
        candidateSourceScore = 35
    case .classPath:
        candidateSourceScore = 30
    case .jarPath:
        candidateSourceScore = 25
    case .commandArgument:
        candidateSourceScore = 20
    }

    return (
        inferenceSourceScore,
        candidateSourceScore,
        Int((inference.confidence.value * 100).rounded()),
        URL(fileURLWithPath: inference.rootPath).pathComponents.count,
        inference.rootPath
    )
}

private func isNodeRuntimeExecutableArgument(_ value: String) -> Bool {
    let lowercased = value.lowercased()
    return lowercased == "node"
        || lowercased == "nodejs"
        || lowercased.hasSuffix("/node")
        || lowercased.hasSuffix("/nodejs")
}

private func resolveRuntimePath(_ value: String, currentWorkingDirectory: String?) -> String {
    let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !trimmed.isEmpty else {
        return ""
    }
    guard !trimmed.hasPrefix("/") else {
        return standardizedPath(trimmed)
    }
    guard let currentWorkingDirectory, !currentWorkingDirectory.isEmpty else {
        return trimmed
    }
    return standardizedPath(
        URL(fileURLWithPath: trimmed, relativeTo: URL(fileURLWithPath: currentWorkingDirectory)).path
    )
}

private func humanizeIdentifier(_ value: String) -> String {
    let trimmed = value
        .trimmingCharacters(in: .whitespacesAndNewlines)
        .replacingOccurrences(of: ".app", with: "")
        .replacingOccurrences(of: ".jar", with: "")

    guard !trimmed.isEmpty else {
        return "Unknown"
    }

    let pattern = "([a-z0-9])([A-Z])"
    let camelSplit = trimmed.replacingOccurrences(
        of: pattern,
        with: "$1 $2",
        options: .regularExpression
    )
    let separatorNormalized = camelSplit.replacingOccurrences(
        of: "[_\\-\\.]+",
        with: " ",
        options: .regularExpression
    )
    let knownTokens: [String: String] = [
        "api": "API",
        "cli": "CLI",
        "cpu": "CPU",
        "gpu": "GPU",
        "gradle": "Gradle",
        "java": "Java",
        "jar": "Jar",
        "main": "Main",
        "node": "Node",
        "npm": "NPM",
        "pnpm": "PNPM",
        "python": "Python",
        "repo": "Repo",
        "spring": "Spring",
        "tsx": "TSX",
        "ts": "TS",
        "ui": "UI",
        "vite": "Vite"
    ]

    return separatorNormalized
        .split(separator: " ")
        .map { component in
            let lowercased = component.lowercased()
            if let mapped = knownTokens[lowercased] {
                return mapped
            }
            return lowercased.prefix(1).uppercased() + lowercased.dropFirst()
        }
        .joined(separator: " ")
}

private func canonicalAppBundlePath(in candidate: String?) -> String? {
    guard let candidate, !candidate.isEmpty else {
        return nil
    }

    let components = URL(fileURLWithPath: candidate).standardized.pathComponents
    guard let appIndex = components.firstIndex(where: { $0.hasSuffix(".app") }) else {
        return nil
    }

    return NSString.path(withComponents: Array(components.prefix(appIndex + 1)))
}

private func maxConfidence(_ lhs: NamingConfidence, _ rhs: NamingConfidence) -> NamingConfidence {
    lhs.value >= rhs.value ? lhs : rhs
}

private func standardizedPath(_ value: String) -> String {
    let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !trimmed.isEmpty else {
        return ""
    }
    return URL(fileURLWithPath: trimmed).standardizedFileURL.path
}

public struct SystemMetrics: Codable, Hashable, Sendable {
    public var cpuLoadAverage: Double?
    public var memoryPressureState: String?
    public var thermalState: String?
    public var notes: [String]

    public init(
        cpuLoadAverage: Double? = nil,
        memoryPressureState: String? = nil,
        thermalState: String? = nil,
        notes: [String] = []
    ) {
        self.cpuLoadAverage = cpuLoadAverage
        self.memoryPressureState = memoryPressureState
        self.thermalState = thermalState
        self.notes = notes
    }
}

public struct AppSnapshot: Codable, Hashable, Sendable {
    public var timestamp: Date
    public var processesByStableKey: [ProcessIdentity: ProcessSnapshot]
    public var groups: [GroupSnapshot]
    public var systemMetrics: SystemMetrics

    public init(
        timestamp: Date,
        processesByStableKey: [ProcessIdentity: ProcessSnapshot],
        groups: [GroupSnapshot] = [],
        systemMetrics: SystemMetrics = SystemMetrics()
    ) {
        self.timestamp = timestamp
        self.processesByStableKey = processesByStableKey
        self.groups = groups
        self.systemMetrics = systemMetrics
    }
}

public struct CPUSampleState: Codable, Hashable, Sendable {
    public var sampledAt: Date
    public var hostTotalTicks: UInt64
    public var cpuTimeByStableKey: [String: TimeInterval]

    public init(
        sampledAt: Date,
        hostTotalTicks: UInt64,
        cpuTimeByStableKey: [String: TimeInterval]
    ) {
        self.sampledAt = sampledAt
        self.hostTotalTicks = hostTotalTicks
        self.cpuTimeByStableKey = cpuTimeByStableKey
    }
}

public struct CPUSampleResult: Hashable, Sendable {
    public var processes: [ProcessSnapshot]
    public var nextState: CPUSampleState

    public init(processes: [ProcessSnapshot], nextState: CPUSampleState) {
        self.processes = processes
        self.nextState = nextState
    }
}

public struct ProcessCPUPercentCalculator: Sendable {
    public var activeProcessorCount: Int

    public init(activeProcessorCount: Int = ProcessInfo.processInfo.activeProcessorCount) {
        self.activeProcessorCount = max(activeProcessorCount, 1)
    }

    public func applying(
        to processes: [ProcessSnapshot],
        sampledAt: Date,
        hostTotalTicks: UInt64,
        previous: CPUSampleState?
    ) -> CPUSampleResult {
        let currentCPUTimeByStableKey = Dictionary(
            uniqueKeysWithValues: processes.compactMap { process in
                process.metrics.totalCPUTime.map { (process.identity.stableKey, $0) }
            }
        )

        let nextState = CPUSampleState(
            sampledAt: sampledAt,
            hostTotalTicks: hostTotalTicks,
            cpuTimeByStableKey: currentCPUTimeByStableKey
        )

        guard
            let previous,
            sampledAt > previous.sampledAt,
            hostTotalTicks > previous.hostTotalTicks
        else {
            return CPUSampleResult(
                processes: processes.map { $0.settingCPUPercent(nil) },
                nextState: nextState
            )
        }

        let interval = sampledAt.timeIntervalSince(previous.sampledAt)
        let maxCPUPercent = Double(activeProcessorCount) * 100.0

        let updatedProcesses = processes.map { process -> ProcessSnapshot in
            guard
                let currentTotal = process.metrics.totalCPUTime,
                let previousTotal = previous.cpuTimeByStableKey[process.identity.stableKey],
                currentTotal >= previousTotal
            else {
                return process.settingCPUPercent(nil)
            }

            let delta = currentTotal - previousTotal
            let rawPercent = (delta / interval) * 100.0
            let boundedPercent = min(max(rawPercent, 0.0), maxCPUPercent)
            return process.settingCPUPercent(boundedPercent)
        }

        return CPUSampleResult(processes: updatedProcesses, nextState: nextState)
    }
}

public struct SnapshotMetricDelta: Codable, Hashable, Sendable {
    public var stableKey: String
    public var previous: ProcessMetrics
    public var current: ProcessMetrics

    public init(stableKey: String, previous: ProcessMetrics, current: ProcessMetrics) {
        self.stableKey = stableKey
        self.previous = previous
        self.current = current
    }
}

public struct AppSnapshotDiff: Codable, Hashable, Sendable {
    public var added: [String]
    public var removed: [String]
    public var metricsChanged: [SnapshotMetricDelta]

    public init(
        added: [String] = [],
        removed: [String] = [],
        metricsChanged: [SnapshotMetricDelta] = []
    ) {
        self.added = added
        self.removed = removed
        self.metricsChanged = metricsChanged
    }
}

// MARK: - Watch List and Snapshot History (Phase 6)

public struct WatchList: Codable, Hashable, Sendable {
    public private(set) var watchedStableKeys: Set<String>

    public init(watchedStableKeys: Set<String> = []) {
        self.watchedStableKeys = watchedStableKeys
    }

    public mutating func watch(stableKey: String) {
        watchedStableKeys.insert(stableKey)
    }

    public mutating func unwatch(stableKey: String) {
        watchedStableKeys.remove(stableKey)
    }

    public func isWatched(stableKey: String) -> Bool {
        watchedStableKeys.contains(stableKey)
    }

    public mutating func reconcile(with snapshot: AppSnapshot) {
        let validKeys = Set(snapshot.sortedProcesses.map(\.identity.stableKey))
        watchedStableKeys.formIntersection(validKeys)
    }

    public var isEmpty: Bool {
        watchedStableKeys.isEmpty
    }
}

public struct SnapshotHistoryBuffer: Sendable {
    private var buffer: [AppSnapshot]
    private var head: Int
    private let capacity: Int
    public private(set) var count: Int

    public init(capacity: Int = 60) {
        self.capacity = max(capacity, 1)
        self.buffer = []
        self.buffer.reserveCapacity(self.capacity)
        self.head = 0
        self.count = 0
    }

    public mutating func push(_ snapshot: AppSnapshot) {
        if buffer.count < capacity {
            buffer.append(snapshot)
        } else {
            buffer[head] = snapshot
        }
        head = (head + 1) % capacity
        count = min(count + 1, capacity)
    }

    public var oldest: AppSnapshot? {
        guard count > 0 else { return nil }
        if buffer.count < capacity {
            return buffer.first
        }
        return buffer[head % capacity]
    }

    public var newest: AppSnapshot? {
        guard count > 0 else { return nil }
        let index = (head - 1 + capacity) % capacity
        return buffer[index]
    }

    public func diffFromOldest() -> AppSnapshotDiff? {
        guard let newest = newest, let oldest = oldest, count > 1 else {
            return nil
        }
        return newest.diff(from: oldest)
    }
}

extension AppSnapshotDiff {
    public var biggestFootprintGrowth: [SnapshotMetricDelta] {
        metricsChanged.sorted { lhs, rhs in
            let lhsDelta = (lhs.current.footprintBytes ?? 0) - (lhs.previous.footprintBytes ?? 0)
            let rhsDelta = (rhs.current.footprintBytes ?? 0) - (rhs.previous.footprintBytes ?? 0)
            return lhsDelta > rhsDelta
        }
    }

    public var biggestCPUGrowth: [SnapshotMetricDelta] {
        metricsChanged.sorted { lhs, rhs in
            let lhsDelta = (lhs.current.cpuPercent ?? 0) - (lhs.previous.cpuPercent ?? 0)
            let rhsDelta = (rhs.current.cpuPercent ?? 0) - (rhs.previous.cpuPercent ?? 0)
            return lhsDelta > rhsDelta
        }
    }
}

public struct ExportedProcessSnapshot: Codable, Hashable, Sendable {
    public var stableKey: String
    public var pid: Int32
    public var startTime: String
    public var parentStableKey: String?
    public var childStableKeys: [String]
    public var identity: ProcessIdentity
    public var metrics: ProcessMetrics
    public var presentation: ProcessPresentation
    public var tags: [String]

    public init(
        stableKey: String,
        pid: Int32,
        startTime: String,
        parentStableKey: String?,
        childStableKeys: [String],
        identity: ProcessIdentity,
        metrics: ProcessMetrics,
        presentation: ProcessPresentation,
        tags: [String]
    ) {
        self.stableKey = stableKey
        self.pid = pid
        self.startTime = startTime
        self.parentStableKey = parentStableKey
        self.childStableKeys = childStableKeys
        self.identity = identity
        self.metrics = metrics
        self.presentation = presentation
        self.tags = tags
    }
}

public struct ExportedGroupSnapshot: Codable, Hashable, Sendable {
    public var groupId: String
    public var groupKind: GroupKind
    public var displayName: String
    public var memberStableKeys: [String]
    public var inclusiveMetrics: ProcessMetrics
    public var exclusiveMetrics: ProcessMetrics?
    public var rootStableKey: String?
    public var explanation: String?

    public init(
        groupId: String,
        groupKind: GroupKind,
        displayName: String,
        memberStableKeys: [String],
        inclusiveMetrics: ProcessMetrics,
        exclusiveMetrics: ProcessMetrics?,
        rootStableKey: String?,
        explanation: String?
    ) {
        self.groupId = groupId
        self.groupKind = groupKind
        self.displayName = displayName
        self.memberStableKeys = memberStableKeys
        self.inclusiveMetrics = inclusiveMetrics
        self.exclusiveMetrics = exclusiveMetrics
        self.rootStableKey = rootStableKey
        self.explanation = explanation
    }
}

public struct ExportedParentTreeNode: Codable, Hashable, Sendable {
    public var nodeId: String
    public var stableKey: String
    public var displayName: String
    public var disposition: ParentTreeNodeDisposition
    public var memberStableKeys: [String]
    public var inclusiveMetrics: ProcessMetrics
    public var exclusiveMetrics: ProcessMetrics?
    public var children: [ExportedParentTreeNode]

    public init(
        nodeId: String,
        stableKey: String,
        displayName: String,
        disposition: ParentTreeNodeDisposition,
        memberStableKeys: [String],
        inclusiveMetrics: ProcessMetrics,
        exclusiveMetrics: ProcessMetrics?,
        children: [ExportedParentTreeNode]
    ) {
        self.nodeId = nodeId
        self.stableKey = stableKey
        self.displayName = displayName
        self.disposition = disposition
        self.memberStableKeys = memberStableKeys
        self.inclusiveMetrics = inclusiveMetrics
        self.exclusiveMetrics = exclusiveMetrics
        self.children = children
    }
}

public struct ExportedAppSnapshot: Codable, Hashable, Sendable {
    public var timestamp: String
    public var processes: [ExportedProcessSnapshot]
    public var groups: [ExportedGroupSnapshot]
    public var systemMetrics: SystemMetrics

    public init(
        timestamp: String,
        processes: [ExportedProcessSnapshot],
        groups: [ExportedGroupSnapshot],
        systemMetrics: SystemMetrics
    ) {
        self.timestamp = timestamp
        self.processes = processes
        self.groups = groups
        self.systemMetrics = systemMetrics
    }
}

public struct DefaultSnapshotBuilder: SnapshotBuilder {
    public init() {}

    public func buildSnapshot(
        timestamp: Date,
        processes: [ProcessSnapshot],
        groups: [GroupSnapshot],
        systemMetrics: SystemMetrics
    ) -> AppSnapshot {
        let coalesced = coalesce(processes)
        return AppSnapshot(
            timestamp: timestamp,
            processesByStableKey: coalesced,
            groups: groups,
            systemMetrics: systemMetrics
        )
    }

    public func buildSnapshot(
        timestamp: Date,
        processes: [ProcessSnapshot],
        appMetadataByStableKey: [String: AppMetadataRecord],
        groups: [GroupSnapshot] = [],
        systemMetrics: SystemMetrics = SystemMetrics()
    ) -> AppSnapshot {
        let mergedProcesses = processes.map { process in
            process.merging(appMetadata: appMetadataByStableKey[process.identity.stableKey])
        }

        return buildSnapshot(
            timestamp: timestamp,
            processes: mergedProcesses,
            groups: groups,
            systemMetrics: systemMetrics
        )
    }

    private func coalesce(_ processes: [ProcessSnapshot]) -> [ProcessIdentity: ProcessSnapshot] {
        var byStableKey: [String: ProcessSnapshot] = [:]
        byStableKey.reserveCapacity(processes.count)

        for process in processes {
            byStableKey[process.identity.stableKey] = process
        }

        return Dictionary(uniqueKeysWithValues: byStableKey.values.map { ($0.identity, $0) })
    }
}

public enum SnapshotExportEncoder {
    public static func encode(snapshot: AppSnapshot, prettyPrinted: Bool = true) throws -> Data {
        let encoder = JSONEncoder()
        if prettyPrinted {
            encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        } else {
            encoder.outputFormatting = [.sortedKeys]
        }
        return try encoder.encode(snapshot.exported())
    }
}

public enum ParentTreeExportEncoder {
    public static func encode(forest: [ParentTreeNode], prettyPrinted: Bool = true) throws -> Data {
        let encoder = JSONEncoder()
        if prettyPrinted {
            encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        } else {
            encoder.outputFormatting = [.sortedKeys]
        }
        return try encoder.encode(forest.map(\.exported))
    }
}

public extension AppSnapshot {
    var sortedProcesses: [ProcessSnapshot] {
        processesByStableKey.values.sorted { lhs, rhs in
            lhs.identity.stableKey < rhs.identity.stableKey
        }
    }

    var applicationGroups: [GroupSnapshot] {
        groups
            .filter { $0.groupKind == .application }
            .sorted { $0.groupId < $1.groupId }
    }

    var runtimeGroups: [GroupSnapshot] {
        groups
            .filter { $0.groupKind == .runtime }
            .sorted { $0.groupId < $1.groupId }
    }

    func process(stableKey: String) -> ProcessSnapshot? {
        processesByStableKey.values.first { $0.identity.stableKey == stableKey }
    }

    func process(identity: ProcessIdentity) -> ProcessSnapshot? {
        processesByStableKey[identity]
    }

    func diff(from previous: AppSnapshot) -> AppSnapshotDiff {
        let currentByKey = Dictionary(uniqueKeysWithValues: sortedProcesses.map { ($0.identity.stableKey, $0) })
        let previousByKey = Dictionary(uniqueKeysWithValues: previous.sortedProcesses.map { ($0.identity.stableKey, $0) })

        let currentKeys = Set(currentByKey.keys)
        let previousKeys = Set(previousByKey.keys)

        let added = Array(currentKeys.subtracting(previousKeys)).sorted()
        let removed = Array(previousKeys.subtracting(currentKeys)).sorted()
        let shared = currentKeys.intersection(previousKeys).sorted()

        let metricsChanged = shared.compactMap { stableKey -> SnapshotMetricDelta? in
            guard
                let current = currentByKey[stableKey],
                let prior = previousByKey[stableKey],
                current.metrics != prior.metrics
            else {
                return nil
            }

            return SnapshotMetricDelta(
                stableKey: stableKey,
                previous: prior.metrics,
                current: current.metrics
            )
        }

        return AppSnapshotDiff(
            added: added,
            removed: removed,
            metricsChanged: metricsChanged
        )
    }

    func exported() -> ExportedAppSnapshot {
        ExportedAppSnapshot(
            timestamp: iso8601Timestamp(timestamp),
            processes: sortedProcesses.map { process in
                ExportedProcessSnapshot(
                    stableKey: process.identity.stableKey,
                    pid: process.identity.pid,
                    startTime: iso8601Timestamp(process.identity.startTime),
                    parentStableKey: process.parent?.stableKey,
                    childStableKeys: process.children.map(\.stableKey).sorted(),
                    identity: process.identity,
                    metrics: process.metrics,
                    presentation: process.presentation,
                    tags: process.tags.sorted()
                )
            },
            groups: groups.sorted { $0.groupId < $1.groupId }.map { group in
                ExportedGroupSnapshot(
                    groupId: group.groupId,
                    groupKind: group.groupKind,
                    displayName: group.displayName,
                    memberStableKeys: group.memberIdentities.map(\.stableKey).sorted(),
                    inclusiveMetrics: group.inclusiveMetrics,
                    exclusiveMetrics: group.exclusiveMetrics,
                    rootStableKey: group.rootIdentity?.stableKey,
                    explanation: group.explanation
                )
            },
            systemMetrics: systemMetrics
        )
    }
}

public extension ProcessMetrics {
    var totalCPUTime: TimeInterval? {
        guard let cpuUserTime, let cpuSystemTime else {
            return nil
        }
        return cpuUserTime + cpuSystemTime
    }

    func settingCPUPercent(_ cpuPercent: Double?) -> ProcessMetrics {
        ProcessMetrics(
            cpuPercent: cpuPercent,
            cpuUserTime: cpuUserTime,
            cpuSystemTime: cpuSystemTime,
            footprintBytes: footprintBytes,
            residentBytes: residentBytes,
            virtualBytes: virtualBytes,
            diskReadBytes: diskReadBytes,
            diskWriteBytes: diskWriteBytes,
            energyNanojoules: energyNanojoules,
            threadCount: threadCount,
            fdCount: fdCount
        )
    }
}

public extension GroupSnapshot {
    var memberStableKeys: [String] {
        memberIdentities.map(\.stableKey).sorted()
    }

    var groupingExplanation: String {
        if let explanation, !explanation.isEmpty {
            return explanation
        }

        if groupKind != .application {
            return "Grouped by \(groupKind.rawValue)."
        }

        if groupId.hasPrefix("application:bundle-id:") {
            let bundleIdentifier = groupId.replacingOccurrences(of: "application:bundle-id:", with: "")
            return "Grouped by shared bundle identifier \(bundleIdentifier)."
        }
        if groupId.hasPrefix("application:bundle-path:") {
            let bundlePath = groupId.replacingOccurrences(of: "application:bundle-path:", with: "")
            return "Grouped by shared app bundle path \(bundlePath)."
        }
        return "No shared application anchor was found, so this process stays a singleton."
    }
}

public extension ParentTreeNode {
    var exported: ExportedParentTreeNode {
        ExportedParentTreeNode(
            nodeId: nodeId,
            stableKey: process.identity.stableKey,
            displayName: process.presentation.displayName,
            disposition: disposition,
            memberStableKeys: memberStableKeys,
            inclusiveMetrics: inclusiveMetrics,
            exclusiveMetrics: exclusiveMetrics,
            children: children.map(\.exported)
        )
    }
}

public extension ProcessSnapshot {
    func settingCPUPercent(_ cpuPercent: Double?) -> ProcessSnapshot {
        ProcessSnapshot(
            identity: identity,
            metrics: metrics.settingCPUPercent(cpuPercent),
            presentation: presentation,
            parent: parent,
            children: children,
            tags: tags
        )
    }
}

public struct RuleMatch: Codable, Hashable, Sendable {
    public var ruleID: UUID
    public var ruleName: String
    public var stableKey: String
    public var displayName: String
    public var pid: Int32
    public var projectedFootprintBytes: Int64?
    public var reasons: [String]

    public init(
        ruleID: UUID,
        ruleName: String,
        stableKey: String,
        displayName: String,
        pid: Int32,
        projectedFootprintBytes: Int64?,
        reasons: [String]
    ) {
        self.ruleID = ruleID
        self.ruleName = ruleName
        self.stableKey = stableKey
        self.displayName = displayName
        self.pid = pid
        self.projectedFootprintBytes = projectedFootprintBytes
        self.reasons = reasons
    }
}

public struct RuleEvaluation: Codable, Hashable, Sendable {
    public var rule: KillRule
    public var trigger: RuleTriggerKind?
    public var matches: [RuleMatch]

    public init(rule: KillRule, trigger: RuleTriggerKind?, matches: [RuleMatch]) {
        self.rule = rule
        self.trigger = trigger
        self.matches = matches
    }
}

public enum ActionStepKind: String, Codable, Hashable, Sendable {
    case notify
    case quitApplication
    case forceQuitApplication
    case terminateProcess
    case killProcess
}

public struct ActionPlanStep: Codable, Hashable, Sendable {
    public var stableKey: String
    public var pid: Int32
    public var displayName: String
    public var bundleIdentifier: String?
    public var kind: ActionStepKind
    public var reason: String

    public init(
        stableKey: String,
        pid: Int32,
        displayName: String,
        bundleIdentifier: String?,
        kind: ActionStepKind,
        reason: String
    ) {
        self.stableKey = stableKey
        self.pid = pid
        self.displayName = displayName
        self.bundleIdentifier = bundleIdentifier
        self.kind = kind
        self.reason = reason
    }
}

public struct ActionPlan: Codable, Hashable, Sendable {
    public var requestedAction: RuleActionKind
    public var isDryRun: Bool
    public var requiresConfirmation: Bool
    public var steps: [ActionPlanStep]
    public var warnings: [String]
    public var blockedReasons: [String]

    public init(
        requestedAction: RuleActionKind,
        isDryRun: Bool,
        requiresConfirmation: Bool,
        steps: [ActionPlanStep],
        warnings: [String],
        blockedReasons: [String]
    ) {
        self.requestedAction = requestedAction
        self.isDryRun = isDryRun
        self.requiresConfirmation = requiresConfirmation
        self.steps = steps
        self.warnings = warnings
        self.blockedReasons = blockedReasons
    }

    public var isExecutable: Bool {
        blockedReasons.isEmpty && !steps.isEmpty
    }
}

public enum ActionExecutionStatus: String, Codable, Hashable, Sendable {
    case planned
    case executed
    case blocked
    case failed
    case skipped
}

public struct ActionStepOutcome: Codable, Hashable, Sendable {
    public var step: ActionPlanStep
    public var status: ActionExecutionStatus
    public var detail: String

    public init(step: ActionPlanStep, status: ActionExecutionStatus, detail: String) {
        self.step = step
        self.status = status
        self.detail = detail
    }
}

public struct ActionExecutionReport: Codable, Hashable, Sendable {
    public var plan: ActionPlan
    public var outcomes: [ActionStepOutcome]

    public init(plan: ActionPlan, outcomes: [ActionStepOutcome]) {
        self.plan = plan
        self.outcomes = outcomes
    }
}

public struct ActionAuditEntry: Codable, Hashable, Sendable {
    public var timestamp: Date
    public var source: String
    public var ruleID: UUID?
    public var ruleName: String?
    public var trigger: RuleTriggerKind?
    public var targetStableKey: String
    public var targetPID: Int32
    public var targetDisplayName: String
    public var requestedAction: RuleActionKind
    public var result: ActionExecutionStatus
    public var detail: String

    public init(
        timestamp: Date,
        source: String,
        ruleID: UUID?,
        ruleName: String?,
        trigger: RuleTriggerKind?,
        targetStableKey: String,
        targetPID: Int32,
        targetDisplayName: String,
        requestedAction: RuleActionKind,
        result: ActionExecutionStatus,
        detail: String
    ) {
        self.timestamp = timestamp
        self.source = source
        self.ruleID = ruleID
        self.ruleName = ruleName
        self.trigger = trigger
        self.targetStableKey = targetStableKey
        self.targetPID = targetPID
        self.targetDisplayName = targetDisplayName
        self.requestedAction = requestedAction
        self.result = result
        self.detail = detail
    }
}

public protocol RuleStore: Sendable {
    func loadRules() throws -> [KillRule]
    func saveRules(_ rules: [KillRule]) throws
}

public protocol AuditStore: Sendable {
    func loadEntries() throws -> [ActionAuditEntry]
    func append(_ entry: ActionAuditEntry) throws
}

public final class JSONRuleStore: RuleStore, @unchecked Sendable {
    private let lock = NSLock()
    private let url: URL

    public init(url: URL) {
        self.url = url
    }

    public func loadRules() throws -> [KillRule] {
        lock.lock()
        defer { lock.unlock() }

        guard FileManager.default.fileExists(atPath: url.path) else {
            return []
        }

        let data = try Data(contentsOf: url)
        return try JSONDecoder().decode([KillRule].self, from: data)
    }

    public func saveRules(_ rules: [KillRule]) throws {
        lock.lock()
        defer { lock.unlock() }

        try FileManager.default.createDirectory(
            at: url.deletingLastPathComponent(),
            withIntermediateDirectories: true
        )
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        let data = try encoder.encode(rules)
        try data.write(to: url, options: .atomic)
    }
}

public final class JSONAuditStore: AuditStore, @unchecked Sendable {
    private let lock = NSLock()
    private let url: URL

    public init(url: URL) {
        self.url = url
    }

    public func loadEntries() throws -> [ActionAuditEntry] {
        lock.lock()
        defer { lock.unlock() }

        guard FileManager.default.fileExists(atPath: url.path) else {
            return []
        }

        let data = try Data(contentsOf: url)
        return try JSONDecoder().decode([ActionAuditEntry].self, from: data)
    }

    public func append(_ entry: ActionAuditEntry) throws {
        lock.lock()
        defer { lock.unlock() }

        var entries: [ActionAuditEntry] = []
        if FileManager.default.fileExists(atPath: url.path) {
            let data = try Data(contentsOf: url)
            entries = try JSONDecoder().decode([ActionAuditEntry].self, from: data)
        }
        entries.append(entry)

        try FileManager.default.createDirectory(
            at: url.deletingLastPathComponent(),
            withIntermediateDirectories: true
        )
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        let data = try encoder.encode(entries)
        try data.write(to: url, options: .atomic)
    }
}

public struct RuleEngine: Sendable {
    public init() {}

    public func matches(for rule: KillRule, in snapshot: AppSnapshot) -> [RuleMatch] {
        guard rule.enabled else {
            return []
        }

        let processesByStableKey = Dictionary(
            uniqueKeysWithValues: snapshot.sortedProcesses.map { ($0.identity.stableKey, $0) }
        )

        return snapshot.sortedProcesses.compactMap { process in
            guard let reasons = matchReasons(for: rule.matcher, process: process, processesByStableKey: processesByStableKey) else {
                return nil
            }

            return RuleMatch(
                ruleID: rule.id,
                ruleName: rule.name,
                stableKey: process.identity.stableKey,
                displayName: process.presentation.displayName,
                pid: process.identity.pid,
                projectedFootprintBytes: process.metrics.footprintBytes,
                reasons: reasons
            )
        }
    }

    public func evaluate(
        rules: [KillRule],
        in snapshot: AppSnapshot,
        trigger: RuleTriggerKind? = nil
    ) -> [RuleEvaluation] {
        rules
            .filter { rule in
                guard rule.enabled else {
                    return false
                }
                guard let trigger else {
                    return true
                }
                return rule.trigger.kind == trigger
            }
            .map { rule in
                RuleEvaluation(
                    rule: rule,
                    trigger: trigger,
                    matches: matches(for: rule, in: snapshot)
                )
            }
    }

    private func matchReasons(
        for matcher: RuleMatcher,
        process: ProcessSnapshot,
        processesByStableKey: [String: ProcessSnapshot]
    ) -> [String]? {
        switch matcher {
        case let .exactName(value):
            let normalizedValue = value.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            guard !normalizedValue.isEmpty else {
                return nil
            }
            let displayName = process.presentation.displayName.lowercased()
            let rawName = process.identity.basename.lowercased()
            guard displayName == normalizedValue || rawName == normalizedValue else {
                return nil
            }
            return ["Name exactly matched \(value)."]
        case let .regexName(pattern):
            guard
                !pattern.isEmpty,
                let expression = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive])
            else {
                return nil
            }
            let range = NSRange(location: 0, length: process.presentation.displayName.utf16.count)
            guard expression.firstMatch(in: process.presentation.displayName, options: [], range: range) != nil else {
                return nil
            }
            return ["Name matched regex \(pattern)."]
        case let .bundleIdentifier(bundleIdentifier):
            guard
                let candidate = process.identity.bundleIdentifier,
                candidate.caseInsensitiveCompare(bundleIdentifier) == .orderedSame
            else {
                return nil
            }
            return ["Bundle identifier matched \(bundleIdentifier)."]
        case let .executablePathContains(fragment):
            let normalizedFragment = fragment.trimmingCharacters(in: .whitespacesAndNewlines)
            guard
                !normalizedFragment.isEmpty,
                process.identity.executablePath.localizedCaseInsensitiveContains(normalizedFragment)
            else {
                return nil
            }
            return ["Executable path contained \(fragment)."]
        case let .runtimeKind(runtimeKind):
            guard process.presentation.runtimeKind == runtimeKind else {
                return nil
            }
            return ["Runtime kind matched \(runtimeKind.rawValue)."]
        case let .minimumFootprintBytes(threshold):
            guard
                let footprintBytes = process.metrics.footprintBytes,
                footprintBytes >= threshold
            else {
                return nil
            }
            return ["Footprint \(footprintBytes) B met minimum threshold \(threshold) B."]
        case let .ancestorNameContains(fragment):
            let normalizedFragment = fragment.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            guard !normalizedFragment.isEmpty else {
                return nil
            }

            var currentParentStableKey = process.parent?.stableKey
            while let parentStableKey = currentParentStableKey {
                guard let parent = processesByStableKey[parentStableKey] else {
                    break
                }

                let displayName = parent.presentation.displayName.lowercased()
                let rawName = parent.identity.basename.lowercased()
                if displayName.contains(normalizedFragment) || rawName.contains(normalizedFragment) {
                    return ["Ancestor \(parent.presentation.displayName) matched \(fragment)."]
                }
                currentParentStableKey = parent.parent?.stableKey
            }

            return nil
        }
    }
}

public struct ActionPlanBuilder: Sendable {
    public init() {}

    public func planManualAction(
        action: RuleActionKind,
        targets: [ProcessSnapshot],
        snapshot: AppSnapshot,
        safeguards: RuleSafeguards = RuleSafeguards(
            confirmBeforeAction: true,
            dryRunOnly: false,
            requiresSelection: true,
            cooldownSeconds: 0,
            blockForegroundApp: true,
            hiddenOnly: false
        ),
        frontmostPID: Int32? = nil,
        frontmostBundleIdentifier: String? = nil,
        frontmostAppBundlePath: String? = nil,
        currentAppPID: Int32? = nil,
        hiddenPIDs: Set<Int32> = [],
        hiddenBundleIdentifiers: Set<String> = [],
        hiddenAppBundlePaths: Set<String> = []
    ) -> ActionPlan {
        buildPlan(
            requestedAction: action,
            targets: targets,
            snapshot: snapshot,
            safeguards: safeguards,
            frontmostPID: frontmostPID,
            frontmostBundleIdentifier: frontmostBundleIdentifier,
            frontmostAppBundlePath: frontmostAppBundlePath,
            currentAppPID: currentAppPID,
            hiddenPIDs: hiddenPIDs,
            hiddenBundleIdentifiers: hiddenBundleIdentifiers,
            hiddenAppBundlePaths: hiddenAppBundlePaths
        )
    }

    public func plan(
        rule: KillRule,
        matches: [RuleMatch],
        snapshot: AppSnapshot,
        frontmostPID: Int32? = nil,
        frontmostBundleIdentifier: String? = nil,
        frontmostAppBundlePath: String? = nil,
        currentAppPID: Int32? = nil,
        hiddenPIDs: Set<Int32> = [],
        hiddenBundleIdentifiers: Set<String> = [],
        hiddenAppBundlePaths: Set<String> = []
    ) -> ActionPlan {
        let targets = matches.compactMap { snapshot.process(stableKey: $0.stableKey) }
        return buildPlan(
            requestedAction: rule.action,
            targets: targets,
            snapshot: snapshot,
            safeguards: rule.safeguards,
            frontmostPID: frontmostPID,
            frontmostBundleIdentifier: frontmostBundleIdentifier,
            frontmostAppBundlePath: frontmostAppBundlePath,
            currentAppPID: currentAppPID,
            hiddenPIDs: hiddenPIDs,
            hiddenBundleIdentifiers: hiddenBundleIdentifiers,
            hiddenAppBundlePaths: hiddenAppBundlePaths
        )
    }

    private func buildPlan(
        requestedAction: RuleActionKind,
        targets: [ProcessSnapshot],
        snapshot: AppSnapshot,
        safeguards: RuleSafeguards,
        frontmostPID: Int32?,
        frontmostBundleIdentifier: String?,
        frontmostAppBundlePath: String?,
        currentAppPID: Int32?,
        hiddenPIDs: Set<Int32>,
        hiddenBundleIdentifiers: Set<String>,
        hiddenAppBundlePaths: Set<String>
    ) -> ActionPlan {
        guard !targets.isEmpty || !safeguards.requiresSelection else {
            return ActionPlan(
                requestedAction: requestedAction,
                isDryRun: safeguards.dryRunOnly,
                requiresConfirmation: safeguards.confirmBeforeAction,
                steps: [],
                warnings: [],
                blockedReasons: ["No eligible target is selected."]
            )
        }

        let uniqueTargets = Dictionary(
            uniqueKeysWithValues: targets.map { ($0.identity.stableKey, $0) }
        ).values.sorted { $0.identity.stableKey < $1.identity.stableKey }

        let orderedTargetsWithDepth: [(process: ProcessSnapshot, depth: Int)]
        if requestedAction == .killTree {
            orderedTargetsWithDepth = expandTargetsForTreeKill(uniqueTargets, snapshot: snapshot)
                .sorted { lhs, rhs in
                    if lhs.depth != rhs.depth {
                        return lhs.depth > rhs.depth
                    }
                    return lhs.process.identity.stableKey < rhs.process.identity.stableKey
                }
        } else {
            orderedTargetsWithDepth = uniqueTargets.map { ($0, 0) }
        }

        var steps: [ActionPlanStep] = []
        let warnings: [String] = []
        var blockedReasons: [String] = []

        for (process, depth) in orderedTargetsWithDepth {
            if let blockedReason = blockedReason(
                for: process,
                safeguards: safeguards,
                frontmostPID: frontmostPID,
                frontmostBundleIdentifier: frontmostBundleIdentifier,
                frontmostAppBundlePath: frontmostAppBundlePath,
                currentAppPID: currentAppPID,
                hiddenPIDs: hiddenPIDs,
                hiddenBundleIdentifiers: hiddenBundleIdentifiers,
                hiddenAppBundlePaths: hiddenAppBundlePaths
            ) {
                blockedReasons.append(blockedReason)
                continue
            }

            let stepKind = plannedStepKind(for: requestedAction, process: process)
            let reason: String
            switch requestedAction {
            case .notify:
                reason = "Rule matched \(process.presentation.displayName)."
            case .quit:
                reason = "Quit requested for \(process.presentation.displayName)."
            case .forceQuit:
                reason = "Force quit requested for \(process.presentation.displayName)."
            case .terminate:
                reason = "Terminate requested for PID \(process.identity.pid)."
            case .killTree:
                reason = depth == 0
                    ? "Kill-tree root for \(process.presentation.displayName)."
                    : "Kill-tree descendant at depth \(depth) for \(process.presentation.displayName)."
            }

            steps.append(
                ActionPlanStep(
                    stableKey: process.identity.stableKey,
                    pid: process.identity.pid,
                    displayName: process.presentation.displayName,
                    bundleIdentifier: process.identity.bundleIdentifier,
                    kind: stepKind,
                    reason: reason
                )
            )
        }

        if steps.isEmpty && blockedReasons.isEmpty {
            blockedReasons.append("No eligible steps were generated for the current selection.")
        }

        return ActionPlan(
            requestedAction: requestedAction,
            isDryRun: safeguards.dryRunOnly,
            requiresConfirmation: safeguards.confirmBeforeAction,
            steps: steps,
            warnings: warnings.uniquedSorted(),
            blockedReasons: blockedReasons.uniquedSorted()
        )
    }

    private func plannedStepKind(for action: RuleActionKind, process: ProcessSnapshot) -> ActionStepKind {
        switch action {
        case .notify:
            return .notify
        case .quit:
            return isAppBacked(process) ? .quitApplication : .terminateProcess
        case .forceQuit:
            return isAppBacked(process) ? .forceQuitApplication : .killProcess
        case .terminate:
            return .terminateProcess
        case .killTree:
            return .killProcess
        }
    }

    private func blockedReason(
        for process: ProcessSnapshot,
        safeguards: RuleSafeguards,
        frontmostPID: Int32?,
        frontmostBundleIdentifier: String?,
        frontmostAppBundlePath: String?,
        currentAppPID: Int32?,
        hiddenPIDs: Set<Int32>,
        hiddenBundleIdentifiers: Set<String>,
        hiddenAppBundlePaths: Set<String>
    ) -> String? {
        if process.identity.pid <= 1 {
            return "Blocked PID \(process.identity.pid) because it is a protected root process."
        }
        if process.identity.uid == 0 {
            return "Blocked \(process.presentation.displayName) because it is owned by root."
        }
        if let currentAppPID, process.identity.pid == currentAppPID {
            return "Blocked \(process.presentation.displayName) because it is the current Dev Monitor process."
        }
        if safeguards.hiddenOnly,
           !isHidden(
               process,
               hiddenPIDs: hiddenPIDs,
               hiddenBundleIdentifiers: hiddenBundleIdentifiers,
               hiddenAppBundlePaths: hiddenAppBundlePaths
           ) {
            return "Blocked \(process.presentation.displayName) because the hidden-only safeguard requires a hidden application target."
        }
        if safeguards.blockForegroundApp || safeguards.hiddenOnly,
           isFrontmost(
               process,
               frontmostPID: frontmostPID,
               frontmostBundleIdentifier: frontmostBundleIdentifier,
               frontmostAppBundlePath: frontmostAppBundlePath
           ) {
            return "Blocked \(process.presentation.displayName) because it is the frontmost application."
        }

        let protectedBundleIdentifiers = Set([
            "com.eli.devmonitor",
            "com.apple.finder",
            "com.apple.dock",
            "com.apple.loginwindow",
            "com.apple.systemuiserver"
        ])
        if let bundleIdentifier = process.identity.bundleIdentifier?.lowercased(),
           protectedBundleIdentifiers.contains(bundleIdentifier) {
            return "Blocked \(process.presentation.displayName) because \(bundleIdentifier) is on the internal denylist."
        }

        let protectedNames = Set([
            "finder",
            "dock",
            "loginwindow",
            "systemuiserver",
            "windowserver",
            "launchd",
            "dev monitor"
        ])
        if protectedNames.contains(process.presentation.displayName.lowercased())
            || protectedNames.contains(process.identity.basename.lowercased()) {
            return "Blocked \(process.presentation.displayName) because it is on the internal denylist."
        }

        return nil
    }

    private func isHidden(
        _ process: ProcessSnapshot,
        hiddenPIDs: Set<Int32>,
        hiddenBundleIdentifiers: Set<String>,
        hiddenAppBundlePaths: Set<String>
    ) -> Bool {
        if hiddenPIDs.contains(process.identity.pid) {
            return true
        }
        if let bundleIdentifier = process.identity.bundleIdentifier?.lowercased(),
           hiddenBundleIdentifiers.contains(bundleIdentifier) {
            return true
        }
        if hiddenAppBundlePaths.contains(where: { matchesApplicationFamily(process, bundleIdentifier: nil, appBundlePath: $0) }) {
            return true
        }
        return false
    }

    private func isFrontmost(
        _ process: ProcessSnapshot,
        frontmostPID: Int32?,
        frontmostBundleIdentifier: String?,
        frontmostAppBundlePath: String?
    ) -> Bool {
        if let frontmostPID, process.identity.pid == frontmostPID {
            return true
        }
        return matchesApplicationFamily(
            process,
            bundleIdentifier: frontmostBundleIdentifier,
            appBundlePath: frontmostAppBundlePath
        )
    }

    private func matchesApplicationFamily(
        _ process: ProcessSnapshot,
        bundleIdentifier: String?,
        appBundlePath: String?
    ) -> Bool {
        if let bundleIdentifier,
           let processBundleIdentifier = process.identity.bundleIdentifier,
           processBundleIdentifier.caseInsensitiveCompare(bundleIdentifier) == .orderedSame {
            return true
        }

        guard let appBundlePath else {
            return false
        }

        let normalizedBundlePath = appBundlePath.lowercased()
        let executablePath = process.identity.executablePath.lowercased()
        if executablePath == normalizedBundlePath || executablePath.hasPrefix(normalizedBundlePath + "/") {
            return true
        }

        if let processBundlePath = canonicalAppBundlePath(in: process.identity.executablePath),
           processBundlePath.caseInsensitiveCompare(appBundlePath) == .orderedSame {
            return true
        }

        return false
    }

    private func expandTargetsForTreeKill(
        _ targets: [ProcessSnapshot],
        snapshot: AppSnapshot
    ) -> [(process: ProcessSnapshot, depth: Int)] {
        let processesByStableKey = Dictionary(
            uniqueKeysWithValues: snapshot.sortedProcesses.map { ($0.identity.stableKey, $0) }
        )
        let childStableKeysByParentStableKey = Dictionary(grouping: snapshot.sortedProcesses) { process in
            process.parent?.stableKey ?? ""
        }.mapValues { $0.map { $0.identity.stableKey } }

        var ordered: [(process: ProcessSnapshot, depth: Int)] = []
        var visitedStableKeys: Set<String> = []

        func visit(_ process: ProcessSnapshot, depth: Int) {
            guard !visitedStableKeys.contains(process.identity.stableKey) else {
                return
            }
            visitedStableKeys.insert(process.identity.stableKey)
            ordered.append((process, depth))

            for childStableKey in childStableKeysByParentStableKey[process.identity.stableKey] ?? [] {
                guard let child = processesByStableKey[childStableKey] else {
                    continue
                }
                visit(child, depth: depth + 1)
            }
        }

        for process in targets {
            visit(process, depth: 0)
        }

        return ordered
    }

    private func isAppBacked(_ process: ProcessSnapshot) -> Bool {
        process.identity.bundleIdentifier != nil
            || canonicalAppBundlePath(in: process.identity.executablePath) != nil
    }
}

public final class MonitorActionService: @unchecked Sendable {
    public typealias DateProvider = @Sendable () -> Date

    private let executor: ActionExecutor
    private let auditStore: AuditStore?
    private let dateProvider: DateProvider

    public init(
        executor: ActionExecutor,
        auditStore: AuditStore? = nil,
        dateProvider: @escaping DateProvider = Date.init
    ) {
        self.executor = executor
        self.auditStore = auditStore
        self.dateProvider = dateProvider
    }

    public func execute(
        plan: ActionPlan,
        rule: KillRule? = nil,
        source: String = "manual",
        trigger: RuleTriggerKind? = nil,
        allowExecution: Bool = true
    ) -> ActionExecutionReport {
        guard plan.blockedReasons.isEmpty else {
            let outcomes = plan.steps.map { step in
                ActionStepOutcome(
                    step: step,
                    status: .blocked,
                    detail: plan.blockedReasons.joined(separator: " ")
                )
            }
            persistAuditEntries(for: outcomes, plan: plan, rule: rule, source: source, trigger: trigger)
            return ActionExecutionReport(plan: plan, outcomes: outcomes)
        }

        let cooldownWindow = max(rule?.safeguards.cooldownSeconds ?? 0, 0)
        let recentEntries = (try? auditStore?.loadEntries()) ?? []
        let now = dateProvider()

        let outcomes = plan.steps.map { step -> ActionStepOutcome in
            if cooldownWindow > 0,
               let recentEntry = recentEntries.last(where: {
                   $0.targetStableKey == step.stableKey
                       && $0.requestedAction == plan.requestedAction
                       && now.timeIntervalSince($0.timestamp) < cooldownWindow
               }) {
                return ActionStepOutcome(
                    step: step,
                    status: .skipped,
                    detail: "Skipped because cooldown is active until \(iso8601Timestamp(recentEntry.timestamp.addingTimeInterval(cooldownWindow)))."
                )
            }

            guard allowExecution, !plan.isDryRun else {
                return ActionStepOutcome(
                    step: step,
                    status: .planned,
                    detail: plan.isDryRun ? "Dry run only; execution skipped." : "Execution deferred."
                )
            }

            do {
                let detail = try executor.execute(step: step)
                return ActionStepOutcome(step: step, status: .executed, detail: detail)
            } catch {
                return ActionStepOutcome(
                    step: step,
                    status: .failed,
                    detail: error.localizedDescription
                )
            }
        }

        persistAuditEntries(for: outcomes, plan: plan, rule: rule, source: source, trigger: trigger)
        return ActionExecutionReport(plan: plan, outcomes: outcomes)
    }

    private func persistAuditEntries(
        for outcomes: [ActionStepOutcome],
        plan: ActionPlan,
        rule: KillRule?,
        source: String,
        trigger: RuleTriggerKind?
    ) {
        guard let auditStore else {
            return
        }

        for outcome in outcomes {
            let entry = ActionAuditEntry(
                timestamp: dateProvider(),
                source: source,
                ruleID: rule?.id,
                ruleName: rule?.name,
                trigger: trigger,
                targetStableKey: outcome.step.stableKey,
                targetPID: outcome.step.pid,
                targetDisplayName: outcome.step.displayName,
                requestedAction: plan.requestedAction,
                result: outcome.status,
                detail: outcome.detail
            )
            try? auditStore.append(entry)
        }
    }
}

public extension RuleActionKind {
    var title: String {
        switch self {
        case .notify:
            return "Notify"
        case .quit:
            return "Quit"
        case .forceQuit:
            return "Force Quit"
        case .terminate:
            return "Terminate"
        case .killTree:
            return "Kill Tree"
        }
    }
}

public extension RuleTriggerKind {
    var title: String {
        switch self {
        case .manual:
            return "Manual"
        case .thresholdExceeded:
            return "Threshold Exceeded"
        case .watchListMatch:
            return "Watch List Match"
        case .memoryPressureWarning:
            return "Memory Pressure Warning"
        case .memoryPressureCritical:
            return "Memory Pressure Critical"
        case .thermalSerious:
            return "Thermal Serious"
        case .thermalCritical:
            return "Thermal Critical"
        }
    }
}

public extension RuleMatcher {
    var title: String {
        switch self {
        case .exactName:
            return "Exact Name"
        case .regexName:
            return "Regex Name"
        case .bundleIdentifier:
            return "Bundle ID"
        case .executablePathContains:
            return "Executable Path Contains"
        case .runtimeKind:
            return "Runtime Kind"
        case .minimumFootprintBytes:
            return "Minimum Footprint"
        case .ancestorNameContains:
            return "Ancestor Name Contains"
        }
    }
}

public protocol ProcessSampler {
    func sampleProcesses() throws -> [ProcessSnapshot]
}

public protocol SnapshotBuilder {
    func buildSnapshot(
        timestamp: Date,
        processes: [ProcessSnapshot],
        groups: [GroupSnapshot],
        systemMetrics: SystemMetrics
    ) -> AppSnapshot
}

public protocol GroupingStrategy {
    func groups(for processes: [ProcessSnapshot]) -> [GroupSnapshot]
}

public protocol NamingStrategy {
    func presentation(for process: ProcessSnapshot) -> ProcessPresentation
}

public protocol ActionExecutor {
    func execute(step: ActionPlanStep) throws -> String
}

private func iso8601Timestamp(_ date: Date) -> String {
    let formatter = ISO8601DateFormatter()
    formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
    return formatter.string(from: date)
}

private enum ApplicationGroupAnchor: Hashable, Sendable {
    case bundleIdentifier(String)
    case bundlePath(String)
    case singleton(String)

    var groupID: String {
        switch self {
        case let .bundleIdentifier(bundleIdentifier):
            return "application:bundle-id:\(bundleIdentifier)"
        case let .bundlePath(bundlePath):
            return "application:bundle-path:\(bundlePath)"
        case let .singleton(stableKey):
            return "application:singleton:\(stableKey)"
        }
    }

    var displayName: String {
        switch self {
        case let .bundleIdentifier(bundleIdentifier):
            return bundleIdentifier
        case let .bundlePath(bundlePath):
            return URL(fileURLWithPath: bundlePath).deletingPathExtension().lastPathComponent
        case let .singleton(stableKey):
            return stableKey
        }
    }
}

// MARK: - Diagnostics Export

public struct DiagnosticsEnvironmentSummary: Codable, Sendable {
    public var macOSVersion: String
    public var processCount: Int
    public var thermalState: String
    public var memoryPressureState: String
    public var appUptime: TimeInterval

    public init(
        macOSVersion: String,
        processCount: Int,
        thermalState: String,
        memoryPressureState: String,
        appUptime: TimeInterval
    ) {
        self.macOSVersion = macOSVersion
        self.processCount = processCount
        self.thermalState = thermalState
        self.memoryPressureState = memoryPressureState
        self.appUptime = appUptime
    }
}

public enum DiagnosticsExporter {
    public static func export(
        snapshot: AppSnapshot,
        rules: [KillRule],
        auditEntries: [ActionAuditEntry],
        watchList: WatchList,
        diff: AppSnapshotDiff?,
        environment: DiagnosticsEnvironmentSummary,
        to directory: URL
    ) throws {
        let fm = FileManager.default
        try fm.createDirectory(at: directory, withIntermediateDirectories: true)

        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]

        try SnapshotExportEncoder.encode(snapshot: snapshot)
            .write(to: directory.appendingPathComponent("snapshot.json"), options: .atomic)

        try encoder.encode(rules)
            .write(to: directory.appendingPathComponent("rules.json"), options: .atomic)

        try encoder.encode(auditEntries)
            .write(to: directory.appendingPathComponent("audit-log.json"), options: .atomic)

        try encoder.encode(watchList)
            .write(to: directory.appendingPathComponent("watch-list.json"), options: .atomic)

        if let diff {
            try encoder.encode(ExportableSnapshotDiff(diff))
                .write(to: directory.appendingPathComponent("snapshot-diff.json"), options: .atomic)
        }

        try encoder.encode(environment)
            .write(to: directory.appendingPathComponent("environment.json"), options: .atomic)
    }
}

private struct ExportableSnapshotDiff: Codable {
    var addedCount: Int
    var removedCount: Int
    var metricsChangedCount: Int

    init(_ diff: AppSnapshotDiff) {
        addedCount = diff.added.count
        removedCount = diff.removed.count
        metricsChangedCount = diff.metricsChanged.count
    }
}

private extension Array where Element == String {
    func uniquedSorted() -> [String] {
        Array(Set(self)).sorted()
    }
}

private extension Array {
    func uniqued<Key: Hashable>(by keyPath: (Element) -> Key) -> [Element] {
        var seenKeys: Set<Key> = []
        return filter { element in
            seenKeys.insert(keyPath(element)).inserted
        }
    }
}
