import Foundation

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
