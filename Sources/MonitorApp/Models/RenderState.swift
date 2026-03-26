import AppKit
import MonitorCore

struct ProcessListPresentationState: Equatable {
    var searchQuery = ""
    var sortState: ProcessSortState = .default

    var hasActiveSearchQuery: Bool {
        !normalizedQuery.isEmpty
    }

    func allFlatRows(from snapshot: AppSnapshot) -> [ProcessRowModel] {
        snapshot.sortedProcesses.map(ProcessRowModel.init).sorted(by: makeComparator(for: sortState))
    }

    func visibleFlatRows(from rows: [ProcessRowModel]) -> [ProcessRowModel] {
        let trimmedQuery = normalizedQuery
        guard !trimmedQuery.isEmpty else {
            return rows
        }
        return rows.filter { $0.searchIndex.contains(trimmedQuery) }
    }

    private var normalizedQuery: String {
        searchQuery.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
    }

    private func makeComparator(for sortState: ProcessSortState) -> (ProcessRowModel, ProcessRowModel) -> Bool {
        { lhs, rhs in
            let comparison: ComparisonResult

            switch sortState.field {
            case .footprint:
                comparison = compareOptional(lhs.footprintBytes, rhs.footprintBytes)
            case .cpu:
                comparison = compareOptional(lhs.cpuPercent, rhs.cpuPercent)
            case .name:
                comparison = lhs.displayName.localizedCaseInsensitiveCompare(rhs.displayName)
            case .pid:
                comparison = compareOptional(lhs.identity.pid, rhs.identity.pid)
            case .age:
                comparison = lhs.startTime.compare(rhs.startTime)
            }

            if comparison == .orderedSame {
                let secondaryName = lhs.displayName.localizedCaseInsensitiveCompare(rhs.displayName)
                if secondaryName != .orderedSame {
                    return secondaryName == .orderedAscending
                }
                return lhs.stableKey < rhs.stableKey
            }

            return sortState.ascending ? comparison == .orderedAscending : comparison == .orderedDescending
        }
    }

    private func compareOptional<T: Comparable>(_ lhs: T?, _ rhs: T?) -> ComparisonResult {
        switch (lhs, rhs) {
        case let (left?, right?):
            if left < right {
                return .orderedAscending
            }
            if left > right {
                return .orderedDescending
            }
            return .orderedSame
        case (nil, nil):
            return .orderedSame
        case (nil, _?):
            return .orderedAscending
        case (_?, nil):
            return .orderedDescending
        }
    }
}

struct RefreshPauseState {
    var isPaused = false
    private(set) var pendingOutput: LiveSnapshotOutput?

    var hasPendingOutput: Bool {
        pendingOutput != nil
    }

    mutating func receive(_ output: LiveSnapshotOutput) -> LiveSnapshotOutput? {
        guard isPaused else {
            return output
        }
        pendingOutput = output
        return nil
    }

    mutating func setPaused(_ paused: Bool) -> LiveSnapshotOutput? {
        isPaused = paused
        guard !paused else {
            return nil
        }

        let output = pendingOutput
        pendingOutput = nil
        return output
    }
}

struct ProcessListRenderState {
    var title: String
    var searchQuery: String
    var sortState: ProcessSortState
    var content: [ProcessRowModel]
    var visibleTargets: Set<SelectionTarget>
    var visibleSelectedTargets: Set<SelectionTarget>
    var totals: SelectionTotals
    var isPaused: Bool
    var hasPendingPausedUpdate: Bool
    var snapshotTimestamp: Date
    var sampledProcessCount: Int
    var statusMessage: String?
}
