import AppKit
import MonitorCore

enum ProcessSortField: String, Equatable {
    case footprint
    case cpu
    case name
    case pid
    case age
}

struct ProcessSortState: Equatable {
    var field: ProcessSortField
    var ascending: Bool

    static let `default` = ProcessSortState(field: .cpu, ascending: false)
}

enum HeatLevel {
    case idle      // < 1% CPU
    case warm      // 1-25% CPU
    case hot       // 25-100% CPU
    case critical  // > 100% CPU

    init(cpuPercent: Double?) {
        guard let cpu = cpuPercent else { self = .idle; return }
        switch cpu {
        case ..<1: self = .idle
        case 1..<25: self = .warm
        case 25..<100: self = .hot
        default: self = .critical
        }
    }
}

struct ProcessFilterState: Equatable {
    var hideSystemProcesses: Bool = true
    var enabledRuntimeKinds: Set<RuntimeKind> = Set(RuntimeKind.allCases)
    var minimumCPUPercent: Double = 0
    var minimumFootprintMB: Int = 0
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
    var runtimeKind: RuntimeKind
    var isSystemProcess: Bool
    var childCount: Int
    var startTime: Date
    var parentDisplayName: String?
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
        runtimeKind = process.presentation.runtimeKind
        isSystemProcess = process.presentation.runtimeKind == .system
        childCount = process.children.count
        startTime = process.identity.startTime
        parentDisplayName = nil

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
