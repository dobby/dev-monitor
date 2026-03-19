import Foundation
import MonitorCore

private func stringFromCStringBuffer<T>(_ value: T) -> String {
    var mutableValue = value
    return withUnsafePointer(to: &mutableValue) { pointer in
        pointer.withMemoryRebound(to: CChar.self, capacity: MemoryLayout<T>.size) { cStringPointer in
            String(cString: cStringPointer)
        }
    }
}

public enum BridgeProcessSampleStage: Int, Codable, Hashable, Sendable {
    case identity = 0
    case metrics = 1
}

public enum BridgeProcessSampleError: Int, Codable, Hashable, Sendable, Error {
    case none = 0
    case exited = 1
    case permissionDenied = 2
    case unsupported = 3
    case unavailable = 4
    case unknown = 5

    init(cError: MBProcessSampleError) {
        switch cError.rawValue {
        case MBProcessSampleErrorNone.rawValue:
            self = .none
        case MBProcessSampleErrorExited.rawValue:
            self = .exited
        case MBProcessSampleErrorPermissionDenied.rawValue:
            self = .permissionDenied
        case MBProcessSampleErrorUnsupported.rawValue:
            self = .unsupported
        case MBProcessSampleErrorUnavailable.rawValue:
            self = .unavailable
        default:
            self = .unknown
        }
    }
}

public struct BridgeProcessIdentity: Codable, Hashable, Sendable {
    public var pid: Int32
    public var ppid: Int32
    public var uid: UInt32
    public var pgid: Int32
    public var sessionId: Int32?
    public var startTVSec: UInt64
    public var startTVUsec: UInt32
    public var executablePath: String
    public var basename: String

    public init(
        pid: Int32,
        ppid: Int32,
        uid: UInt32,
        pgid: Int32,
        sessionId: Int32? = nil,
        startTVSec: UInt64,
        startTVUsec: UInt32,
        executablePath: String,
        basename: String
    ) {
        self.pid = pid
        self.ppid = ppid
        self.uid = uid
        self.pgid = pgid
        self.sessionId = sessionId
        self.startTVSec = startTVSec
        self.startTVUsec = startTVUsec
        self.executablePath = executablePath
        self.basename = basename
    }

    init(cIdentity: MBProcessIdentityRecord) {
        self.init(
            pid: cIdentity.pid,
            ppid: cIdentity.ppid,
            uid: cIdentity.uid,
            pgid: cIdentity.pgid,
            sessionId: cIdentity.has_session_id ? cIdentity.session_id : nil,
            startTVSec: cIdentity.start_tvsec,
            startTVUsec: cIdentity.start_tvusec,
            executablePath: stringFromCStringBuffer(cIdentity.executable_path),
            basename: stringFromCStringBuffer(cIdentity.basename)
        )
    }

    public var stableKey: String {
        "\(pid)-\(startTVSec)-\(startTVUsec)"
    }

    public var startTime: Date {
        Date(timeIntervalSince1970: Double(startTVSec) + Double(startTVUsec) / 1_000_000.0)
    }
}

public struct BridgeProcessMetrics: Codable, Hashable, Sendable {
    public var cpuUserNanoseconds: UInt64?
    public var cpuSystemNanoseconds: UInt64?
    public var footprintBytes: UInt64?
    public var residentBytes: UInt64?
    public var virtualBytes: UInt64?
    public var diskReadBytes: UInt64?
    public var diskWriteBytes: UInt64?
    public var energyNanojoules: UInt64?
    public var threadCount: UInt32?
    public var usedRUsage: Bool
    public var usedTaskInfoFallback: Bool

    public init(
        cpuUserNanoseconds: UInt64? = nil,
        cpuSystemNanoseconds: UInt64? = nil,
        footprintBytes: UInt64? = nil,
        residentBytes: UInt64? = nil,
        virtualBytes: UInt64? = nil,
        diskReadBytes: UInt64? = nil,
        diskWriteBytes: UInt64? = nil,
        energyNanojoules: UInt64? = nil,
        threadCount: UInt32? = nil,
        usedRUsage: Bool = false,
        usedTaskInfoFallback: Bool = false
    ) {
        self.cpuUserNanoseconds = cpuUserNanoseconds
        self.cpuSystemNanoseconds = cpuSystemNanoseconds
        self.footprintBytes = footprintBytes
        self.residentBytes = residentBytes
        self.virtualBytes = virtualBytes
        self.diskReadBytes = diskReadBytes
        self.diskWriteBytes = diskWriteBytes
        self.energyNanojoules = energyNanojoules
        self.threadCount = threadCount
        self.usedRUsage = usedRUsage
        self.usedTaskInfoFallback = usedTaskInfoFallback
    }

    init(cMetrics: MBProcessMetricsRecord) {
        self.init(
            cpuUserNanoseconds: cMetrics.has_cpu_user_nanoseconds ? cMetrics.cpu_user_nanoseconds : nil,
            cpuSystemNanoseconds: cMetrics.has_cpu_system_nanoseconds ? cMetrics.cpu_system_nanoseconds : nil,
            footprintBytes: cMetrics.has_footprint_bytes ? cMetrics.footprint_bytes : nil,
            residentBytes: cMetrics.has_resident_bytes ? cMetrics.resident_bytes : nil,
            virtualBytes: cMetrics.has_virtual_bytes ? cMetrics.virtual_bytes : nil,
            diskReadBytes: cMetrics.has_disk_read_bytes ? cMetrics.disk_read_bytes : nil,
            diskWriteBytes: cMetrics.has_disk_write_bytes ? cMetrics.disk_write_bytes : nil,
            energyNanojoules: cMetrics.has_energy_nj ? cMetrics.energy_nj : nil,
            threadCount: cMetrics.has_thread_count ? cMetrics.thread_count : nil,
            usedRUsage: cMetrics.used_rusage,
            usedTaskInfoFallback: cMetrics.used_taskinfo_fallback
        )
    }
}

public struct BridgeProcessSampleFailure: Codable, Hashable, Sendable {
    public var pid: Int32
    public var stage: BridgeProcessSampleStage
    public var error: BridgeProcessSampleError

    public init(pid: Int32, stage: BridgeProcessSampleStage, error: BridgeProcessSampleError) {
        self.pid = pid
        self.stage = stage
        self.error = error
    }
}

public struct BridgeProcessSample: Codable, Hashable, Sendable {
    public var identity: BridgeProcessIdentity
    public var metrics: BridgeProcessMetrics?
    public var failure: BridgeProcessSampleFailure?

    public init(identity: BridgeProcessIdentity, metrics: BridgeProcessMetrics? = nil, failure: BridgeProcessSampleFailure? = nil) {
        self.identity = identity
        self.metrics = metrics
        self.failure = failure
    }
}

public struct BridgeProcessInventory: Codable, Hashable, Sendable {
    public var sampledAt: Date
    public var requestedPIDCount: Int
    public var collectedPIDCount: Int
    public var droppedPIDCount: Int
    public var rows: [BridgeProcessSample]
    public var failures: [BridgeProcessSampleFailure]

    public init(
        sampledAt: Date,
        requestedPIDCount: Int,
        collectedPIDCount: Int,
        droppedPIDCount: Int,
        rows: [BridgeProcessSample],
        failures: [BridgeProcessSampleFailure]
    ) {
        self.sampledAt = sampledAt
        self.requestedPIDCount = requestedPIDCount
        self.collectedPIDCount = collectedPIDCount
        self.droppedPIDCount = droppedPIDCount
        self.rows = rows
        self.failures = failures
    }
}

public struct BridgeHostCPUCounters: Codable, Hashable, Sendable {
    public var userTicks: UInt64
    public var systemTicks: UInt64
    public var idleTicks: UInt64
    public var niceTicks: UInt64

    public init(userTicks: UInt64, systemTicks: UInt64, idleTicks: UInt64, niceTicks: UInt64) {
        self.userTicks = userTicks
        self.systemTicks = systemTicks
        self.idleTicks = idleTicks
        self.niceTicks = niceTicks
    }

    init(cCounters: MBHostCPUCounters) {
        self.init(
            userTicks: UInt64(cCounters.user_ticks),
            systemTicks: UInt64(cCounters.system_ticks),
            idleTicks: UInt64(cCounters.idle_ticks),
            niceTicks: UInt64(cCounters.nice_ticks)
        )
    }

    public var totalTicks: UInt64 {
        userTicks + systemTicks + idleTicks + niceTicks
    }
}

public extension ProcessIdentity {
    init(bridgeIdentity: BridgeProcessIdentity) {
        self.init(
            pid: bridgeIdentity.pid,
            startTime: bridgeIdentity.startTime,
            uid: bridgeIdentity.uid,
            ppid: bridgeIdentity.ppid,
            pgid: bridgeIdentity.pgid,
            sessionId: bridgeIdentity.sessionId ?? -1,
            executablePath: bridgeIdentity.executablePath,
            basename: bridgeIdentity.basename
        )
    }
}

public extension ProcessMetrics {
    init(bridgeMetrics: BridgeProcessMetrics?) {
        self.init(
            cpuPercent: nil,
            cpuUserTime: bridgeMetrics.flatMap { metrics in
                metrics.cpuUserNanoseconds.map { TimeInterval($0) / 1_000_000_000.0 }
            },
            cpuSystemTime: bridgeMetrics.flatMap { metrics in
                metrics.cpuSystemNanoseconds.map { TimeInterval($0) / 1_000_000_000.0 }
            },
            footprintBytes: bridgeMetrics.flatMap { metrics in
                metrics.footprintBytes.map { Int64(clamping: $0) }
            },
            residentBytes: bridgeMetrics.flatMap { metrics in
                metrics.residentBytes.map { Int64(clamping: $0) }
            },
            virtualBytes: bridgeMetrics.flatMap { metrics in
                metrics.virtualBytes.map { Int64(clamping: $0) }
            },
            diskReadBytes: bridgeMetrics.flatMap { metrics in
                metrics.diskReadBytes.map { Int64(clamping: $0) }
            },
            diskWriteBytes: bridgeMetrics.flatMap { metrics in
                metrics.diskWriteBytes.map { Int64(clamping: $0) }
            },
            energyNanojoules: bridgeMetrics.flatMap { metrics in
                metrics.energyNanojoules.map { Int64(clamping: $0) }
            },
            threadCount: bridgeMetrics.flatMap { metrics in
                metrics.threadCount.map { Int($0) }
            },
            fdCount: nil
        )
    }
}

public extension ProcessSnapshot {
    init(bridgeSample: BridgeProcessSample) {
        let identity = ProcessIdentity(bridgeIdentity: bridgeSample.identity)
        let metrics = ProcessMetrics(bridgeMetrics: bridgeSample.metrics)
        let presentation = ProcessPresentation(
            displayName: bridgeSample.identity.basename,
            subtitle: bridgeSample.identity.executablePath.isEmpty ? nil : bridgeSample.identity.executablePath,
            runtimeKind: .unknown,
            namingConfidence: bridgeSample.identity.executablePath.isEmpty ? .low : .medium,
            projectName: nil,
            iconToken: nil,
            groupHints: []
        )

        self.init(
            identity: identity,
            metrics: metrics,
            presentation: presentation,
            parent: nil,
            children: [],
            tags: bridgeSample.failure.map { ["bridge.\($0.stage)", "bridge.\($0.error)"] } ?? []
        )
    }
}
