import Foundation

public enum GroupKind: String, Codable, Hashable, Sendable {
    case flat
    case parentTree
    case application
    case runtime
}

public enum LaunchContextUnavailableReason: String, Codable, Hashable, Sendable {
    case permissionDenied
    case exited
    case unsupported
    case unavailable
    case unknown
}

public enum ProcessLaunchContextField: Codable, Hashable, Sendable {
    case available(String)
    case unavailable(LaunchContextUnavailableReason)
}

public struct ProcessLaunchContext: Codable, Hashable, Sendable {
    public var commandLine: ProcessLaunchContextField
    public var currentWorkingDirectory: ProcessLaunchContextField

    public init(
        commandLine: ProcessLaunchContextField,
        currentWorkingDirectory: ProcessLaunchContextField
    ) {
        self.commandLine = commandLine
        self.currentWorkingDirectory = currentWorkingDirectory
    }
}

public protocol ProcessLaunchContextProvider: Sendable {
    func launchContext(for identity: ProcessIdentity) -> ProcessLaunchContext
}

public struct ProcessSnapshot: Codable, Hashable, Sendable {
    public var identity: ProcessIdentity
    public var metrics: ProcessMetrics
    public var presentation: ProcessPresentation
    public var parent: ProcessIdentity?
    public var children: [ProcessIdentity]
    public var tags: [String]

    public init(
        identity: ProcessIdentity,
        metrics: ProcessMetrics = ProcessMetrics(),
        presentation: ProcessPresentation,
        parent: ProcessIdentity? = nil,
        children: [ProcessIdentity] = [],
        tags: [String] = []
    ) {
        self.identity = identity
        self.metrics = metrics
        self.presentation = presentation
        self.parent = parent
        self.children = children
        self.tags = tags
    }
}

public extension ProcessSnapshot {
    func merging(appMetadata: AppMetadataRecord?) -> ProcessSnapshot {
        guard let appMetadata else {
            return self
        }

        var mergedIdentity = identity
        if mergedIdentity.bundleIdentifier == nil {
            mergedIdentity.bundleIdentifier = appMetadata.bundleIdentifier
        }

        var mergedPresentation = presentation
        if let localizedName = appMetadata.localizedName, !localizedName.isEmpty {
            mergedPresentation.displayName = localizedName
        }
        if mergedPresentation.projectName == nil, let bundleURL = appMetadata.bundleURL {
            mergedPresentation.projectName = bundleURL.deletingPathExtension().lastPathComponent
        }
        if mergedPresentation.iconToken == nil {
            mergedPresentation.iconToken = appMetadata.iconToken
        }

        if let executableURL = appMetadata.executableURL, presentation.subtitle == nil {
            mergedPresentation.subtitle = executableURL.path
        } else if let bundleURL = appMetadata.bundleURL, presentation.subtitle == nil {
            mergedPresentation.subtitle = bundleURL.path
        }

        return ProcessSnapshot(
            identity: mergedIdentity,
            metrics: metrics,
            presentation: mergedPresentation,
            parent: parent,
            children: children,
            tags: tags
        )
    }

    func settingCPUPercent(_ cpuPercent: Double?) -> ProcessSnapshot {
        ProcessSnapshot(
            identity: identity,
            metrics: metrics.settingCPUPercent(cpuPercent),
            presentation: presentation,
            parent: parent,
            children: children,
            tags: tags
        )
    }
}

public struct GroupSnapshot: Codable, Hashable, Sendable {
    public var groupId: String
    public var groupKind: GroupKind
    public var displayName: String
    public var memberIdentities: [ProcessIdentity]
    public var inclusiveMetrics: ProcessMetrics
    public var exclusiveMetrics: ProcessMetrics?
    public var rootIdentity: ProcessIdentity?
    public var explanation: String?

    public init(
        groupId: String,
        groupKind: GroupKind,
        displayName: String,
        memberIdentities: [ProcessIdentity],
        inclusiveMetrics: ProcessMetrics,
        exclusiveMetrics: ProcessMetrics? = nil,
        rootIdentity: ProcessIdentity? = nil,
        explanation: String? = nil
    ) {
        self.groupId = groupId
        self.groupKind = groupKind
        self.displayName = displayName
        self.memberIdentities = memberIdentities
        self.inclusiveMetrics = inclusiveMetrics
        self.exclusiveMetrics = exclusiveMetrics
        self.rootIdentity = rootIdentity
        self.explanation = explanation
    }
}

public extension GroupSnapshot {
    var memberStableKeys: [String] {
        memberIdentities.map(\.stableKey).sorted()
    }

    var groupingExplanation: String {
        if let explanation, !explanation.isEmpty {
            return explanation
        }

        if groupKind != .application {
            return "Grouped by \(groupKind.rawValue)."
        }

        if groupId.hasPrefix("application:bundle-id:") {
            let bundleIdentifier = groupId.replacingOccurrences(of: "application:bundle-id:", with: "")
            return "Grouped by shared bundle identifier \(bundleIdentifier)."
        }
        if groupId.hasPrefix("application:bundle-path:") {
            let bundlePath = groupId.replacingOccurrences(of: "application:bundle-path:", with: "")
            return "Grouped by shared app bundle path \(bundlePath)."
        }
        return "No shared application anchor was found, so this process stays a singleton."
    }
}
