import AppKit
import MonitorCore

@MainActor
let byteCountFormatter: ByteCountFormatter = {
    let formatter = ByteCountFormatter()
    formatter.countStyle = .memory
    formatter.includesUnit = true
    formatter.isAdaptive = true
    formatter.allowedUnits = [.useKB, .useMB, .useGB, .useTB]
    return formatter
}()

@MainActor
let launchTimeFormatter: DateFormatter = {
    let formatter = DateFormatter()
    formatter.dateStyle = .medium
    formatter.timeStyle = .medium
    return formatter
}()

@MainActor
let listTimestampFormatter: DateFormatter = {
    let formatter = DateFormatter()
    formatter.timeStyle = .medium
    formatter.dateStyle = .none
    return formatter
}()

@MainActor
func formatBytes<T: BinaryInteger>(_ value: T?) -> String {
    guard let value else {
        return "—"
    }
    return byteCountFormatter.string(fromByteCount: Int64(value))
}

@MainActor
func formatBytes(_ value: Int64) -> String {
    byteCountFormatter.string(fromByteCount: value)
}

@MainActor
func formatCPU(_ value: Double?) -> String {
    guard let value else {
        return "—"
    }
    return String(format: "%.1f%%", value)
}

@MainActor
func formatCPU(_ value: Double) -> String {
    String(format: "%.1f%%", value)
}

@MainActor
func inspectorMetricText<T: BinaryInteger>(_ value: T?) -> String {
    guard let value else {
        return "Unavailable"
    }
    return formatBytes(Int64(value))
}

@MainActor
func inspectorMetricText(_ value: Double?) -> String {
    guard let value else {
        return "Unavailable"
    }
    return formatCPU(value)
}

@MainActor
func namingConfidenceLabel(_ confidence: NamingConfidence) -> String {
    switch confidence.value {
    case 0.95...:
        return "Exact"
    case 0.6...:
        return "Inferred"
    case 0.01...:
        return "Weak"
    default:
        return "Unknown"
    }
}

@MainActor
func launchContextUnavailableDescription(_ reason: LaunchContextUnavailableReason) -> String {
    switch reason {
    case .permissionDenied:
        return "Unavailable due to permission restrictions."
    case .exited:
        return "Process exited before launch context could be read."
    case .unsupported:
        return "Launch context is not available for this process type."
    case .unavailable:
        return "Launch context is unavailable."
    case .unknown:
        return "Launch context could not be resolved."
    }
}

extension Array {
    subscript(safe index: Int) -> Element? {
        indices.contains(index) ? self[index] : nil
    }
}
