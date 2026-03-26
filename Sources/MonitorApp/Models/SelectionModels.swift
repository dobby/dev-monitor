import AppKit
import MonitorCore

struct SelectionState: Equatable {
    private(set) var selectedTargets: Set<SelectionTarget> = []

    mutating func applyVisibleSelection(_ selectedVisibleTargets: Set<SelectionTarget>, visibleTargets: Set<SelectionTarget>) {
        let hiddenSelection = selectedTargets.subtracting(visibleTargets)
        selectedTargets = hiddenSelection.union(selectedVisibleTargets)
    }

    mutating func replace(with targets: Set<SelectionTarget>) {
        selectedTargets = targets
    }

    mutating func reconcile(with snapshot: AppSnapshot) {
        let validProcessTargets = Set(snapshot.sortedProcesses.map { SelectionTarget.process($0.identity.stableKey) })
        selectedTargets.formIntersection(validProcessTargets)
    }

    func visibleSelection(in visibleTargets: Set<SelectionTarget>) -> Set<SelectionTarget> {
        selectedTargets.intersection(visibleTargets)
    }

    func hiddenSelectionCount(in visibleTargets: Set<SelectionTarget>) -> Int {
        selectedTargets.subtracting(visibleTargets).count
    }
}

enum SelectionTarget: Hashable {
    case process(String)
}

enum SelectionMetricDisplay: Equatable {
    case value(String)
    case partial(String)
    case unavailable

    var text: String {
        switch self {
        case let .value(value):
            return value
        case let .partial(value):
            return "\(value) Partial"
        case .unavailable:
            return "Unavailable"
        }
    }
}

struct SelectionTotals: Equatable {
    var selectedCount: Int
    var hiddenSelectionCount: Int
    var footprint: SelectionMetricDisplay
    var resident: SelectionMetricDisplay
    var cpu: SelectionMetricDisplay

    static let empty = SelectionTotals(
        selectedCount: 0,
        hiddenSelectionCount: 0,
        footprint: .unavailable,
        resident: .unavailable,
        cpu: .unavailable
    )
}

@MainActor
struct SelectionTotalsCalculator {
    private let metricsAggregator = ProcessMetricsAggregator()

    func totals(
        selectionState: SelectionState,
        snapshot: AppSnapshot,
        visibleTargets: Set<SelectionTarget>,
        memberStableKeysByTarget: [SelectionTarget: Set<String>]
    ) -> SelectionTotals {
        guard !selectionState.selectedTargets.isEmpty else {
            return .empty
        }

        let selectedMemberStableKeys = selectionState.selectedTargets.reduce(into: Set<String>()) { partialResult, target in
            partialResult.formUnion(memberStableKeysByTarget[target] ?? [])
        }
        let selectedProcesses = selectedMemberStableKeys.compactMap { snapshot.process(stableKey: $0) }
        guard !selectedProcesses.isEmpty else {
            return .empty
        }

        let aggregatedMetrics = metricsAggregator.inclusiveMetrics(for: selectedProcesses)

        return SelectionTotals(
            selectedCount: selectionState.selectedTargets.count,
            hiddenSelectionCount: selectionState.hiddenSelectionCount(in: visibleTargets),
            footprint: aggregateMetric(
                values: selectedProcesses.map(\.metrics.footprintBytes),
                total: aggregatedMetrics.footprintBytes,
                formatter: formatBytes
            ),
            resident: aggregateMetric(
                values: selectedProcesses.map(\.metrics.residentBytes),
                total: aggregatedMetrics.residentBytes,
                formatter: formatBytes
            ),
            cpu: aggregateMetric(
                values: selectedProcesses.map(\.metrics.cpuPercent),
                total: aggregatedMetrics.cpuPercent,
                formatter: formatCPU
            )
        )
    }

    private func aggregateMetric<T: BinaryInteger>(
        values: [T?],
        total: T?,
        formatter: (Int64) -> String
    ) -> SelectionMetricDisplay {
        let availableCount = values.compactMap { $0 }.count
        guard let total else {
            return .unavailable
        }
        return availableCount == values.count ? .value(formatter(Int64(total))) : .partial(formatter(Int64(total)))
    }

    private func aggregateMetric(
        values: [Double?],
        total: Double?,
        formatter: (Double) -> String
    ) -> SelectionMetricDisplay {
        let availableCount = values.compactMap { $0 }.count
        guard let total else {
            return .unavailable
        }
        return availableCount == values.count ? .value(formatter(total)) : .partial(formatter(total))
    }
}
