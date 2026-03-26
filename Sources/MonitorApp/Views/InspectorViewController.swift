import AppKit
import MonitorCore

final class InspectorViewController: NSViewController {
    weak var delegate: InspectorViewControllerDelegate?

    private let titleLabel = NSTextField(labelWithString: "")
    private let subtitleLabel = NSTextField(labelWithString: "")
    private let copyPathButton = NSButton(title: "Copy Path", target: nil, action: nil)
    private let copyCommandLineButton = NSButton(title: "Copy Command", target: nil, action: nil)
    private lazy var notifyButton = makeActionButton(title: RuleActionKind.notify.title, action: #selector(triggerNotify))
    private lazy var quitButton = makeActionButton(title: RuleActionKind.quit.title, action: #selector(triggerQuit))
    private lazy var forceQuitButton = makeActionButton(title: RuleActionKind.forceQuit.title, action: #selector(triggerForceQuit))
    private lazy var terminateButton = makeActionButton(title: RuleActionKind.terminate.title, action: #selector(triggerTerminate))
    private lazy var killTreeButton = makeActionButton(title: RuleActionKind.killTree.title, action: #selector(triggerKillTree))

    private let processTreeLabel: NSTextField = {
        let label = NSTextField(labelWithString: "Process Tree")
        label.font = .systemFont(ofSize: 11, weight: .semibold)
        label.textColor = .secondaryLabelColor
        return label
    }()
    private let processTreeView = InspectorTreeView()

    private let memberSummaryView = InspectorFieldView(title: "Selection Summary")
    private let inclusiveFootprintView = InspectorFieldView(title: "Inclusive Footprint")
    private let inclusiveResidentView = InspectorFieldView(title: "Inclusive Resident")
    private let inclusiveCPUView = InspectorFieldView(title: "Inclusive CPU")
    private let exclusiveFootprintView = InspectorFieldView(title: "Exclusive Footprint")
    private let exclusiveResidentView = InspectorFieldView(title: "Exclusive Resident")
    private let exclusiveCPUView = InspectorFieldView(title: "Exclusive CPU")
    private let representativeRootView = InspectorFieldView(title: "Representative Root")
    private let groupingExplanationView = InspectorFieldView(title: "Grouping Explanation")
    private let executablePathView = InspectorFieldView(title: "Executable Path")
    private let bundleIdentifierView = InspectorFieldView(title: "Bundle Identifier")
    private let parentPIDView = InspectorFieldView(title: "Parent PID")
    private let launchTimeView = InspectorFieldView(title: "Launch Time")
    private let rawNameView = InspectorFieldView(title: "Raw Name")
    private let namingConfidenceView = InspectorFieldView(title: "Naming Confidence")
    private let commandLineView = InspectorFieldView(title: "Command Line")
    private let workingDirectoryView = InspectorFieldView(title: "Current Working Directory")
    private let detailScrollView = NSScrollView()
    private let detailDocumentView = NSView(frame: .zero)
    private lazy var watchToggleButton = makeActionButton(title: "Watch", action: #selector(toggleWatch))
    private let diffSummaryView = InspectorFieldView(title: "Snapshot Diff")

    override func loadView() {
        view = NSView(frame: .zero)
        view.wantsLayer = true
        view.layer?.backgroundColor = NSColor.windowBackgroundColor.cgColor

        titleLabel.font = .systemFont(ofSize: 18, weight: .semibold)
        subtitleLabel.font = .systemFont(ofSize: 12, weight: .regular)
        subtitleLabel.textColor = .secondaryLabelColor

        copyPathButton.target = self
        copyPathButton.action = #selector(copyPath)

        copyCommandLineButton.target = self
        copyCommandLineButton.action = #selector(copyCommandLine)

        let actionsStack = NSStackView(views: [copyPathButton, copyCommandLineButton, watchToggleButton])
        actionsStack.orientation = .horizontal
        actionsStack.spacing = 8
        actionsStack.alignment = .centerY

        let destructiveActionsStack = NSStackView(views: [
            notifyButton,
            quitButton,
            forceQuitButton,
            terminateButton,
            killTreeButton
        ])
        destructiveActionsStack.orientation = .horizontal
        destructiveActionsStack.alignment = .centerY
        destructiveActionsStack.distribution = .fillEqually
        destructiveActionsStack.spacing = 6

        let metricsStack = NSStackView(views: [
            inclusiveFootprintView,
            inclusiveResidentView,
            inclusiveCPUView
        ])
        metricsStack.orientation = .vertical
        metricsStack.spacing = 10

        let stickyHeaderStack = NSStackView(views: [
            titleLabel,
            subtitleLabel,
            actionsStack,
            destructiveActionsStack,
            memberSummaryView,
            metricsStack
        ])
        stickyHeaderStack.orientation = .vertical
        stickyHeaderStack.spacing = 12
        stickyHeaderStack.translatesAutoresizingMaskIntoConstraints = false

        let detailStack = NSStackView(views: [
            processTreeLabel,
            processTreeView,
            exclusiveFootprintView,
            exclusiveResidentView,
            exclusiveCPUView,
            representativeRootView,
            groupingExplanationView,
            executablePathView,
            bundleIdentifierView,
            parentPIDView,
            launchTimeView,
            rawNameView,
            namingConfidenceView,
            commandLineView,
            workingDirectoryView,
            diffSummaryView
        ])
        detailStack.orientation = .vertical
        detailStack.spacing = 12
        detailStack.translatesAutoresizingMaskIntoConstraints = false

        let divider = NSBox()
        divider.boxType = .separator
        divider.translatesAutoresizingMaskIntoConstraints = false

        detailDocumentView.translatesAutoresizingMaskIntoConstraints = false
        detailDocumentView.addSubview(detailStack)

        processTreeView.delegate = self

        detailScrollView.documentView = detailDocumentView
        detailScrollView.hasVerticalScroller = true
        detailScrollView.autohidesScrollers = false
        detailScrollView.drawsBackground = false
        detailScrollView.borderType = .noBorder
        detailScrollView.translatesAutoresizingMaskIntoConstraints = false

        view.addSubview(stickyHeaderStack)
        view.addSubview(divider)
        view.addSubview(detailScrollView)

        detailScrollView.setContentCompressionResistancePriority(.defaultLow, for: .vertical)
        detailScrollView.setContentHuggingPriority(.defaultLow, for: .vertical)
        stickyHeaderStack.setContentCompressionResistancePriority(.required, for: .vertical)

        NSLayoutConstraint.activate([
            stickyHeaderStack.topAnchor.constraint(equalTo: view.topAnchor, constant: 18),
            stickyHeaderStack.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 18),
            stickyHeaderStack.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -18),

            divider.topAnchor.constraint(equalTo: stickyHeaderStack.bottomAnchor, constant: 14),
            divider.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 18),
            divider.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -18),

            detailScrollView.topAnchor.constraint(equalTo: divider.bottomAnchor, constant: 12),
            detailScrollView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            detailScrollView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            detailScrollView.bottomAnchor.constraint(equalTo: view.bottomAnchor),

            detailStack.topAnchor.constraint(equalTo: detailDocumentView.topAnchor, constant: 6),
            detailStack.leadingAnchor.constraint(equalTo: detailDocumentView.leadingAnchor, constant: 18),
            detailStack.trailingAnchor.constraint(equalTo: detailDocumentView.trailingAnchor, constant: -18),
            detailStack.bottomAnchor.constraint(equalTo: detailDocumentView.bottomAnchor, constant: -18),
            detailDocumentView.widthAnchor.constraint(equalTo: detailScrollView.contentView.widthAnchor)
        ])
    }

    func render(_ model: InspectorModel) {
        titleLabel.stringValue = model.title
        subtitleLabel.stringValue = model.subtitle
        [notifyButton, quitButton, forceQuitButton, terminateButton, killTreeButton].forEach { button in
            button.isEnabled = model.actionsEnabled
        }
        memberSummaryView.value = model.memberSummary
        inclusiveFootprintView.value = model.inclusiveFootprint
        inclusiveResidentView.value = model.inclusiveResident
        inclusiveCPUView.value = model.inclusiveCPU
        exclusiveFootprintView.value = model.exclusiveFootprint
        exclusiveResidentView.value = model.exclusiveResident
        exclusiveCPUView.value = model.exclusiveCPU
        representativeRootView.value = model.representativeRoot
        groupingExplanationView.value = model.groupingExplanation
        executablePathView.value = model.executablePath
        bundleIdentifierView.value = model.bundleIdentifier
        parentPIDView.value = model.parentPID
        launchTimeView.value = model.launchTime
        rawNameView.value = model.rawName
        namingConfidenceView.value = model.namingConfidence
        commandLineView.value = displayValue(for: model.commandLine)
        workingDirectoryView.value = displayValue(for: model.currentWorkingDirectory)
        copyPathButton.isEnabled = model.copyPathValue != nil
        copyCommandLineButton.isEnabled = model.copyCommandLineValue != nil
        watchToggleButton.isHidden = !model.watchToggleEnabled
        watchToggleButton.title = model.isWatched ? "Unwatch" : "Watch"
        if let diff = model.diffSummary {
            diffSummaryView.isHidden = false
            var lines: [String] = []
            lines.append("\(diff.historySpan)")
            if diff.addedCount > 0 { lines.append("+\(diff.addedCount) new") }
            if diff.removedCount > 0 { lines.append("-\(diff.removedCount) exited") }
            for (name, delta) in diff.topGrowth.prefix(3) {
                lines.append("\(name): \(delta)")
            }
            diffSummaryView.value = lines.joined(separator: "\n")
        } else {
            diffSummaryView.isHidden = true
        }
        if let tree = model.processTree {
            processTreeLabel.isHidden = false
            processTreeView.isHidden = false
            processTreeView.update(tree: tree)
        } else {
            processTreeLabel.isHidden = true
            processTreeView.isHidden = true
            processTreeView.update(tree: nil)
        }
        representedObject = model
    }

    private func makeActionButton(title: String, action: Selector) -> NSButton {
        let button = NSButton(title: title, target: self, action: action)
        button.bezelStyle = .rounded
        return button
    }

    private func displayValue(for state: InspectorContextState) -> String {
        switch state {
        case let .value(value):
            return value
        case let .unavailable(reason):
            return reason
        case .loading:
            return "Loading…"
        }
    }

    @objc
    private func copyPath() {
        delegate?.inspectorViewControllerDidRequestCopyPath(self)
    }

    @objc
    private func copyCommandLine() {
        delegate?.inspectorViewControllerDidRequestCopyCommandLine(self)
    }

    @objc
    private func triggerNotify() {
        delegate?.inspectorViewController(self, didRequestAction: .notify)
    }

    @objc
    private func triggerQuit() {
        delegate?.inspectorViewController(self, didRequestAction: .quit)
    }

    @objc
    private func triggerForceQuit() {
        delegate?.inspectorViewController(self, didRequestAction: .forceQuit)
    }

    @objc
    private func triggerTerminate() {
        delegate?.inspectorViewController(self, didRequestAction: .terminate)
    }

    @objc
    private func triggerKillTree() {
        delegate?.inspectorViewController(self, didRequestAction: .killTree)
    }

    @objc
    private func toggleWatch() {
        delegate?.inspectorViewControllerDidRequestToggleWatch(self)
    }
}

extension InspectorViewController: InspectorTreeViewDelegate {
    func inspectorTreeView(_ view: InspectorTreeView, didSelectProcessWithStableKey stableKey: String) {
        delegate?.inspectorViewController(self, didSelectTreeProcessWithStableKey: stableKey)
    }
}

@MainActor
protocol InspectorTreeViewDelegate: AnyObject {
    func inspectorTreeView(_ view: InspectorTreeView, didSelectProcessWithStableKey stableKey: String)
}

final class InspectorTreeView: NSView {
    weak var delegate: InspectorTreeViewDelegate?

    private struct FlattenedRow {
        var node: InspectorTreeNode
        var depth: Int
        var isLast: Bool
        var prefixChars: String
    }

    private var flattenedRows: [FlattenedRow] = []
    private var rowViews: [NSView] = []
    private let stackView = NSStackView()

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        setup()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    private func setup() {
        stackView.orientation = .vertical
        stackView.spacing = 0
        stackView.alignment = .leading
        stackView.translatesAutoresizingMaskIntoConstraints = false
        addSubview(stackView)
        NSLayoutConstraint.activate([
            stackView.topAnchor.constraint(equalTo: topAnchor),
            stackView.leadingAnchor.constraint(equalTo: leadingAnchor),
            stackView.trailingAnchor.constraint(equalTo: trailingAnchor),
            stackView.bottomAnchor.constraint(equalTo: bottomAnchor)
        ])
    }

    func update(tree: [InspectorTreeNode]?) {
        flattenedRows = []
        if let tree {
            for (index, node) in tree.enumerated() {
                let isLast = index == tree.count - 1
                flattenRows(node: node, depth: 0, isLast: isLast, ancestorIsLast: [])
            }
        }
        rebuildRowViews()
    }

    private func flattenRows(node: InspectorTreeNode, depth: Int, isLast: Bool, ancestorIsLast: [Bool]) {
        let prefixChars = buildPrefixChars(depth: depth, isLast: isLast, ancestorIsLast: ancestorIsLast)
        flattenedRows.append(FlattenedRow(node: node, depth: depth, isLast: isLast, prefixChars: prefixChars))
        for (index, child) in node.children.enumerated() {
            let childIsLast = index == node.children.count - 1
            flattenRows(node: child, depth: depth + 1, isLast: childIsLast, ancestorIsLast: ancestorIsLast + [isLast])
        }
    }

    private func buildPrefixChars(depth: Int, isLast: Bool, ancestorIsLast: [Bool]) -> String {
        guard depth > 0 else { return "" }
        var prefix = ""
        for ancestorLast in ancestorIsLast {
            prefix += ancestorLast ? "   " : "\u{2502}  "
        }
        prefix += isLast ? "\u{2514}\u{2500} " : "\u{251C}\u{2500} "
        return prefix
    }

    private func rebuildRowViews() {
        for view in rowViews {
            view.removeFromSuperview()
        }
        stackView.arrangedSubviews.forEach { stackView.removeArrangedSubview($0); $0.removeFromSuperview() }
        rowViews = []

        for (rowIndex, row) in flattenedRows.enumerated() {
            let rowView = makeRowView(row: row, rowIndex: rowIndex)
            rowViews.append(rowView)
            stackView.addArrangedSubview(rowView)
            rowView.widthAnchor.constraint(equalTo: stackView.widthAnchor).isActive = true
        }
    }

    private func makeRowView(row: FlattenedRow, rowIndex: Int) -> NSView {
        let container = NSView()
        container.translatesAutoresizingMaskIntoConstraints = false

        if row.node.isSelected {
            let backgroundView = NSView()
            backgroundView.wantsLayer = true
            backgroundView.layer?.backgroundColor = NSColor.controlAccentColor.withAlphaComponent(0.15).cgColor
            backgroundView.layer?.cornerRadius = 4
            backgroundView.translatesAutoresizingMaskIntoConstraints = false
            container.addSubview(backgroundView)
            NSLayoutConstraint.activate([
                backgroundView.topAnchor.constraint(equalTo: container.topAnchor, constant: 1),
                backgroundView.leadingAnchor.constraint(equalTo: container.leadingAnchor, constant: 2),
                backgroundView.trailingAnchor.constraint(equalTo: container.trailingAnchor, constant: -2),
                backgroundView.bottomAnchor.constraint(equalTo: container.bottomAnchor, constant: -1)
            ])
        }

        let font = NSFont.monospacedSystemFont(ofSize: 11, weight: .regular)

        let prefixLabel = NSTextField(labelWithString: row.prefixChars)
        prefixLabel.font = font
        prefixLabel.textColor = .tertiaryLabelColor
        prefixLabel.setContentHuggingPriority(.required, for: .horizontal)
        prefixLabel.setContentCompressionResistancePriority(.required, for: .horizontal)

        let nameLabel = NSTextField(labelWithString: row.node.displayName)
        nameLabel.font = font
        nameLabel.textColor = row.node.isSelected ? .controlAccentColor : .labelColor
        nameLabel.lineBreakMode = .byTruncatingTail
        nameLabel.setContentHuggingPriority(.defaultLow, for: .horizontal)
        nameLabel.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)

        let pidLabel = NSTextField(labelWithString: " (\(row.node.pid))")
        pidLabel.font = font
        pidLabel.textColor = .secondaryLabelColor
        pidLabel.setContentHuggingPriority(.required, for: .horizontal)
        pidLabel.setContentCompressionResistancePriority(.required, for: .horizontal)

        let rowStack = NSStackView(views: [prefixLabel, nameLabel, pidLabel])
        rowStack.orientation = .horizontal
        rowStack.spacing = 0
        rowStack.alignment = .centerY
        rowStack.translatesAutoresizingMaskIntoConstraints = false
        container.addSubview(rowStack)

        NSLayoutConstraint.activate([
            container.heightAnchor.constraint(equalToConstant: 20),
            rowStack.topAnchor.constraint(equalTo: container.topAnchor),
            rowStack.leadingAnchor.constraint(equalTo: container.leadingAnchor, constant: 4),
            rowStack.trailingAnchor.constraint(equalTo: container.trailingAnchor, constant: -4),
            rowStack.bottomAnchor.constraint(equalTo: container.bottomAnchor)
        ])

        let stableKey = row.node.stableKey
        let clickGesture = NSClickGestureRecognizer(target: self, action: #selector(handleRowClick(_:)))
        container.addGestureRecognizer(clickGesture)
        container.identifier = NSUserInterfaceItemIdentifier(stableKey)

        return container
    }

    @objc
    private func handleRowClick(_ gesture: NSClickGestureRecognizer) {
        guard let view = gesture.view,
              let stableKey = view.identifier?.rawValue else { return }
        delegate?.inspectorTreeView(self, didSelectProcessWithStableKey: stableKey)
    }
}

final class InspectorFieldView: NSView {
    private let titleLabel = NSTextField(labelWithString: "")
    private let valueLabel = NSTextField(wrappingLabelWithString: "")

    var value: String = "" {
        didSet {
            valueLabel.stringValue = value
        }
    }

    init(title: String) {
        super.init(frame: .zero)

        titleLabel.stringValue = title
        titleLabel.font = .systemFont(ofSize: 11, weight: .semibold)
        titleLabel.textColor = .secondaryLabelColor
        valueLabel.font = .systemFont(ofSize: 12, weight: .regular)
        valueLabel.maximumNumberOfLines = 0
        valueLabel.lineBreakMode = .byWordWrapping

        let stack = NSStackView(views: [titleLabel, valueLabel])
        stack.orientation = .vertical
        stack.spacing = 4
        stack.translatesAutoresizingMaskIntoConstraints = false
        addSubview(stack)

        NSLayoutConstraint.activate([
            stack.topAnchor.constraint(equalTo: topAnchor),
            stack.leadingAnchor.constraint(equalTo: leadingAnchor),
            stack.trailingAnchor.constraint(equalTo: trailingAnchor),
            stack.bottomAnchor.constraint(equalTo: bottomAnchor)
        ])
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }
}
