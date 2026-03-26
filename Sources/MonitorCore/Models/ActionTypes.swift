import Foundation

public enum ActionStepKind: String, Codable, Hashable, Sendable {
    case notify
    case quitApplication
    case forceQuitApplication
    case terminateProcess
    case killProcess
}

public struct ActionPlanStep: Codable, Hashable, Sendable {
    public var stableKey: String
    public var pid: Int32
    public var displayName: String
    public var bundleIdentifier: String?
    public var kind: ActionStepKind
    public var reason: String

    public init(
        stableKey: String,
        pid: Int32,
        displayName: String,
        bundleIdentifier: String?,
        kind: ActionStepKind,
        reason: String
    ) {
        self.stableKey = stableKey
        self.pid = pid
        self.displayName = displayName
        self.bundleIdentifier = bundleIdentifier
        self.kind = kind
        self.reason = reason
    }
}

public struct ActionPlan: Codable, Hashable, Sendable {
    public var requestedAction: RuleActionKind
    public var isDryRun: Bool
    public var requiresConfirmation: Bool
    public var steps: [ActionPlanStep]
    public var warnings: [String]
    public var blockedReasons: [String]

    public init(
        requestedAction: RuleActionKind,
        isDryRun: Bool,
        requiresConfirmation: Bool,
        steps: [ActionPlanStep],
        warnings: [String],
        blockedReasons: [String]
    ) {
        self.requestedAction = requestedAction
        self.isDryRun = isDryRun
        self.requiresConfirmation = requiresConfirmation
        self.steps = steps
        self.warnings = warnings
        self.blockedReasons = blockedReasons
    }

    public var isExecutable: Bool {
        blockedReasons.isEmpty && !steps.isEmpty
    }
}

public enum ActionExecutionStatus: String, Codable, Hashable, Sendable {
    case planned
    case executed
    case blocked
    case failed
    case skipped
}

public struct ActionStepOutcome: Codable, Hashable, Sendable {
    public var step: ActionPlanStep
    public var status: ActionExecutionStatus
    public var detail: String

    public init(step: ActionPlanStep, status: ActionExecutionStatus, detail: String) {
        self.step = step
        self.status = status
        self.detail = detail
    }
}

public struct ActionExecutionReport: Codable, Hashable, Sendable {
    public var plan: ActionPlan
    public var outcomes: [ActionStepOutcome]

    public init(plan: ActionPlan, outcomes: [ActionStepOutcome]) {
        self.plan = plan
        self.outcomes = outcomes
    }
}

public struct ActionAuditEntry: Codable, Hashable, Sendable {
    public var timestamp: Date
    public var source: String
    public var ruleID: UUID?
    public var ruleName: String?
    public var trigger: RuleTriggerKind?
    public var targetStableKey: String
    public var targetPID: Int32
    public var targetDisplayName: String
    public var requestedAction: RuleActionKind
    public var result: ActionExecutionStatus
    public var detail: String

    public init(
        timestamp: Date,
        source: String,
        ruleID: UUID?,
        ruleName: String?,
        trigger: RuleTriggerKind?,
        targetStableKey: String,
        targetPID: Int32,
        targetDisplayName: String,
        requestedAction: RuleActionKind,
        result: ActionExecutionStatus,
        detail: String
    ) {
        self.timestamp = timestamp
        self.source = source
        self.ruleID = ruleID
        self.ruleName = ruleName
        self.trigger = trigger
        self.targetStableKey = targetStableKey
        self.targetPID = targetPID
        self.targetDisplayName = targetDisplayName
        self.requestedAction = requestedAction
        self.result = result
        self.detail = detail
    }
}
