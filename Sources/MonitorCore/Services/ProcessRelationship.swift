import Foundation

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
