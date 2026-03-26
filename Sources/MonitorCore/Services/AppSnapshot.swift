import Foundation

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

// MARK: - Watch List and Snapshot History (Phase 6)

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

private func iso8601Timestamp(_ date: Date) -> String {
    let formatter = ISO8601DateFormatter()
    formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
    return formatter.string(from: date)
}
