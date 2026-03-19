import AppKit
import Darwin
import Foundation
import MonitorCore

public enum MonitorBridgeError: Error, LocalizedError {
    case unsupportedOperation
    case applicationNotFound(pid: Int32)
    case applicationQuitFailed(pid: Int32, forced: Bool)
    case signalFailed(pid: Int32, signal: Int32, code: Int32)

    public var errorDescription: String? {
        switch self {
        case .unsupportedOperation:
            return "The requested bridge operation is not implemented in this phase."
        case let .applicationNotFound(pid):
            return "No running application was found for PID \(pid)."
        case let .applicationQuitFailed(pid, forced):
            return forced
                ? "Force quit failed for PID \(pid)."
                : "Quit failed for PID \(pid)."
        case let .signalFailed(pid, signal, code):
            let message = String(cString: strerror(code))
            return "Failed to send signal \(signal) to PID \(pid): \(message)"
        }
    }
}

public typealias LiveProcessSampler = BridgeProcessSampler
public typealias LiveSnapshotBuilder = DefaultSnapshotBuilder

public final class StubProcessLaunchContextProvider: ProcessLaunchContextProvider, @unchecked Sendable {
    private let stubContext: ProcessLaunchContext

    public init(stubContext: ProcessLaunchContext? = nil) {
        self.stubContext = stubContext ?? ProcessLaunchContext(
            commandLine: .unavailable(.unavailable),
            currentWorkingDirectory: .unavailable(.unavailable)
        )
    }

    public func launchContext(for identity: ProcessIdentity) -> ProcessLaunchContext {
        _ = identity
        return stubContext
    }
}

public final class StubProcessSampler: ProcessSampler {
    public init() {}

    public func sampleProcesses() throws -> [ProcessSnapshot] {
        []
    }
}

public final class StubActionExecutor: ActionExecutor {
    public init() {}

    public func execute(step: ActionPlanStep) throws -> String {
        "Stub executed \(step.kind.rawValue) for PID \(step.pid)."
    }
}

public final class BridgeActionExecutor: ActionExecutor {
    public init() {}

    public func execute(step: ActionPlanStep) throws -> String {
        switch step.kind {
        case .notify:
            return "Notification-only step recorded for PID \(step.pid)."
        case .quitApplication:
            return try executeApplicationAction(step: step, forced: false)
        case .forceQuitApplication:
            return try executeApplicationAction(step: step, forced: true)
        case .terminateProcess:
            return try executeSignal(step: step, signal: SIGTERM)
        case .killProcess:
            return try executeSignal(step: step, signal: SIGKILL)
        }
    }

    private func executeApplicationAction(step: ActionPlanStep, forced: Bool) throws -> String {
        guard let application = NSRunningApplication(processIdentifier: step.pid) else {
            throw MonitorBridgeError.applicationNotFound(pid: step.pid)
        }

        let succeeded = forced ? application.forceTerminate() : application.terminate()
        guard succeeded else {
            throw MonitorBridgeError.applicationQuitFailed(pid: step.pid, forced: forced)
        }

        return forced
            ? "Force quit requested for \(step.displayName) (PID \(step.pid))."
            : "Quit requested for \(step.displayName) (PID \(step.pid))."
    }

    private func executeSignal(step: ActionPlanStep, signal: Int32) throws -> String {
        guard kill(step.pid, signal) == 0 else {
            throw MonitorBridgeError.signalFailed(pid: step.pid, signal: signal, code: errno)
        }

        switch signal {
        case SIGTERM:
            return "Sent SIGTERM to \(step.displayName) (PID \(step.pid))."
        case SIGKILL:
            return "Sent SIGKILL to \(step.displayName) (PID \(step.pid))."
        default:
            return "Sent signal \(signal) to \(step.displayName) (PID \(step.pid))."
        }
    }
}

public struct StubSnapshotBuilder: SnapshotBuilder {
    public init() {}

    public func buildSnapshot(
        timestamp: Date,
        processes: [ProcessSnapshot],
        groups: [GroupSnapshot],
        systemMetrics: SystemMetrics
    ) -> AppSnapshot {
        let keyedProcesses = Dictionary(uniqueKeysWithValues: processes.map { ($0.identity, $0) })
        return AppSnapshot(
            timestamp: timestamp,
            processesByStableKey: keyedProcesses,
            groups: groups,
            systemMetrics: systemMetrics
        )
    }
}

public final class LiveProcessLaunchContextProvider: ProcessLaunchContextProvider, @unchecked Sendable {
    public typealias CommandLineFetcher = @Sendable (Int32) -> Result<String, BridgeProcessSampleError>
    public typealias WorkingDirectoryFetcher = @Sendable (Int32) -> Result<String, BridgeProcessSampleError>

    private let lock = NSLock()
    private var cache: [String: ProcessLaunchContext] = [:]
    private let commandLineFetcher: CommandLineFetcher
    private let workingDirectoryFetcher: WorkingDirectoryFetcher

    public init(
        commandLineFetcher: @escaping CommandLineFetcher = LiveProcessLaunchContextProvider.liveCommandLine,
        workingDirectoryFetcher: @escaping WorkingDirectoryFetcher = LiveProcessLaunchContextProvider.liveCurrentWorkingDirectory
    ) {
        self.commandLineFetcher = commandLineFetcher
        self.workingDirectoryFetcher = workingDirectoryFetcher
    }

    public func launchContext(for identity: ProcessIdentity) -> ProcessLaunchContext {
        lock.lock()
        if let cached = cache[identity.stableKey] {
            lock.unlock()
            return cached
        }
        lock.unlock()

        let context = ProcessLaunchContext(
            commandLine: mapResult(commandLineFetcher(identity.pid)),
            currentWorkingDirectory: mapResult(workingDirectoryFetcher(identity.pid))
        )

        lock.lock()
        cache[identity.stableKey] = context
        lock.unlock()

        return context
    }

    private func mapResult(_ result: Result<String, BridgeProcessSampleError>) -> ProcessLaunchContextField {
        switch result {
        case let .success(value):
            return .available(value)
        case let .failure(error):
            return .unavailable(error.launchContextUnavailableReason)
        }
    }

    public static func liveCommandLine(pid: Int32) -> Result<String, BridgeProcessSampleError> {
        copyCString(pid: pid, using: MBProcessCopyCommandLine)
    }

    public static func liveCurrentWorkingDirectory(pid: Int32) -> Result<String, BridgeProcessSampleError> {
        copyCString(pid: pid, using: MBProcessCopyCurrentDirectory)
    }

    private static func copyCString(
        pid: Int32,
        using fetch: (Int32, UnsafeMutablePointer<UnsafeMutablePointer<CChar>?>?, UnsafeMutablePointer<MBProcessSampleError>?) -> Bool
    ) -> Result<String, BridgeProcessSampleError> {
        var pointer: UnsafeMutablePointer<CChar>?
        var error = MBProcessSampleError(rawValue: 0)
        guard fetch(pid, &pointer, &error) else {
            return .failure(BridgeProcessSampleError(cError: error))
        }
        guard let pointer else {
            return .failure(.unavailable)
        }
        defer {
            MBProcessFreeCString(pointer)
        }
        return .success(String(cString: pointer))
    }
}

private extension BridgeProcessSampleError {
    var launchContextUnavailableReason: LaunchContextUnavailableReason {
        switch self {
        case .permissionDenied:
            return .permissionDenied
        case .exited:
            return .exited
        case .unsupported:
            return .unsupported
        case .unavailable, .none:
            return .unavailable
        case .unknown:
            return .unknown
        }
    }
}
