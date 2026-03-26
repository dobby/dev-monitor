import Foundation

public struct ApplicationGroupingStrategy: GroupingStrategy, Sendable {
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
        let relatedProcesses = relationshipResolver.applying(to: processes)
        let processesByStableKey = Dictionary(uniqueKeysWithValues: relatedProcesses.map { ($0.identity.stableKey, $0) })
        let directAnchorByStableKey = Dictionary(uniqueKeysWithValues: relatedProcesses.compactMap { process in
            directAnchor(for: process).map { (process.identity.stableKey, $0) }
        })

        let anchorByStableKey = Dictionary(uniqueKeysWithValues: relatedProcesses.map { process in
            (
                process.identity.stableKey,
                resolvedAnchor(
                    for: process,
                    processesByStableKey: processesByStableKey,
                    directAnchorByStableKey: directAnchorByStableKey
                )
            )
        })

        return Dictionary(grouping: relatedProcesses, by: { anchorByStableKey[$0.identity.stableKey] ?? .singleton($0.identity.stableKey) })
            .map { anchor, members in
                let memberSet = Set(members.map(\.identity.stableKey))
                let representative = representativeProcess(
                    from: members,
                    memberStableKeys: memberSet,
                    directAnchorByStableKey: directAnchorByStableKey
                )
                let sortedMembers = members.sorted(by: compareProcesses)

                return GroupSnapshot(
                    groupId: anchor.groupID,
                    groupKind: .application,
                    displayName: representative?.presentation.displayName ?? anchor.displayName,
                    memberIdentities: sortedMembers.map(\.identity),
                    inclusiveMetrics: metricsAggregator.inclusiveMetrics(for: sortedMembers),
                    exclusiveMetrics: metricsAggregator.exclusiveMetrics(for: representative),
                    rootIdentity: representative?.identity
                )
            }
            .sorted { $0.groupId < $1.groupId }
    }

    private func directAnchor(for process: ProcessSnapshot) -> ApplicationGroupAnchor? {
        if let bundleIdentifier = process.identity.bundleIdentifier?.trimmingCharacters(in: .whitespacesAndNewlines),
           !bundleIdentifier.isEmpty {
            return .bundleIdentifier(bundleIdentifier)
        }

        if let bundlePath = canonicalAppBundlePath(for: process) {
            return .bundlePath(bundlePath)
        }

        return nil
    }

    private func resolvedAnchor(
        for process: ProcessSnapshot,
        processesByStableKey: [String: ProcessSnapshot],
        directAnchorByStableKey: [String: ApplicationGroupAnchor]
    ) -> ApplicationGroupAnchor {
        if let directAnchor = directAnchorByStableKey[process.identity.stableKey] {
            if case .bundleIdentifier = directAnchor {
                return directAnchor
            }

            if isHelperLike(process), let ancestorAnchor = ancestorAnchor(for: process, processesByStableKey: processesByStableKey, directAnchorByStableKey: directAnchorByStableKey) {
                return ancestorAnchor
            }

            return directAnchor
        }

        if isHelperLike(process), let ancestorAnchor = ancestorAnchor(for: process, processesByStableKey: processesByStableKey, directAnchorByStableKey: directAnchorByStableKey) {
            return ancestorAnchor
        }

        return .singleton(process.identity.stableKey)
    }

    private func ancestorAnchor(
        for process: ProcessSnapshot,
        processesByStableKey: [String: ProcessSnapshot],
        directAnchorByStableKey: [String: ApplicationGroupAnchor]
    ) -> ApplicationGroupAnchor? {
        var cursor = process.parent
        while let parentIdentity = cursor {
            if let anchor = directAnchorByStableKey[parentIdentity.stableKey] {
                return anchor
            }
            cursor = processesByStableKey[parentIdentity.stableKey]?.parent
        }
        return nil
    }

    private func canonicalAppBundlePath(for process: ProcessSnapshot) -> String? {
        appBundlePath(in: process.identity.executablePath)
            ?? appBundlePath(in: process.presentation.subtitle)
    }

    private func appBundlePath(in candidate: String?) -> String? {
        guard let candidate, !candidate.isEmpty else {
            return nil
        }

        let components = URL(fileURLWithPath: candidate).standardized.pathComponents
        guard let appIndex = components.firstIndex(where: { $0.hasSuffix(".app") }) else {
            return nil
        }

        return NSString.path(withComponents: Array(components.prefix(appIndex + 1)))
    }

    private func representativeProcess(
        from members: [ProcessSnapshot],
        memberStableKeys: Set<String>,
        directAnchorByStableKey: [String: ApplicationGroupAnchor]
    ) -> ProcessSnapshot? {
        members.min { lhs, rhs in
            representativeRank(
                for: lhs,
                memberStableKeys: memberStableKeys,
                directAnchorByStableKey: directAnchorByStableKey
            ) < representativeRank(
                for: rhs,
                memberStableKeys: memberStableKeys,
                directAnchorByStableKey: directAnchorByStableKey
            )
        }
    }

    private func representativeRank(
        for process: ProcessSnapshot,
        memberStableKeys: Set<String>,
        directAnchorByStableKey: [String: ApplicationGroupAnchor]
    ) -> (Int, Int, String, String) {
        let parentInGroup = process.parent.map { memberStableKeys.contains($0.stableKey) } ?? false
        let appRank = process.presentation.runtimeKind == .app ? 0 : 1
        let directRank = directAnchorByStableKey[process.identity.stableKey] == nil ? 1 : 0
        let rootRank = parentInGroup ? 1 : 0
        return (
            rootRank,
            appRank + directRank,
            process.presentation.displayName.lowercased(),
            process.identity.stableKey
        )
    }

    private func isHelperLike(_ process: ProcessSnapshot) -> Bool {
        if process.presentation.runtimeKind == .browserHelper {
            return true
        }

        let candidate = [
            process.presentation.displayName as String?,
            process.identity.basename as String?,
            process.presentation.subtitle
        ]
        .compactMap { $0?.lowercased() }
        .joined(separator: " ")

        return [
            "helper",
            "renderer",
            "gpu",
            "utility",
            "service",
            "plugin",
            "worker",
            "broker",
            "crashpad",
            "monitor"
        ].contains { candidate.contains($0) }
    }

    private func compareProcesses(_ lhs: ProcessSnapshot, _ rhs: ProcessSnapshot) -> Bool {
        let nameComparison = lhs.presentation.displayName.localizedCaseInsensitiveCompare(rhs.presentation.displayName)
        if nameComparison != .orderedSame {
            return nameComparison == .orderedAscending
        }
        return lhs.identity.stableKey < rhs.identity.stableKey
    }
}

private enum ApplicationGroupAnchor: Hashable, Sendable {
    case bundleIdentifier(String)
    case bundlePath(String)
    case singleton(String)

    var groupID: String {
        switch self {
        case let .bundleIdentifier(bundleIdentifier):
            return "application:bundle-id:\(bundleIdentifier)"
        case let .bundlePath(bundlePath):
            return "application:bundle-path:\(bundlePath)"
        case let .singleton(stableKey):
            return "application:singleton:\(stableKey)"
        }
    }

    var displayName: String {
        switch self {
        case let .bundleIdentifier(bundleIdentifier):
            return bundleIdentifier
        case let .bundlePath(bundlePath):
            return URL(fileURLWithPath: bundlePath).deletingPathExtension().lastPathComponent
        case let .singleton(stableKey):
            return stableKey
        }
    }
}
