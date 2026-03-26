import Foundation

public enum RuleActionKind: String, Codable, Hashable, Sendable, CaseIterable {
    case notify
    case forceQuit
    case terminate
    case quit
    case killTree
}

public extension RuleActionKind {
    var title: String {
        switch self {
        case .notify:
            return "Notify"
        case .quit:
            return "Quit"
        case .forceQuit:
            return "Force Quit"
        case .terminate:
            return "Terminate"
        case .killTree:
            return "Kill Tree"
        }
    }
}

public enum RuleTriggerKind: String, Codable, Hashable, Sendable, CaseIterable {
    case manual
    case thresholdExceeded
    case watchListMatch
    case memoryPressureWarning
    case memoryPressureCritical
    case thermalSerious
    case thermalCritical
}

public extension RuleTriggerKind {
    var title: String {
        switch self {
        case .manual:
            return "Manual"
        case .thresholdExceeded:
            return "Threshold Exceeded"
        case .watchListMatch:
            return "Watch List Match"
        case .memoryPressureWarning:
            return "Memory Pressure Warning"
        case .memoryPressureCritical:
            return "Memory Pressure Critical"
        case .thermalSerious:
            return "Thermal Serious"
        case .thermalCritical:
            return "Thermal Critical"
        }
    }
}

public struct RuleSafeguards: Codable, Hashable, Sendable {
    public var confirmBeforeAction: Bool
    public var dryRunOnly: Bool
    public var requiresSelection: Bool
    public var cooldownSeconds: TimeInterval
    public var blockForegroundApp: Bool
    public var hiddenOnly: Bool

    public init(
        confirmBeforeAction: Bool = true,
        dryRunOnly: Bool = true,
        requiresSelection: Bool = true,
        cooldownSeconds: TimeInterval = 30,
        blockForegroundApp: Bool = true,
        hiddenOnly: Bool = false
    ) {
        self.confirmBeforeAction = confirmBeforeAction
        self.dryRunOnly = dryRunOnly
        self.requiresSelection = requiresSelection
        self.cooldownSeconds = cooldownSeconds
        self.blockForegroundApp = blockForegroundApp
        self.hiddenOnly = hiddenOnly
    }
}

public enum RuleMatcher: Codable, Hashable, Sendable {
    case exactName(String)
    case regexName(String)
    case executablePathContains(String)
    case bundleIdentifier(String)
    case runtimeKind(RuntimeKind)
    case minimumFootprintBytes(Int64)
    case ancestorNameContains(String)
}

public extension RuleMatcher {
    var title: String {
        switch self {
        case .exactName:
            return "Exact Name"
        case .regexName:
            return "Regex Name"
        case .bundleIdentifier:
            return "Bundle ID"
        case .executablePathContains:
            return "Executable Path Contains"
        case .runtimeKind:
            return "Runtime Kind"
        case .minimumFootprintBytes:
            return "Minimum Footprint"
        case .ancestorNameContains:
            return "Ancestor Name Contains"
        }
    }
}

public struct RuleTrigger: Codable, Hashable, Sendable {
    public var kind: RuleTriggerKind
    public var detail: String?

    public init(kind: RuleTriggerKind, detail: String? = nil) {
        self.kind = kind
        self.detail = detail
    }
}

public struct KillRule: Codable, Hashable, Sendable {
    public var id: UUID
    public var name: String
    public var enabled: Bool
    public var matcher: RuleMatcher
    public var action: RuleActionKind
    public var safeguards: RuleSafeguards
    public var trigger: RuleTrigger

    public init(
        id: UUID = UUID(),
        name: String = "New Rule",
        enabled: Bool = true,
        matcher: RuleMatcher,
        action: RuleActionKind,
        safeguards: RuleSafeguards = RuleSafeguards(),
        trigger: RuleTrigger = RuleTrigger(kind: .manual)
    ) {
        self.id = id
        self.name = name
        self.enabled = enabled
        self.matcher = matcher
        self.action = action
        self.safeguards = safeguards
        self.trigger = trigger
    }
}

public struct RuleMatch: Codable, Hashable, Sendable {
    public var ruleID: UUID
    public var ruleName: String
    public var stableKey: String
    public var displayName: String
    public var pid: Int32
    public var projectedFootprintBytes: Int64?
    public var reasons: [String]

    public init(
        ruleID: UUID,
        ruleName: String,
        stableKey: String,
        displayName: String,
        pid: Int32,
        projectedFootprintBytes: Int64?,
        reasons: [String]
    ) {
        self.ruleID = ruleID
        self.ruleName = ruleName
        self.stableKey = stableKey
        self.displayName = displayName
        self.pid = pid
        self.projectedFootprintBytes = projectedFootprintBytes
        self.reasons = reasons
    }
}

public struct RuleEvaluation: Codable, Hashable, Sendable {
    public var rule: KillRule
    public var trigger: RuleTriggerKind?
    public var matches: [RuleMatch]

    public init(rule: KillRule, trigger: RuleTriggerKind?, matches: [RuleMatch]) {
        self.rule = rule
        self.trigger = trigger
        self.matches = matches
    }
}
