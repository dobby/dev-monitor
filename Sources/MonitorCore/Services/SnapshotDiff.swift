import Foundation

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

public extension AppSnapshotDiff {
    var biggestFootprintGrowth: [SnapshotMetricDelta] {
        metricsChanged.sorted { lhs, rhs in
            let lhsDelta = (lhs.current.footprintBytes ?? 0) - (lhs.previous.footprintBytes ?? 0)
            let rhsDelta = (rhs.current.footprintBytes ?? 0) - (rhs.previous.footprintBytes ?? 0)
            return lhsDelta > rhsDelta
        }
    }

    var biggestCPUGrowth: [SnapshotMetricDelta] {
        metricsChanged.sorted { lhs, rhs in
            let lhsDelta = (lhs.current.cpuPercent ?? 0) - (lhs.previous.cpuPercent ?? 0)
            let rhsDelta = (rhs.current.cpuPercent ?? 0) - (rhs.previous.cpuPercent ?? 0)
            return lhsDelta > rhsDelta
        }
    }
}
