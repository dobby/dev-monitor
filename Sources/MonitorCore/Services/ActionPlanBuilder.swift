import Foundation

public struct ActionPlanBuilder: Sendable {
    public init() {}

    public func planManualAction(
        action: RuleActionKind,
        targets: [ProcessSnapshot],
        snapshot: AppSnapshot,
        safeguards: RuleSafeguards = RuleSafeguards(
            confirmBeforeAction: true,
            dryRunOnly: false,
            requiresSelection: true,
            cooldownSeconds: 0,
            blockForegroundApp: true,
            hiddenOnly: false
        ),
        frontmostPID: Int32? = nil,
        frontmostBundleIdentifier: String? = nil,
        frontmostAppBundlePath: String? = nil,
        currentAppPID: Int32? = nil,
        hiddenPIDs: Set<Int32> = [],
        hiddenBundleIdentifiers: Set<String> = [],
        hiddenAppBundlePaths: Set<String> = []
    ) -> ActionPlan {
        buildPlan(
            requestedAction: action,
            targets: targets,
            snapshot: snapshot,
            safeguards: safeguards,
            frontmostPID: frontmostPID,
            frontmostBundleIdentifier: frontmostBundleIdentifier,
            frontmostAppBundlePath: frontmostAppBundlePath,
            currentAppPID: currentAppPID,
            hiddenPIDs: hiddenPIDs,
            hiddenBundleIdentifiers: hiddenBundleIdentifiers,
            hiddenAppBundlePaths: hiddenAppBundlePaths
        )
    }

    public func plan(
        rule: KillRule,
        matches: [RuleMatch],
        snapshot: AppSnapshot,
        frontmostPID: Int32? = nil,
        frontmostBundleIdentifier: String? = nil,
        frontmostAppBundlePath: String? = nil,
        currentAppPID: Int32? = nil,
        hiddenPIDs: Set<Int32> = [],
        hiddenBundleIdentifiers: Set<String> = [],
        hiddenAppBundlePaths: Set<String> = []
    ) -> ActionPlan {
        let targets = matches.compactMap { snapshot.process(stableKey: $0.stableKey) }
        return buildPlan(
            requestedAction: rule.action,
            targets: targets,
            snapshot: snapshot,
            safeguards: rule.safeguards,
            frontmostPID: frontmostPID,
            frontmostBundleIdentifier: frontmostBundleIdentifier,
            frontmostAppBundlePath: frontmostAppBundlePath,
            currentAppPID: currentAppPID,
            hiddenPIDs: hiddenPIDs,
            hiddenBundleIdentifiers: hiddenBundleIdentifiers,
            hiddenAppBundlePaths: hiddenAppBundlePaths
        )
    }

    private func buildPlan(
        requestedAction: RuleActionKind,
        targets: [ProcessSnapshot],
        snapshot: AppSnapshot,
        safeguards: RuleSafeguards,
        frontmostPID: Int32?,
        frontmostBundleIdentifier: String?,
        frontmostAppBundlePath: String?,
        currentAppPID: Int32?,
        hiddenPIDs: Set<Int32>,
        hiddenBundleIdentifiers: Set<String>,
        hiddenAppBundlePaths: Set<String>
    ) -> ActionPlan {
        guard !targets.isEmpty || !safeguards.requiresSelection else {
            return ActionPlan(
                requestedAction: requestedAction,
                isDryRun: safeguards.dryRunOnly,
                requiresConfirmation: safeguards.confirmBeforeAction,
                steps: [],
                warnings: [],
                blockedReasons: ["No eligible target is selected."]
            )
        }

        let uniqueTargets = Dictionary(
            uniqueKeysWithValues: targets.map { ($0.identity.stableKey, $0) }
        ).values.sorted { $0.identity.stableKey < $1.identity.stableKey }

        let orderedTargetsWithDepth: [(process: ProcessSnapshot, depth: Int)]
        if requestedAction == .killTree {
            orderedTargetsWithDepth = expandTargetsForTreeKill(uniqueTargets, snapshot: snapshot)
                .sorted { lhs, rhs in
                    if lhs.depth != rhs.depth {
                        return lhs.depth > rhs.depth
                    }
                    return lhs.process.identity.stableKey < rhs.process.identity.stableKey
                }
        } else {
            orderedTargetsWithDepth = uniqueTargets.map { ($0, 0) }
        }

        var steps: [ActionPlanStep] = []
        let warnings: [String] = []
        var blockedReasons: [String] = []

        for (process, depth) in orderedTargetsWithDepth {
            if let blockedReason = blockedReason(
                for: process,
                safeguards: safeguards,
                frontmostPID: frontmostPID,
                frontmostBundleIdentifier: frontmostBundleIdentifier,
                frontmostAppBundlePath: frontmostAppBundlePath,
                currentAppPID: currentAppPID,
                hiddenPIDs: hiddenPIDs,
                hiddenBundleIdentifiers: hiddenBundleIdentifiers,
                hiddenAppBundlePaths: hiddenAppBundlePaths
            ) {
                blockedReasons.append(blockedReason)
                continue
            }

            let stepKind = plannedStepKind(for: requestedAction, process: process)
            let reason: String
            switch requestedAction {
            case .notify:
                reason = "Rule matched \(process.presentation.displayName)."
            case .quit:
                reason = "Quit requested for \(process.presentation.displayName)."
            case .forceQuit:
                reason = "Force quit requested for \(process.presentation.displayName)."
            case .terminate:
                reason = "Terminate requested for PID \(process.identity.pid)."
            case .killTree:
                reason = depth == 0
                    ? "Kill-tree root for \(process.presentation.displayName)."
                    : "Kill-tree descendant at depth \(depth) for \(process.presentation.displayName)."
            }

            steps.append(
                ActionPlanStep(
                    stableKey: process.identity.stableKey,
                    pid: process.identity.pid,
                    displayName: process.presentation.displayName,
                    bundleIdentifier: process.identity.bundleIdentifier,
                    kind: stepKind,
                    reason: reason
                )
            )
        }

        if steps.isEmpty && blockedReasons.isEmpty {
            blockedReasons.append("No eligible steps were generated for the current selection.")
        }

        return ActionPlan(
            requestedAction: requestedAction,
            isDryRun: safeguards.dryRunOnly,
            requiresConfirmation: safeguards.confirmBeforeAction,
            steps: steps,
            warnings: warnings.uniquedSorted(),
            blockedReasons: blockedReasons.uniquedSorted()
        )
    }

    private func plannedStepKind(for action: RuleActionKind, process: ProcessSnapshot) -> ActionStepKind {
        switch action {
        case .notify:
            return .notify
        case .quit:
            return isAppBacked(process) ? .quitApplication : .terminateProcess
        case .forceQuit:
            return isAppBacked(process) ? .forceQuitApplication : .killProcess
        case .terminate:
            return .terminateProcess
        case .killTree:
            return .killProcess
        }
    }

    private func blockedReason(
        for process: ProcessSnapshot,
        safeguards: RuleSafeguards,
        frontmostPID: Int32?,
        frontmostBundleIdentifier: String?,
        frontmostAppBundlePath: String?,
        currentAppPID: Int32?,
        hiddenPIDs: Set<Int32>,
        hiddenBundleIdentifiers: Set<String>,
        hiddenAppBundlePaths: Set<String>
    ) -> String? {
        if process.identity.pid <= 1 {
            return "Blocked PID \(process.identity.pid) because it is a protected root process."
        }
        if process.identity.uid == 0 {
            return "Blocked \(process.presentation.displayName) because it is owned by root."
        }
        if let currentAppPID, process.identity.pid == currentAppPID {
            return "Blocked \(process.presentation.displayName) because it is the current Dev Monitor process."
        }
        if safeguards.hiddenOnly,
           !isHidden(
               process,
               hiddenPIDs: hiddenPIDs,
               hiddenBundleIdentifiers: hiddenBundleIdentifiers,
               hiddenAppBundlePaths: hiddenAppBundlePaths
           ) {
            return "Blocked \(process.presentation.displayName) because the hidden-only safeguard requires a hidden application target."
        }
        if safeguards.blockForegroundApp || safeguards.hiddenOnly,
           isFrontmost(
               process,
               frontmostPID: frontmostPID,
               frontmostBundleIdentifier: frontmostBundleIdentifier,
               frontmostAppBundlePath: frontmostAppBundlePath
           ) {
            return "Blocked \(process.presentation.displayName) because it is the frontmost application."
        }

        let protectedBundleIdentifiers = Set([
            "com.eli.devmonitor",
            "com.apple.finder",
            "com.apple.dock",
            "com.apple.loginwindow",
            "com.apple.systemuiserver"
        ])
        if let bundleIdentifier = process.identity.bundleIdentifier?.lowercased(),
           protectedBundleIdentifiers.contains(bundleIdentifier) {
            return "Blocked \(process.presentation.displayName) because \(bundleIdentifier) is on the internal denylist."
        }

        let protectedNames = Set([
            "finder",
            "dock",
            "loginwindow",
            "systemuiserver",
            "windowserver",
            "launchd",
            "dev monitor"
        ])
        if protectedNames.contains(process.presentation.displayName.lowercased())
            || protectedNames.contains(process.identity.basename.lowercased()) {
            return "Blocked \(process.presentation.displayName) because it is on the internal denylist."
        }

        return nil
    }

    private func isHidden(
        _ process: ProcessSnapshot,
        hiddenPIDs: Set<Int32>,
        hiddenBundleIdentifiers: Set<String>,
        hiddenAppBundlePaths: Set<String>
    ) -> Bool {
        if hiddenPIDs.contains(process.identity.pid) {
            return true
        }
        if let bundleIdentifier = process.identity.bundleIdentifier?.lowercased(),
           hiddenBundleIdentifiers.contains(bundleIdentifier) {
            return true
        }
        if hiddenAppBundlePaths.contains(where: { matchesApplicationFamily(process, bundleIdentifier: nil, appBundlePath: $0) }) {
            return true
        }
        return false
    }

    private func isFrontmost(
        _ process: ProcessSnapshot,
        frontmostPID: Int32?,
        frontmostBundleIdentifier: String?,
        frontmostAppBundlePath: String?
    ) -> Bool {
        if let frontmostPID, process.identity.pid == frontmostPID {
            return true
        }
        return matchesApplicationFamily(
            process,
            bundleIdentifier: frontmostBundleIdentifier,
            appBundlePath: frontmostAppBundlePath
        )
    }

    private func matchesApplicationFamily(
        _ process: ProcessSnapshot,
        bundleIdentifier: String?,
        appBundlePath: String?
    ) -> Bool {
        if let bundleIdentifier,
           let processBundleIdentifier = process.identity.bundleIdentifier,
           processBundleIdentifier.caseInsensitiveCompare(bundleIdentifier) == .orderedSame {
            return true
        }

        guard let appBundlePath else {
            return false
        }

        let normalizedBundlePath = appBundlePath.lowercased()
        let executablePath = process.identity.executablePath.lowercased()
        if executablePath == normalizedBundlePath || executablePath.hasPrefix(normalizedBundlePath + "/") {
            return true
        }

        if let processBundlePath = canonicalAppBundlePath(in: process.identity.executablePath),
           processBundlePath.caseInsensitiveCompare(appBundlePath) == .orderedSame {
            return true
        }

        return false
    }

    private func expandTargetsForTreeKill(
        _ targets: [ProcessSnapshot],
        snapshot: AppSnapshot
    ) -> [(process: ProcessSnapshot, depth: Int)] {
        let processesByStableKey = Dictionary(
            uniqueKeysWithValues: snapshot.sortedProcesses.map { ($0.identity.stableKey, $0) }
        )
        let childStableKeysByParentStableKey = Dictionary(grouping: snapshot.sortedProcesses) { process in
            process.parent?.stableKey ?? ""
        }.mapValues { $0.map { $0.identity.stableKey } }

        var ordered: [(process: ProcessSnapshot, depth: Int)] = []
        var visitedStableKeys: Set<String> = []

        func visit(_ process: ProcessSnapshot, depth: Int) {
            guard !visitedStableKeys.contains(process.identity.stableKey) else {
                return
            }
            visitedStableKeys.insert(process.identity.stableKey)
            ordered.append((process, depth))

            for childStableKey in childStableKeysByParentStableKey[process.identity.stableKey] ?? [] {
                guard let child = processesByStableKey[childStableKey] else {
                    continue
                }
                visit(child, depth: depth + 1)
            }
        }

        for process in targets {
            visit(process, depth: 0)
        }

        return ordered
    }

    private func isAppBacked(_ process: ProcessSnapshot) -> Bool {
        process.identity.bundleIdentifier != nil
            || canonicalAppBundlePath(in: process.identity.executablePath) != nil
    }
}

private func canonicalAppBundlePath(in candidate: String?) -> String? {
    guard let candidate, !candidate.isEmpty else {
        return nil
    }

    let components = URL(fileURLWithPath: candidate).standardized.pathComponents
    guard let appIndex = components.firstIndex(where: { $0.hasSuffix(".app") }) else {
        return nil
    }

    return NSString.path(withComponents: Array(components.prefix(appIndex + 1)))
}

private extension Array where Element == String {
    func uniquedSorted() -> [String] {
        Array(Set(self)).sorted()
    }
}
