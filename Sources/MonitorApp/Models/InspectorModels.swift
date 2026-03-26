import AppKit
import MonitorCore


enum InspectorContextState: Equatable {
    case value(String)
    case unavailable(String)
    case loading
}

enum BrowserSelectionDescriptor {
    case process(ProcessSnapshot)
}

struct InspectorTreeNode: Equatable {
    var stableKey: String
    var displayName: String
    var pid: Int32
    var runtimeKind: RuntimeKind
    var isSelected: Bool
    var children: [InspectorTreeNode]
}

struct InspectorModel: Equatable {
    var title: String
    var subtitle: String
    var actionsEnabled: Bool
    var memberSummary: String
    var inclusiveFootprint: String
    var inclusiveResident: String
    var inclusiveCPU: String
    var exclusiveFootprint: String
    var exclusiveResident: String
    var exclusiveCPU: String
    var representativeRoot: String
    var groupingExplanation: String
    var executablePath: String
    var bundleIdentifier: String
    var parentPID: String
    var launchTime: String
    var rawName: String
    var namingConfidence: String
    var commandLine: InspectorContextState
    var currentWorkingDirectory: InspectorContextState
    var copyPathValue: String?
    var copyCommandLineValue: String?
    var isWatched: Bool = false
    var watchToggleEnabled: Bool = false
    var diffSummary: DiffSummaryModel?
    var processTree: [InspectorTreeNode]?
}

struct DiffSummaryModel: Equatable {
    var addedCount: Int
    var removedCount: Int
    var topGrowth: [(name: String, delta: String)]
    var historySpan: String

    static func == (lhs: DiffSummaryModel, rhs: DiffSummaryModel) -> Bool {
        lhs.addedCount == rhs.addedCount
            && lhs.removedCount == rhs.removedCount
            && lhs.historySpan == rhs.historySpan
            && lhs.topGrowth.count == rhs.topGrowth.count
            && zip(lhs.topGrowth, rhs.topGrowth).allSatisfy { $0.name == $1.name && $0.delta == $1.delta }
    }
}
