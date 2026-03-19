import Foundation
import MonitorCore

public struct BridgeProcessSamplerError: Error, LocalizedError {
    public var reason: String

    public init(_ reason: String) {
        self.reason = reason
    }

    public var errorDescription: String? {
        reason
    }
}

public final class BridgeProcessSampler: ProcessSampler {
    public init() {}

    public func sampleInventory() throws -> BridgeProcessInventory {
        var count: Int = 0
        guard let pids = MBProcessCopyAllPIDs(&count) else {
            throw BridgeProcessSamplerError("Unable to enumerate process IDs.")
        }
        defer { MBProcessFreePIDList(pids) }

        let pidBuffer = UnsafeBufferPointer(start: pids, count: count)
        let requestedPIDs = pidBuffer.filter { $0 > 0 }
        var rows: [BridgeProcessSample] = []
        rows.reserveCapacity(requestedPIDs.count)
        var failures: [BridgeProcessSampleFailure] = []

        for pid in requestedPIDs {
            var cIdentity = MBProcessIdentityRecord()
            var identityError = MBProcessSampleError(rawValue: 0)
            guard MBProcessCopyIdentity(pid, &cIdentity, &identityError) else {
                failures.append(BridgeProcessSampleFailure(pid: pid, stage: .identity, error: BridgeProcessSampleError(cError: identityError)))
                continue
            }

            let identity = BridgeProcessIdentity(cIdentity: cIdentity)
            var cMetrics = MBProcessMetricsRecord()
            var metrics: BridgeProcessMetrics?
            var metricsError = MBProcessSampleError(rawValue: 0)
            if MBProcessCopyMetrics(pid, &cMetrics, &metricsError) {
                metrics = BridgeProcessMetrics(cMetrics: cMetrics)
            } else if metricsError.rawValue != 0 {
                failures.append(BridgeProcessSampleFailure(pid: pid, stage: .metrics, error: BridgeProcessSampleError(cError: metricsError)))
            }

            let failure = metrics == nil ? failures.last(where: { $0.pid == pid && $0.stage == .metrics }) : nil
            rows.append(BridgeProcessSample(identity: identity, metrics: metrics, failure: failure))
        }

        rows.sort { lhs, rhs in
            lhs.identity.stableKey < rhs.identity.stableKey
        }

        let collectedCount = rows.count
        let droppedCount = failures.filter { $0.stage == .identity }.count
        return BridgeProcessInventory(
            sampledAt: Date(),
            requestedPIDCount: requestedPIDs.count,
            collectedPIDCount: collectedCount,
            droppedPIDCount: droppedCount,
            rows: rows,
            failures: failures
        )
    }

    public func sampleProcesses() throws -> [ProcessSnapshot] {
        let inventory = try sampleInventory()
        return inventory.rows.map(ProcessSnapshot.init(bridgeSample:))
    }

    public func sampleHostCPUCounters() throws -> BridgeHostCPUCounters {
        var counters = MBHostCPUCounters(user_ticks: 0, system_ticks: 0, idle_ticks: 0, nice_ticks: 0)
        guard MBHostCopyCPUCounters(&counters) else {
            throw BridgeProcessSamplerError("Unable to sample host CPU counters.")
        }
        return BridgeHostCPUCounters(cCounters: counters)
    }
}
