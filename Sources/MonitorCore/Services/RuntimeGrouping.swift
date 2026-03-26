import Foundation

public struct RuntimeGroupingStrategy: GroupingStrategy, Sendable {
    private let relationshipResolver: ProcessRelationshipResolver
    private let metricsAggregator: ProcessMetricsAggregator

    public init(
        relationshipResolver: ProcessRelationshipResolver = ProcessRelationshipResolver(),
        metricsAggregator: ProcessMetricsAggregator = ProcessMetricsAggregator()
    ) {
        self.relationshipResolver = relationshipResolver
        self.metricsAggregator = metricsAggregator
    }

    public func groups(for processes: [ProcessSnapshot]) -> [GroupSnapshot] {
        let analysesByStableKey = Dictionary(
            uniqueKeysWithValues: processes.map { process in
                (
                    process.identity.stableKey,
                    RuntimeProcessAnalysis(
                        stableKey: process.identity.stableKey,
                        runtimeKind: process.presentation.runtimeKind,
                        displayName: process.presentation.displayName,
                        subtitle: process.presentation.subtitle,
                        namingConfidence: process.presentation.namingConfidence,
                        projectName: process.presentation.projectName,
                        groupHints: process.presentation.groupHints,
                        groupAnchor: RuntimeGroupAnchor(
                            kind: .singleton,
                            identifier: process.identity.stableKey,
                            displayName: process.presentation.displayName,
                            explanation: "No runtime grouping facts were available, so this process stays a singleton."
                        )
                    )
                )
            }
        )
        return groups(for: processes, analysesByStableKey: analysesByStableKey)
    }

    public func groups(
        for processes: [ProcessSnapshot],
        analysesByStableKey: [String: RuntimeProcessAnalysis]
    ) -> [GroupSnapshot] {
        let relatedProcesses = relationshipResolver.applying(to: processes)
        let groupedProcesses = Dictionary(grouping: relatedProcesses) { process in
            analysesByStableKey[process.identity.stableKey]?.groupAnchor ?? RuntimeGroupAnchor(
                kind: .singleton,
                identifier: process.identity.stableKey,
                displayName: process.presentation.displayName,
                explanation: "No runtime grouping facts were available, so this process stays a singleton."
            )
        }

        return groupedProcesses
            .map { anchor, members in
                let memberStableKeys = Set(members.map { $0.identity.stableKey })
                let representative = representativeProcess(
                    from: members,
                    memberStableKeys: memberStableKeys
                )
                let sortedMembers = members.sorted(by: compareProcesses)

                return GroupSnapshot(
                    groupId: anchor.groupID,
                    groupKind: .runtime,
                    displayName: anchor.displayName,
                    memberIdentities: sortedMembers.map(\.identity),
                    inclusiveMetrics: metricsAggregator.inclusiveMetrics(for: sortedMembers),
                    exclusiveMetrics: metricsAggregator.exclusiveMetrics(for: representative),
                    rootIdentity: representative?.identity,
                    explanation: anchor.explanation
                )
            }
            .sorted { $0.groupId < $1.groupId }
    }

    private func representativeProcess(
        from members: [ProcessSnapshot],
        memberStableKeys: Set<String>
    ) -> ProcessSnapshot? {
        members.min { lhs, rhs in
            representativeRank(for: lhs, memberStableKeys: memberStableKeys)
                < representativeRank(for: rhs, memberStableKeys: memberStableKeys)
        }
    }

    private func representativeRank(
        for process: ProcessSnapshot,
        memberStableKeys: Set<String>
    ) -> (Int, Int, String, String) {
        let parentInGroup = process.parent.map { memberStableKeys.contains($0.stableKey) } ?? false
        let rootRank = parentInGroup ? 1 : 0
        let genericRank = process.presentation.runtimeKind == .genericCLI ? 1 : 0
        return (
            rootRank,
            genericRank,
            process.presentation.displayName.lowercased(),
            process.identity.stableKey
        )
    }

    private func compareProcesses(_ lhs: ProcessSnapshot, _ rhs: ProcessSnapshot) -> Bool {
        let nameComparison = lhs.presentation.displayName.localizedCaseInsensitiveCompare(rhs.presentation.displayName)
        if nameComparison != .orderedSame {
            return nameComparison == .orderedAscending
        }
        return lhs.identity.stableKey < rhs.identity.stableKey
    }
}
