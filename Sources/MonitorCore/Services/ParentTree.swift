import Foundation

public enum ParentTreeNodeDisposition: String, Codable, Hashable, Sendable {
    case root
    case orphanRoot
    case child
}

public struct ParentTreeNode: Codable, Hashable, Sendable {
    public var nodeId: String
    public var process: ProcessSnapshot
    public var disposition: ParentTreeNodeDisposition
    public var memberStableKeys: [String]
    public var inclusiveMetrics: ProcessMetrics
    public var exclusiveMetrics: ProcessMetrics?
    public var children: [ParentTreeNode]

    public init(
        nodeId: String,
        process: ProcessSnapshot,
        disposition: ParentTreeNodeDisposition,
        memberStableKeys: [String],
        inclusiveMetrics: ProcessMetrics,
        exclusiveMetrics: ProcessMetrics?,
        children: [ParentTreeNode]
    ) {
        self.nodeId = nodeId
        self.process = process
        self.disposition = disposition
        self.memberStableKeys = memberStableKeys
        self.inclusiveMetrics = inclusiveMetrics
        self.exclusiveMetrics = exclusiveMetrics
        self.children = children
    }
}

public extension ParentTreeNode {
    var exported: ExportedParentTreeNode {
        ExportedParentTreeNode(
            nodeId: nodeId,
            stableKey: process.identity.stableKey,
            displayName: process.presentation.displayName,
            disposition: disposition,
            memberStableKeys: memberStableKeys,
            inclusiveMetrics: inclusiveMetrics,
            exclusiveMetrics: exclusiveMetrics,
            children: children.map(\.exported)
        )
    }
}

public struct ParentTreeBuilder: Sendable {
    private let relationshipResolver: ProcessRelationshipResolver
    private let metricsAggregator: ProcessMetricsAggregator

    public init(
        relationshipResolver: ProcessRelationshipResolver = ProcessRelationshipResolver(),
        metricsAggregator: ProcessMetricsAggregator = ProcessMetricsAggregator()
    ) {
        self.relationshipResolver = relationshipResolver
        self.metricsAggregator = metricsAggregator
    }

    public func buildForest(from processes: [ProcessSnapshot]) -> [ParentTreeNode] {
        let relatedProcesses = relationshipResolver.applying(to: processes)
        let processesByStableKey = Dictionary(uniqueKeysWithValues: relatedProcesses.map { ($0.identity.stableKey, $0) })
        let childrenByParentStableKey = Dictionary(grouping: relatedProcesses, by: { $0.parent?.stableKey })

        let rootProcesses = relatedProcesses.filter { process in
            process.parent == nil
        }

        return rootProcesses
            .map { process in
                buildNode(
                    process: process,
                    rootStableKey: process.identity.stableKey,
                    processesByStableKey: processesByStableKey,
                    childrenByParentStableKey: childrenByParentStableKey
                )
            }
            .sorted(by: compareNodes)
    }

    private func buildNode(
        process: ProcessSnapshot,
        rootStableKey: String,
        processesByStableKey: [String: ProcessSnapshot],
        childrenByParentStableKey: [String?: [ProcessSnapshot]]
    ) -> ParentTreeNode {
        let childNodes = (childrenByParentStableKey[process.identity.stableKey] ?? [])
            .map { child in
                buildNode(
                    process: child,
                    rootStableKey: rootStableKey,
                    processesByStableKey: processesByStableKey,
                    childrenByParentStableKey: childrenByParentStableKey
                )
            }
            .sorted(by: compareNodes)

        let disposition = disposition(for: process)
        let nodeId = makeNodeID(for: process, rootStableKey: rootStableKey, disposition: disposition)
        let memberStableKeys = ([process.identity.stableKey] + childNodes.flatMap(\.memberStableKeys)).uniquedSorted()
        let inclusiveMetrics = metricsAggregator.inclusiveMetrics(
            for: memberStableKeys.compactMap { processesByStableKey[$0] }
        )

        return ParentTreeNode(
            nodeId: nodeId,
            process: process,
            disposition: disposition,
            memberStableKeys: memberStableKeys,
            inclusiveMetrics: inclusiveMetrics,
            exclusiveMetrics: metricsAggregator.exclusiveMetrics(for: process),
            children: childNodes
        )
    }

    private func disposition(for process: ProcessSnapshot) -> ParentTreeNodeDisposition {
        guard process.parent == nil else {
            return .child
        }
        return process.identity.ppid <= 1 ? .root : .orphanRoot
    }

    private func makeNodeID(
        for process: ProcessSnapshot,
        rootStableKey: String,
        disposition: ParentTreeNodeDisposition
    ) -> String {
        switch disposition {
        case .root:
            return "parent-tree:root:\(process.identity.stableKey)"
        case .orphanRoot:
            return "parent-tree:orphan:\(process.identity.stableKey)"
        case .child:
            return "parent-tree:\(rootStableKey):\(process.identity.stableKey)"
        }
    }

    private func compareNodes(_ lhs: ParentTreeNode, _ rhs: ParentTreeNode) -> Bool {
        let leftFootprint = lhs.inclusiveMetrics.footprintBytes ?? Int64.min
        let rightFootprint = rhs.inclusiveMetrics.footprintBytes ?? Int64.min
        if leftFootprint != rightFootprint {
            return leftFootprint > rightFootprint
        }

        let nameComparison = lhs.process.presentation.displayName.localizedCaseInsensitiveCompare(rhs.process.presentation.displayName)
        if nameComparison != .orderedSame {
            return nameComparison == .orderedAscending
        }

        return lhs.process.identity.stableKey < rhs.process.identity.stableKey
    }
}

private extension Array where Element == String {
    func uniquedSorted() -> [String] {
        Array(Set(self)).sorted()
    }
}
