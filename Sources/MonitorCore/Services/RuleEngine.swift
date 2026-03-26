import Foundation

public protocol RuleStore: Sendable {
    func loadRules() throws -> [KillRule]
    func saveRules(_ rules: [KillRule]) throws
}

public protocol AuditStore: Sendable {
    func loadEntries() throws -> [ActionAuditEntry]
    func append(_ entry: ActionAuditEntry) throws
}

public final class JSONRuleStore: RuleStore, @unchecked Sendable {
    private let lock = NSLock()
    private let url: URL

    public init(url: URL) {
        self.url = url
    }

    public func loadRules() throws -> [KillRule] {
        lock.lock()
        defer { lock.unlock() }

        guard FileManager.default.fileExists(atPath: url.path) else {
            return []
        }

        let data = try Data(contentsOf: url)
        return try JSONDecoder().decode([KillRule].self, from: data)
    }

    public func saveRules(_ rules: [KillRule]) throws {
        lock.lock()
        defer { lock.unlock() }

        try FileManager.default.createDirectory(
            at: url.deletingLastPathComponent(),
            withIntermediateDirectories: true
        )
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        let data = try encoder.encode(rules)
        try data.write(to: url, options: .atomic)
    }
}

public final class JSONAuditStore: AuditStore, @unchecked Sendable {
    private let lock = NSLock()
    private let url: URL

    public init(url: URL) {
        self.url = url
    }

    public func loadEntries() throws -> [ActionAuditEntry] {
        lock.lock()
        defer { lock.unlock() }

        guard FileManager.default.fileExists(atPath: url.path) else {
            return []
        }

        let data = try Data(contentsOf: url)
        return try JSONDecoder().decode([ActionAuditEntry].self, from: data)
    }

    public func append(_ entry: ActionAuditEntry) throws {
        lock.lock()
        defer { lock.unlock() }

        var entries: [ActionAuditEntry] = []
        if FileManager.default.fileExists(atPath: url.path) {
            let data = try Data(contentsOf: url)
            entries = try JSONDecoder().decode([ActionAuditEntry].self, from: data)
        }
        entries.append(entry)

        try FileManager.default.createDirectory(
            at: url.deletingLastPathComponent(),
            withIntermediateDirectories: true
        )
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        let data = try encoder.encode(entries)
        try data.write(to: url, options: .atomic)
    }
}

public struct RuleEngine: Sendable {
    public init() {}

    public func matches(for rule: KillRule, in snapshot: AppSnapshot) -> [RuleMatch] {
        guard rule.enabled else {
            return []
        }

        let processesByStableKey = Dictionary(
            uniqueKeysWithValues: snapshot.sortedProcesses.map { ($0.identity.stableKey, $0) }
        )

        return snapshot.sortedProcesses.compactMap { process in
            guard let reasons = matchReasons(for: rule.matcher, process: process, processesByStableKey: processesByStableKey) else {
                return nil
            }

            return RuleMatch(
                ruleID: rule.id,
                ruleName: rule.name,
                stableKey: process.identity.stableKey,
                displayName: process.presentation.displayName,
                pid: process.identity.pid,
                projectedFootprintBytes: process.metrics.footprintBytes,
                reasons: reasons
            )
        }
    }

    public func evaluate(
        rules: [KillRule],
        in snapshot: AppSnapshot,
        trigger: RuleTriggerKind? = nil
    ) -> [RuleEvaluation] {
        rules
            .filter { rule in
                guard rule.enabled else {
                    return false
                }
                guard let trigger else {
                    return true
                }
                return rule.trigger.kind == trigger
            }
            .map { rule in
                RuleEvaluation(
                    rule: rule,
                    trigger: trigger,
                    matches: matches(for: rule, in: snapshot)
                )
            }
    }

    private func matchReasons(
        for matcher: RuleMatcher,
        process: ProcessSnapshot,
        processesByStableKey: [String: ProcessSnapshot]
    ) -> [String]? {
        switch matcher {
        case let .exactName(value):
            let normalizedValue = value.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            guard !normalizedValue.isEmpty else {
                return nil
            }
            let displayName = process.presentation.displayName.lowercased()
            let rawName = process.identity.basename.lowercased()
            guard displayName == normalizedValue || rawName == normalizedValue else {
                return nil
            }
            return ["Name exactly matched \(value)."]
        case let .regexName(pattern):
            guard
                !pattern.isEmpty,
                let expression = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive])
            else {
                return nil
            }
            let range = NSRange(location: 0, length: process.presentation.displayName.utf16.count)
            guard expression.firstMatch(in: process.presentation.displayName, options: [], range: range) != nil else {
                return nil
            }
            return ["Name matched regex \(pattern)."]
        case let .bundleIdentifier(bundleIdentifier):
            guard
                let candidate = process.identity.bundleIdentifier,
                candidate.caseInsensitiveCompare(bundleIdentifier) == .orderedSame
            else {
                return nil
            }
            return ["Bundle identifier matched \(bundleIdentifier)."]
        case let .executablePathContains(fragment):
            let normalizedFragment = fragment.trimmingCharacters(in: .whitespacesAndNewlines)
            guard
                !normalizedFragment.isEmpty,
                process.identity.executablePath.localizedCaseInsensitiveContains(normalizedFragment)
            else {
                return nil
            }
            return ["Executable path contained \(fragment)."]
        case let .runtimeKind(runtimeKind):
            guard process.presentation.runtimeKind == runtimeKind else {
                return nil
            }
            return ["Runtime kind matched \(runtimeKind.rawValue)."]
        case let .minimumFootprintBytes(threshold):
            guard
                let footprintBytes = process.metrics.footprintBytes,
                footprintBytes >= threshold
            else {
                return nil
            }
            return ["Footprint \(footprintBytes) B met minimum threshold \(threshold) B."]
        case let .ancestorNameContains(fragment):
            let normalizedFragment = fragment.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            guard !normalizedFragment.isEmpty else {
                return nil
            }

            var currentParentStableKey = process.parent?.stableKey
            while let parentStableKey = currentParentStableKey {
                guard let parent = processesByStableKey[parentStableKey] else {
                    break
                }

                let displayName = parent.presentation.displayName.lowercased()
                let rawName = parent.identity.basename.lowercased()
                if displayName.contains(normalizedFragment) || rawName.contains(normalizedFragment) {
                    return ["Ancestor \(parent.presentation.displayName) matched \(fragment)."]
                }
                currentParentStableKey = parent.parent?.stableKey
            }

            return nil
        }
    }
}
