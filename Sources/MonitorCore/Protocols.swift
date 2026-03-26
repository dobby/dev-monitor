import Foundation

public protocol ProcessSampler {
    func sampleProcesses() throws -> [ProcessSnapshot]
}

public protocol SnapshotBuilder {
    func buildSnapshot(
        timestamp: Date,
        processes: [ProcessSnapshot],
        groups: [GroupSnapshot],
        systemMetrics: SystemMetrics
    ) -> AppSnapshot
}

public protocol GroupingStrategy {
    func groups(for processes: [ProcessSnapshot]) -> [GroupSnapshot]
}

public protocol NamingStrategy {
    func presentation(for process: ProcessSnapshot) -> ProcessPresentation
}

public protocol ActionExecutor {
    func execute(step: ActionPlanStep) throws -> String
}
