import AppKit
import MonitorCore

final class RulesWindowController: NSWindowController {
    private static let artifactWindowSize = NSSize(width: 1320, height: 860)
    private let rulesCoordinator: RulesCoordinator

    init(rulesCoordinator: RulesCoordinator) {
        self.rulesCoordinator = rulesCoordinator
        let viewController = RulesWorkspaceViewController(rulesCoordinator: rulesCoordinator)
        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 1240, height: 780),
            styleMask: [.titled, .closable, .miniaturizable, .resizable],
            backing: .buffered,
            defer: false
        )
        window.center()
        window.title = "Rules & Audit"
        window.contentViewController = viewController
        window.minSize = NSSize(width: 1080, height: 680)
        window.toolbarStyle = .unified
        window.isReleasedWhenClosed = false
        super.init(window: window)
    }

    @MainActor
    func exportWindowPNG(to path: String) throws {
        guard let window else {
            throw RulesWindowExportError.missingWindow
        }

        let exportFrame = NSRect(origin: .zero, size: Self.artifactWindowSize)
        window.setFrame(exportFrame, display: true)
        window.center()
        window.displayIfNeeded()

        guard let targetView = window.contentView else {
            throw RulesWindowExportError.missingContentView
        }

        targetView.layoutSubtreeIfNeeded()
        let bounds = targetView.bounds
        guard let bitmap = targetView.bitmapImageRepForCachingDisplay(in: bounds) else {
            throw RulesWindowExportError.bitmapCreationFailed
        }

        targetView.cacheDisplay(in: bounds, to: bitmap)
        guard let data = bitmap.representation(using: .png, properties: [:]) else {
            throw RulesWindowExportError.encodingFailed
        }

        let url = URL(fileURLWithPath: path)
        try FileManager.default.createDirectory(
            at: url.deletingLastPathComponent(),
            withIntermediateDirectories: true
        )
        try data.write(to: url, options: .atomic)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }
}

enum RulesWindowExportError: Error {
    case missingWindow
    case missingContentView
    case bitmapCreationFailed
    case encodingFailed
}

final class RulesWorkspaceViewController: NSViewController {
    private let rulesCoordinator: RulesCoordinator
    private let rulesTableView = NSTableView()
    private let previewTableView = NSTableView()
    private let auditTableView = NSTableView()
    private let statusLabel = NSTextField(labelWithString: "")
    private let nameField = NSTextField()
    private let matcherTypePopup = NSPopUpButton()
    private let matcherValueField = NSTextField()
    private let runtimeKindPopup = NSPopUpButton()
    private let actionPopup = NSPopUpButton()
    private let triggerPopup = NSPopUpButton()
    private let cooldownField = NSTextField()
    private let enabledButton = NSButton(checkboxWithTitle: "Enabled", target: nil, action: nil)
    private let dryRunButton = NSButton(checkboxWithTitle: "Dry Run Only", target: nil, action: nil)
    private let confirmButton = NSButton(checkboxWithTitle: "Confirm First", target: nil, action: nil)
    private let requiresSelectionButton = NSButton(checkboxWithTitle: "Requires Selection", target: nil, action: nil)
    private let blockForegroundButton = NSButton(checkboxWithTitle: "Protect Foreground App", target: nil, action: nil)
    private let hiddenOnlyButton = NSButton(checkboxWithTitle: "Hidden Only", target: nil, action: nil)
    private let previewSummaryLabel = NSTextField(labelWithString: "No rule selected.")
    private let addRuleButton = NSButton(title: "Add Rule", target: nil, action: nil)
    private let deleteRuleButton = NSButton(title: "Delete", target: nil, action: nil)
    private let saveRuleButton = NSButton(title: "Save Rule", target: nil, action: nil)

    private var selectedRuleID: UUID?
    private var draftRule: KillRule?
    private var previewEvaluation: RuleEvaluation?

    init(rulesCoordinator: RulesCoordinator) {
        self.rulesCoordinator = rulesCoordinator
        super.init(nibName: nil, bundle: nil)
    }

    override func loadView() {
        view = NSView(frame: .zero)
        view.wantsLayer = true
        view.layer?.backgroundColor = NSColor.windowBackgroundColor.cgColor
        configureTables()
        configureControls()
        layoutViews()
    }

    override func viewDidLoad() {
        super.viewDidLoad()

        rulesCoordinator.onStateDidChange = { [weak self] in
            self?.reloadFromCoordinator()
        }
        reloadFromCoordinator()
    }

    private func configureTables() {
        configureRulesTable()
        configurePreviewTable()
        configureAuditTable()
    }

    private func configureRulesTable() {
        rulesTableView.delegate = self
        rulesTableView.dataSource = self
        rulesTableView.headerView = nil
        rulesTableView.rowHeight = 28
        rulesTableView.usesAlternatingRowBackgroundColors = true

        let nameColumn = NSTableColumn(identifier: NSUserInterfaceItemIdentifier("ruleName"))
        nameColumn.title = "Rule"
        nameColumn.width = 200
        rulesTableView.addTableColumn(nameColumn)
    }

    private func configurePreviewTable() {
        previewTableView.delegate = self
        previewTableView.dataSource = self
        previewTableView.rowHeight = 28
        previewTableView.usesAlternatingRowBackgroundColors = true

        [
            ("matchName", "Match", CGFloat(220)),
            ("matchPID", "PID", CGFloat(84)),
            ("matchAction", "Action", CGFloat(120)),
            ("matchFootprint", "Projected Reclaim", CGFloat(140)),
            ("matchReason", "Reasons", CGFloat(420))
        ].forEach { identifier, title, width in
            let column = NSTableColumn(identifier: NSUserInterfaceItemIdentifier(identifier))
            column.title = title
            column.width = width
            previewTableView.addTableColumn(column)
        }
    }

    private func configureAuditTable() {
        auditTableView.delegate = self
        auditTableView.dataSource = self
        auditTableView.rowHeight = 28
        auditTableView.usesAlternatingRowBackgroundColors = true

        [
            ("auditTime", "Time", CGFloat(150)),
            ("auditRule", "Rule", CGFloat(180)),
            ("auditTarget", "Target", CGFloat(220)),
            ("auditAction", "Action", CGFloat(120)),
            ("auditResult", "Result", CGFloat(110)),
            ("auditDetail", "Detail", CGFloat(420))
        ].forEach { identifier, title, width in
            let column = NSTableColumn(identifier: NSUserInterfaceItemIdentifier(identifier))
            column.title = title
            column.width = width
            auditTableView.addTableColumn(column)
        }
    }

    private func configureControls() {
        nameField.placeholderString = "Rule name"
        matcherValueField.placeholderString = RuleMatcherEditorKind.exactName.placeholder
        cooldownField.placeholderString = "30"

        RuleMatcherEditorKind.allCases.forEach { matcherTypePopup.addItem(withTitle: $0.title) }
        RuleActionKind.allCases.forEach { actionPopup.addItem(withTitle: $0.title) }
        RuleTriggerKind.allCases.forEach { triggerPopup.addItem(withTitle: $0.title) }
        RuntimeKind.allCases.forEach { runtimeKindPopup.addItem(withTitle: $0.rawValue) }

        [nameField, matcherValueField, cooldownField].forEach { control in
            control.target = self
            control.action = #selector(formControlChanged)
        }

        [matcherTypePopup, runtimeKindPopup, actionPopup, triggerPopup].forEach { popup in
            popup.target = self
            popup.action = #selector(formControlChanged)
        }

        [enabledButton, dryRunButton, confirmButton, requiresSelectionButton, blockForegroundButton, hiddenOnlyButton].forEach { button in
            button.target = self
            button.action = #selector(formControlChanged)
        }

        addRuleButton.target = self
        addRuleButton.action = #selector(addRule)

        deleteRuleButton.target = self
        deleteRuleButton.action = #selector(deleteRule)

        saveRuleButton.target = self
        saveRuleButton.action = #selector(saveRule)

        statusLabel.font = .systemFont(ofSize: 11, weight: .regular)
        statusLabel.textColor = .secondaryLabelColor
        previewSummaryLabel.font = .systemFont(ofSize: 12, weight: .medium)
        previewSummaryLabel.textColor = .secondaryLabelColor
    }

    private func layoutViews() {
        let rootSplitView = NSSplitView()
        rootSplitView.isVertical = true
        rootSplitView.dividerStyle = .thin
        rootSplitView.translatesAutoresizingMaskIntoConstraints = false

        let leftContainer = NSView()
        leftContainer.translatesAutoresizingMaskIntoConstraints = false

        let leftButtons = NSStackView(views: [addRuleButton, deleteRuleButton])
        leftButtons.orientation = .horizontal
        leftButtons.spacing = 8
        leftButtons.translatesAutoresizingMaskIntoConstraints = false

        let rulesScrollView = NSScrollView()
        rulesScrollView.documentView = rulesTableView
        rulesScrollView.hasVerticalScroller = true
        rulesScrollView.borderType = .bezelBorder
        rulesScrollView.translatesAutoresizingMaskIntoConstraints = false

        leftContainer.addSubview(leftButtons)
        leftContainer.addSubview(rulesScrollView)

        let rightContainer = NSView()
        rightContainer.translatesAutoresizingMaskIntoConstraints = false

        let formStack = NSStackView(views: [
            makeLabeledRow(title: "Name", view: nameField),
            makeLabeledRow(title: "Matcher", view: matcherTypePopup),
            makeLabeledRow(title: "Matcher Value", view: matcherValueField),
            makeLabeledRow(title: "Runtime Kind", view: runtimeKindPopup),
            makeLabeledRow(title: "Action", view: actionPopup),
            makeLabeledRow(title: "Trigger", view: triggerPopup),
            makeLabeledRow(title: "Cooldown (s)", view: cooldownField),
            checkboxStack(),
            saveRuleButton
        ])
        formStack.orientation = .vertical
        formStack.spacing = 10
        formStack.translatesAutoresizingMaskIntoConstraints = false

        let previewScrollView = NSScrollView()
        previewScrollView.documentView = previewTableView
        previewScrollView.hasVerticalScroller = true
        previewScrollView.borderType = .bezelBorder
        previewScrollView.translatesAutoresizingMaskIntoConstraints = false

        let auditScrollView = NSScrollView()
        auditScrollView.documentView = auditTableView
        auditScrollView.hasVerticalScroller = true
        auditScrollView.borderType = .bezelBorder
        auditScrollView.translatesAutoresizingMaskIntoConstraints = false

        let previewTitle = NSTextField(labelWithString: "Dry-Run Preview")
        previewTitle.font = .systemFont(ofSize: 14, weight: .semibold)
        let auditTitle = NSTextField(labelWithString: "Audit Log")
        auditTitle.font = .systemFont(ofSize: 14, weight: .semibold)

        let contentStack = NSStackView(views: [
            statusLabel,
            formStack,
            previewTitle,
            previewSummaryLabel,
            previewScrollView,
            auditTitle,
            auditScrollView
        ])
        contentStack.orientation = .vertical
        contentStack.spacing = 12
        contentStack.translatesAutoresizingMaskIntoConstraints = false

        let contentScrollView = NSScrollView()
        contentScrollView.borderType = .noBorder
        contentScrollView.hasVerticalScroller = true
        contentScrollView.drawsBackground = false
        contentScrollView.translatesAutoresizingMaskIntoConstraints = false
        contentScrollView.documentView = contentStack

        rightContainer.addSubview(contentScrollView)

        rootSplitView.addArrangedSubview(leftContainer)
        rootSplitView.addArrangedSubview(rightContainer)
        rootSplitView.setHoldingPriority(.defaultHigh, forSubviewAt: 0)

        view.addSubview(rootSplitView)

        NSLayoutConstraint.activate([
            rootSplitView.topAnchor.constraint(equalTo: view.topAnchor, constant: 18),
            rootSplitView.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 18),
            rootSplitView.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -18),
            rootSplitView.bottomAnchor.constraint(equalTo: view.bottomAnchor, constant: -18),

            leftContainer.widthAnchor.constraint(equalToConstant: 260),
            leftButtons.topAnchor.constraint(equalTo: leftContainer.topAnchor),
            leftButtons.leadingAnchor.constraint(equalTo: leftContainer.leadingAnchor),
            leftButtons.trailingAnchor.constraint(lessThanOrEqualTo: leftContainer.trailingAnchor),
            rulesScrollView.topAnchor.constraint(equalTo: leftButtons.bottomAnchor, constant: 10),
            rulesScrollView.leadingAnchor.constraint(equalTo: leftContainer.leadingAnchor),
            rulesScrollView.trailingAnchor.constraint(equalTo: leftContainer.trailingAnchor),
            rulesScrollView.bottomAnchor.constraint(equalTo: leftContainer.bottomAnchor),

            contentScrollView.topAnchor.constraint(equalTo: rightContainer.topAnchor),
            contentScrollView.leadingAnchor.constraint(equalTo: rightContainer.leadingAnchor),
            contentScrollView.trailingAnchor.constraint(equalTo: rightContainer.trailingAnchor),
            contentScrollView.bottomAnchor.constraint(equalTo: rightContainer.bottomAnchor),
            contentStack.widthAnchor.constraint(equalTo: contentScrollView.widthAnchor),
            previewScrollView.heightAnchor.constraint(equalToConstant: 220),
            auditScrollView.heightAnchor.constraint(equalToConstant: 220)
        ])
    }

    private func reloadFromCoordinator() {
        rulesTableView.reloadData()
        auditTableView.reloadData()
        statusLabel.stringValue = rulesCoordinator.lastStatusMessage ?? "Rules default to dry-run and confirmation-first safeguards."

        if let selectedRuleID, rulesCoordinator.rule(id: selectedRuleID) != nil {
            selectRule(with: selectedRuleID, updateSelection: true)
            return
        }

        if let firstRule = rulesCoordinator.rules.first {
            selectRule(with: firstRule.id, updateSelection: true)
        } else {
            selectedRuleID = nil
            draftRule = nil
            previewEvaluation = nil
            previewSummaryLabel.stringValue = "No rules saved. Add a rule to preview matches."
            previewTableView.reloadData()
            clearForm()
        }
    }

    private func selectRule(with id: UUID, updateSelection: Bool) {
        selectedRuleID = id
        let rowIndex = rulesCoordinator.rules.firstIndex { $0.id == id } ?? -1
        if updateSelection, rowIndex >= 0 {
            rulesTableView.selectRowIndexes(IndexSet(integer: rowIndex), byExtendingSelection: false)
        }

        guard let rule = rulesCoordinator.rule(id: id) else {
            return
        }
        applyForm(rule)
        updateDraftAndPreview()
    }

    private func applyForm(_ rule: KillRule) {
        nameField.stringValue = rule.name
        enabledButton.state = rule.enabled ? .on : .off
        dryRunButton.state = rule.safeguards.dryRunOnly ? .on : .off
        confirmButton.state = rule.safeguards.confirmBeforeAction ? .on : .off
        requiresSelectionButton.state = rule.safeguards.requiresSelection ? .on : .off
        blockForegroundButton.state = rule.safeguards.blockForegroundApp ? .on : .off
        hiddenOnlyButton.state = rule.safeguards.hiddenOnly ? .on : .off
        cooldownField.stringValue = String(Int(rule.safeguards.cooldownSeconds))

        let matcherKind = RuleMatcherEditorKind(rule.matcher)
        matcherTypePopup.selectItem(at: matcherKind.index)
        matcherValueField.stringValue = matcherKind.valueText(from: rule.matcher)
        matcherValueField.placeholderString = matcherKind.placeholder

        if case let .runtimeKind(runtimeKind) = rule.matcher {
            runtimeKindPopup.selectItem(withTitle: runtimeKind.rawValue)
        } else {
            runtimeKindPopup.selectItem(withTitle: RuntimeKind.unknown.rawValue)
        }
        runtimeKindPopup.isHidden = !matcherKind.usesRuntimePopup

        actionPopup.selectItem(withTitle: rule.action.title)
        triggerPopup.selectItem(withTitle: rule.trigger.kind.title)
    }

    private func clearForm() {
        nameField.stringValue = ""
        matcherTypePopup.selectItem(at: 0)
        matcherValueField.stringValue = ""
        matcherValueField.placeholderString = RuleMatcherEditorKind.exactName.placeholder
        runtimeKindPopup.selectItem(withTitle: RuntimeKind.unknown.rawValue)
        runtimeKindPopup.isHidden = true
        actionPopup.selectItem(withTitle: RuleActionKind.notify.title)
        triggerPopup.selectItem(withTitle: RuleTriggerKind.manual.title)
        cooldownField.stringValue = "30"
        enabledButton.state = .off
        dryRunButton.state = .on
        confirmButton.state = .on
        requiresSelectionButton.state = .on
        blockForegroundButton.state = .on
        hiddenOnlyButton.state = .off
    }

    private func updateDraftAndPreview() {
        guard let draftRule = makeDraftRule() else {
            self.draftRule = nil
            previewEvaluation = nil
            previewSummaryLabel.stringValue = "Complete the rule fields to preview matches."
            previewTableView.reloadData()
            return
        }

        self.draftRule = draftRule
        let evaluation = rulesCoordinator.preview(for: draftRule)
        previewEvaluation = evaluation

        let projectedBytes = evaluation.matches.reduce(into: Int64(0)) { partialResult, match in
            partialResult += match.projectedFootprintBytes ?? 0
        }
        let projectedText = evaluation.matches.isEmpty ? "0 B" : formatBytes(projectedBytes)
        previewSummaryLabel.stringValue = "\(evaluation.matches.count) match(es) • intended action \(draftRule.action.title) • projected reclaim \(projectedText)"
        previewTableView.reloadData()
    }

    private func makeDraftRule() -> KillRule? {
        let matcherKind = RuleMatcherEditorKind.allCases[safe: matcherTypePopup.indexOfSelectedItem] ?? .exactName
        guard let matcher = matcherKind.makeMatcher(
            rawValue: matcherValueField.stringValue,
            runtimeKindRawValue: runtimeKindPopup.titleOfSelectedItem ?? RuntimeKind.unknown.rawValue
        ) else {
            return nil
        }

        let action = RuleActionKind.allCases.first(where: { $0.title == actionPopup.titleOfSelectedItem }) ?? .notify
        let triggerKind = RuleTriggerKind.allCases.first(where: { $0.title == triggerPopup.titleOfSelectedItem }) ?? .manual
        let cooldownSeconds = TimeInterval(Int(cooldownField.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)) ?? 30)

        return KillRule(
            id: selectedRuleID ?? UUID(),
            name: nameField.stringValue.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                ? "Untitled Rule"
                : nameField.stringValue.trimmingCharacters(in: .whitespacesAndNewlines),
            enabled: enabledButton.state == .on,
            matcher: matcher,
            action: action,
            safeguards: RuleSafeguards(
                confirmBeforeAction: confirmButton.state == .on,
                dryRunOnly: dryRunButton.state == .on,
                requiresSelection: requiresSelectionButton.state == .on,
                cooldownSeconds: cooldownSeconds,
                blockForegroundApp: blockForegroundButton.state == .on,
                hiddenOnly: hiddenOnlyButton.state == .on
            ),
            trigger: RuleTrigger(kind: triggerKind)
        )
    }

    private func checkboxStack() -> NSView {
        let stack = NSStackView(views: [
            enabledButton,
            dryRunButton,
            confirmButton,
            requiresSelectionButton,
            blockForegroundButton,
            hiddenOnlyButton
        ])
        stack.orientation = .vertical
        stack.alignment = .leading
        stack.spacing = 6
        return stack
    }

    private func makeLabeledRow(title: String, view: NSView) -> NSView {
        let label = NSTextField(labelWithString: title)
        label.font = .systemFont(ofSize: 11, weight: .semibold)
        label.textColor = .secondaryLabelColor
        let stack = NSStackView(views: [label, view])
        stack.orientation = .vertical
        stack.alignment = .leading
        stack.spacing = 4
        return stack
    }

    @objc
    private func addRule() {
        let rule = rulesCoordinator.addRule()
        selectRule(with: rule.id, updateSelection: false)
    }

    @objc
    private func deleteRule() {
        guard let selectedRuleID else {
            return
        }
        rulesCoordinator.deleteRule(id: selectedRuleID)
    }

    @objc
    private func saveRule() {
        guard let draftRule else {
            return
        }
        rulesCoordinator.save(rule: draftRule)
        selectedRuleID = draftRule.id
    }

    @objc
    private func formControlChanged() {
        let matcherKind = RuleMatcherEditorKind.allCases[safe: matcherTypePopup.indexOfSelectedItem] ?? .exactName
        matcherValueField.placeholderString = matcherKind.placeholder
        runtimeKindPopup.isHidden = !matcherKind.usesRuntimePopup
        updateDraftAndPreview()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }
}

extension RulesWorkspaceViewController: NSTableViewDataSource, NSTableViewDelegate {
    func numberOfRows(in tableView: NSTableView) -> Int {
        if tableView === rulesTableView {
            return rulesCoordinator.rules.count
        }
        if tableView === previewTableView {
            return previewEvaluation?.matches.count ?? 0
        }
        return rulesCoordinator.auditEntries.count
    }

    func tableViewSelectionDidChange(_ notification: Notification) {
        guard notification.object as? NSTableView === rulesTableView else {
            return
        }
        let row = rulesTableView.selectedRow
        guard rulesCoordinator.rules.indices.contains(row) else {
            return
        }
        selectRule(with: rulesCoordinator.rules[row].id, updateSelection: false)
    }

    func tableView(_ tableView: NSTableView, viewFor tableColumn: NSTableColumn?, row: Int) -> NSView? {
        guard let identifier = tableColumn?.identifier.rawValue else {
            return nil
        }

        if tableView === rulesTableView {
            let rule = rulesCoordinator.rules[row]
            return makeCell(
                text: rule.enabled ? rule.name : "\(rule.name) (disabled)",
                tooltip: "\(rule.action.title) • \(rule.trigger.kind.title)"
            )
        }

        if tableView === previewTableView, let match = previewEvaluation?.matches[row], let draftRule {
            switch identifier {
            case "matchName":
                return makeCell(text: match.displayName, tooltip: match.stableKey)
            case "matchPID":
                return makeCell(text: String(match.pid), tooltip: nil, alignment: .right, monospaced: true)
            case "matchAction":
                return makeCell(text: draftRule.action.title, tooltip: nil)
            case "matchFootprint":
                return makeCell(text: formatBytes(match.projectedFootprintBytes), tooltip: nil, alignment: .right, monospaced: true)
            case "matchReason":
                return makeCell(text: match.reasons.joined(separator: " "), tooltip: match.reasons.joined(separator: "\n"))
            default:
                return nil
            }
        }

        let entry = rulesCoordinator.auditEntries[row]
        switch identifier {
        case "auditTime":
            return makeCell(text: listTimestampFormatter.string(from: entry.timestamp), tooltip: nil, monospaced: true)
        case "auditRule":
            return makeCell(text: entry.ruleName ?? entry.source.capitalized, tooltip: entry.ruleID?.uuidString)
        case "auditTarget":
            return makeCell(text: entry.targetDisplayName, tooltip: entry.targetStableKey)
        case "auditAction":
            return makeCell(text: entry.requestedAction.title, tooltip: entry.trigger?.title)
        case "auditResult":
            return makeCell(text: entry.result.rawValue.capitalized, tooltip: nil)
        case "auditDetail":
            return makeCell(text: entry.detail, tooltip: entry.detail)
        default:
            return nil
        }
    }

    private func makeCell(
        text: String,
        tooltip: String?,
        alignment: NSTextAlignment = .left,
        monospaced: Bool = false
    ) -> NSView {
        let cell = NSTableCellView(frame: .zero)
        let label = NSTextField(labelWithString: text)
        label.translatesAutoresizingMaskIntoConstraints = false
        label.lineBreakMode = .byTruncatingMiddle
        label.alignment = alignment
        label.toolTip = tooltip
        label.font = monospaced
            ? .monospacedSystemFont(ofSize: 12, weight: .regular)
            : .systemFont(ofSize: 12, weight: .regular)
        cell.addSubview(label)

        NSLayoutConstraint.activate([
            label.leadingAnchor.constraint(equalTo: cell.leadingAnchor, constant: 6),
            label.trailingAnchor.constraint(equalTo: cell.trailingAnchor, constant: -6),
            label.centerYAnchor.constraint(equalTo: cell.centerYAnchor)
        ])

        return cell
    }
}

enum RuleMatcherEditorKind: CaseIterable {
    case exactName
    case regexName
    case bundleIdentifier
    case executablePathContains
    case runtimeKind
    case minimumFootprintBytes
    case ancestorNameContains

    init(_ matcher: RuleMatcher) {
        switch matcher {
        case .exactName:
            self = .exactName
        case .regexName:
            self = .regexName
        case .bundleIdentifier:
            self = .bundleIdentifier
        case .executablePathContains:
            self = .executablePathContains
        case .runtimeKind:
            self = .runtimeKind
        case .minimumFootprintBytes:
            self = .minimumFootprintBytes
        case .ancestorNameContains:
            self = .ancestorNameContains
        }
    }

    var index: Int {
        Self.allCases.firstIndex(of: self) ?? 0
    }

    var title: String {
        switch self {
        case .exactName:
            return RuleMatcher.exactName("").title
        case .regexName:
            return RuleMatcher.regexName("").title
        case .bundleIdentifier:
            return RuleMatcher.bundleIdentifier("").title
        case .executablePathContains:
            return RuleMatcher.executablePathContains("").title
        case .runtimeKind:
            return RuleMatcher.runtimeKind(.unknown).title
        case .minimumFootprintBytes:
            return RuleMatcher.minimumFootprintBytes(0).title
        case .ancestorNameContains:
            return RuleMatcher.ancestorNameContains("").title
        }
    }

    var placeholder: String {
        switch self {
        case .exactName:
            return "Browser Helper"
        case .regexName:
            return ".*Helper.*"
        case .bundleIdentifier:
            return "com.example.app"
        case .executablePathContains:
            return "/Applications/Browser.app"
        case .runtimeKind:
            return "Select a runtime kind"
        case .minimumFootprintBytes:
            return "120 MB"
        case .ancestorNameContains:
            return "Terminal"
        }
    }

    var usesRuntimePopup: Bool {
        self == .runtimeKind
    }

    func valueText(from matcher: RuleMatcher) -> String {
        switch matcher {
        case let .exactName(value),
             let .regexName(value),
             let .bundleIdentifier(value),
             let .executablePathContains(value),
             let .ancestorNameContains(value):
            return value
        case let .minimumFootprintBytes(value):
            return String(value)
        case .runtimeKind:
            return ""
        }
    }

    func makeMatcher(rawValue: String, runtimeKindRawValue: String) -> RuleMatcher? {
        let trimmedValue = rawValue.trimmingCharacters(in: .whitespacesAndNewlines)

        switch self {
        case .exactName:
            return trimmedValue.isEmpty ? nil : .exactName(trimmedValue)
        case .regexName:
            return trimmedValue.isEmpty ? nil : .regexName(trimmedValue)
        case .bundleIdentifier:
            return trimmedValue.isEmpty ? nil : .bundleIdentifier(trimmedValue)
        case .executablePathContains:
            return trimmedValue.isEmpty ? nil : .executablePathContains(trimmedValue)
        case .runtimeKind:
            return RuntimeKind(rawValue: runtimeKindRawValue).map(RuleMatcher.runtimeKind)
        case .minimumFootprintBytes:
            return parseByteValue(trimmedValue).map(RuleMatcher.minimumFootprintBytes)
        case .ancestorNameContains:
            return trimmedValue.isEmpty ? nil : .ancestorNameContains(trimmedValue)
        }
    }

    private func parseByteValue(_ rawValue: String) -> Int64? {
        let trimmed = rawValue.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            return nil
        }

        let tokens = trimmed.lowercased().split(separator: " ")
        guard let firstToken = tokens.first, let numericValue = Double(firstToken) else {
            return Int64(trimmed)
        }

        let multiplier: Double
        switch tokens.dropFirst().first ?? "" {
        case "kb":
            multiplier = 1_024
        case "mb":
            multiplier = 1_048_576
        case "gb":
            multiplier = 1_073_741_824
        default:
            multiplier = 1
        }

        return Int64((numericValue * multiplier).rounded())
    }
}
