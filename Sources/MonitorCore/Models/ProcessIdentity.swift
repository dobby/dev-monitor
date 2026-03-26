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
