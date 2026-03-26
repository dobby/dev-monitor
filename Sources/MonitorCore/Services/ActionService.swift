import Foundation

public final class MonitorActionService: @unchecked Sendable {
    public typealias DateProvider = @Sendable () -> Date

    private let executor: ActionExecutor
    private let auditStore: AuditStore?
    private let dateProvider: DateProvider

    public init(
        executor: ActionExecutor,
        auditStore: AuditStore? = nil,
        dateProvider: @escaping DateProvider = Date.init
    ) {
        self.executor = executor
        self.auditStore = auditStore
        self.dateProvider = dateProvider
    }

    public func execute(
        plan: ActionPlan,
        rule: KillRule? = nil,
        source: String = "manual",
        trigger: RuleTriggerKind? = nil,
        allowExecution: Bool = true
    ) -> ActionExecutionReport {
        guard plan.blockedReasons.isEmpty else {
            let outcomes = plan.steps.map { step in
                ActionStepOutcome(
                    step: step,
                    status: .blocked,
                    detail: plan.blockedReasons.joined(separator: " ")
                )
            }
            persistAuditEntries(for: outcomes, plan: plan, rule: rule, source: source, trigger: trigger)
            return ActionExecutionReport(plan: plan, outcomes: outcomes)
        }

        let cooldownWindow = max(rule?.safeguards.cooldownSeconds ?? 0, 0)
        let recentEntries = (try? auditStore?.loadEntries()) ?? []
        let now = dateProvider()

        let outcomes = plan.steps.map { step -> ActionStepOutcome in
            if cooldownWindow > 0,
               let recentEntry = recentEntries.last(where: {
                   $0.targetStableKey == step.stableKey
                       && $0.requestedAction == plan.requestedAction
                       && now.timeIntervalSince($0.timestamp) < cooldownWindow
               }) {
                return ActionStepOutcome(
                    step: step,
                    status: .skipped,
                    detail: "Skipped because cooldown is active until \(iso8601Timestamp(recentEntry.timestamp.addingTimeInterval(cooldownWindow)))."
                )
            }

            guard allowExecution, !plan.isDryRun else {
                return ActionStepOutcome(
                    step: step,
                    status: .planned,
                    detail: plan.isDryRun ? "Dry run only; execution skipped." : "Execution deferred."
                )
            }

            do {
                let detail = try executor.execute(step: step)
                return ActionStepOutcome(step: step, status: .executed, detail: detail)
            } catch {
                return ActionStepOutcome(
                    step: step,
                    status: .failed,
                    detail: error.localizedDescription
                )
            }
        }

        persistAuditEntries(for: outcomes, plan: plan, rule: rule, source: source, trigger: trigger)
        return ActionExecutionReport(plan: plan, outcomes: outcomes)
    }

    private func persistAuditEntries(
        for outcomes: [ActionStepOutcome],
        plan: ActionPlan,
        rule: KillRule?,
        source: String,
        trigger: RuleTriggerKind?
    ) {
        guard let auditStore else {
            return
        }

        for outcome in outcomes {
            let entry = ActionAuditEntry(
                timestamp: dateProvider(),
                source: source,
                ruleID: rule?.id,
                ruleName: rule?.name,
                trigger: trigger,
                targetStableKey: outcome.step.stableKey,
                targetPID: outcome.step.pid,
                targetDisplayName: outcome.step.displayName,
                requestedAction: plan.requestedAction,
                result: outcome.status,
                detail: outcome.detail
            )
            try? auditStore.append(entry)
        }
    }
}

private func iso8601Timestamp(_ date: Date) -> String {
    let formatter = ISO8601DateFormatter()
    formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
    return formatter.string(from: date)
}
