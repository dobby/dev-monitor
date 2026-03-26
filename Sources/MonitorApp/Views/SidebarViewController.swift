import AppKit
import MonitorCore

final class SidebarViewController: NSViewController {
    weak var delegate: SidebarViewControllerDelegate?

    private(set) var filterState = ProcessFilterState()
    private(set) var sortField: ProcessSortField = .cpu

    // MARK: - Controls

    private let systemProcessToggle = NSSwitch()
    private let sortPopup = NSPopUpButton()

    // Runtime kind pill buttons keyed by RuntimeKind
    private var runtimePills: [RuntimeKind: NSButton] = [:]

    // Threshold steppers and display fields
    private let cpuStepper = NSStepper()
    private let cpuValueField = NSTextField(labelWithString: "0")
    private let memStepper = NSStepper()
    private let memValueField = NSTextField(labelWithString: "0")

    // MARK: - Layout

    override func loadView() {
        let rootView = NSVisualEffectView(frame: .zero)
        rootView.material = .sidebar
        rootView.blendingMode = .behindWindow
        rootView.state = .active
        view = rootView

        // --- App header ---
        let symbolImage = NSImage(
            systemSymbolName: "gauge.with.dots.needle.67percent",
            accessibilityDescription: "Dev Monitor"
        ) ?? NSImage()
        symbolImage.size = NSSize(width: 18, height: 18)

        let symbolView = NSImageView(image: symbolImage)
        symbolView.contentTintColor = .controlAccentColor
        symbolView.translatesAutoresizingMaskIntoConstraints = false

        let symbolBubble = NSView(frame: .zero)
        symbolBubble.wantsLayer = true
        symbolBubble.layer?.cornerRadius = 12
        symbolBubble.layer?.backgroundColor = NSColor.controlAccentColor.withAlphaComponent(0.12).cgColor
        symbolBubble.translatesAutoresizingMaskIntoConstraints = false
        symbolBubble.addSubview(symbolView)

        let appTitleLabel = NSTextField(labelWithString: "Dev Monitor")
        appTitleLabel.font = .systemFont(ofSize: 17, weight: .semibold)

        let appSubtitleLabel = NSTextField(labelWithString: "Developer-focused live process monitoring")
        appSubtitleLabel.font = .systemFont(ofSize: 12, weight: .regular)
        appSubtitleLabel.textColor = .secondaryLabelColor

        let titleStack = NSStackView(views: [appTitleLabel, appSubtitleLabel])
        titleStack.orientation = .vertical
        titleStack.alignment = .leading
        titleStack.spacing = 3

        let headerStack = NSStackView(views: [symbolBubble, titleStack])
        headerStack.orientation = .horizontal
        headerStack.alignment = .centerY
        headerStack.spacing = 12
        headerStack.translatesAutoresizingMaskIntoConstraints = false

        // --- Visibility section ---
        let visibilityCard = buildVisibilityCard()

        // --- Runtime Filters section ---
        let runtimeCard = buildRuntimeFiltersCard()

        // --- Thresholds section ---
        let thresholdsCard = buildThresholdsCard()

        // --- Sort By section ---
        let sortCard = buildSortCard()

        // --- Scroll view wrapping the filter cards ---
        let filterContentStack = NSStackView(views: [visibilityCard, runtimeCard, thresholdsCard, sortCard])
        filterContentStack.orientation = .vertical
        filterContentStack.spacing = 10
        filterContentStack.translatesAutoresizingMaskIntoConstraints = false

        let scrollContainer = NSView(frame: .zero)
        scrollContainer.translatesAutoresizingMaskIntoConstraints = false
        scrollContainer.addSubview(filterContentStack)

        NSLayoutConstraint.activate([
            filterContentStack.topAnchor.constraint(equalTo: scrollContainer.topAnchor),
            filterContentStack.leadingAnchor.constraint(equalTo: scrollContainer.leadingAnchor),
            filterContentStack.trailingAnchor.constraint(equalTo: scrollContainer.trailingAnchor),
            filterContentStack.bottomAnchor.constraint(lessThanOrEqualTo: scrollContainer.bottomAnchor)
        ])

        // --- Top-level content stack ---
        let contentStack = NSStackView(views: [headerStack, scrollContainer])
        contentStack.orientation = .vertical
        contentStack.spacing = 14
        contentStack.translatesAutoresizingMaskIntoConstraints = false

        view.addSubview(contentStack)

        NSLayoutConstraint.activate([
            symbolBubble.widthAnchor.constraint(equalToConstant: 40),
            symbolBubble.heightAnchor.constraint(equalToConstant: 40),
            symbolView.centerXAnchor.constraint(equalTo: symbolBubble.centerXAnchor),
            symbolView.centerYAnchor.constraint(equalTo: symbolBubble.centerYAnchor),

            contentStack.topAnchor.constraint(equalTo: view.topAnchor, constant: 20),
            contentStack.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 14),
            contentStack.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -14),
            contentStack.bottomAnchor.constraint(lessThanOrEqualTo: view.bottomAnchor, constant: -20),

            scrollContainer.widthAnchor.constraint(equalTo: contentStack.widthAnchor)
        ])
    }

    // MARK: - Section builders

    private func makeSectionLabel(_ title: String) -> NSTextField {
        let label = NSTextField(labelWithString: title)
        label.font = .systemFont(ofSize: 11, weight: .semibold)
        label.textColor = .secondaryLabelColor
        return label
    }

    private func makeSectionCard(containing innerStack: NSStackView) -> NSView {
        let card = NSView(frame: .zero)
        card.wantsLayer = true
        card.layer?.cornerRadius = 16
        card.layer?.backgroundColor = NSColor.controlBackgroundColor.withAlphaComponent(0.78).cgColor
        card.layer?.borderColor = NSColor.separatorColor.withAlphaComponent(0.18).cgColor
        card.layer?.borderWidth = 1
        card.translatesAutoresizingMaskIntoConstraints = false

        innerStack.translatesAutoresizingMaskIntoConstraints = false
        card.addSubview(innerStack)

        NSLayoutConstraint.activate([
            innerStack.topAnchor.constraint(equalTo: card.topAnchor, constant: 12),
            innerStack.leadingAnchor.constraint(equalTo: card.leadingAnchor, constant: 12),
            innerStack.trailingAnchor.constraint(equalTo: card.trailingAnchor, constant: -12),
            innerStack.bottomAnchor.constraint(equalTo: card.bottomAnchor, constant: -12)
        ])

        return card
    }

    private func buildVisibilityCard() -> NSView {
        // Configure toggle
        systemProcessToggle.state = filterState.hideSystemProcesses ? .on : .off
        systemProcessToggle.target = self
        systemProcessToggle.action = #selector(systemToggleChanged(_:))

        let toggleLabel = NSTextField(labelWithString: "Hide System Processes")
        toggleLabel.font = .systemFont(ofSize: 13)

        let rowStack = NSStackView(views: [toggleLabel, systemProcessToggle])
        rowStack.orientation = .horizontal
        rowStack.alignment = .centerY
        rowStack.distribution = .fill
        rowStack.spacing = 8

        // Push toggle to the right
        rowStack.setContentHuggingPriority(.defaultLow, for: .horizontal)
        toggleLabel.setContentHuggingPriority(.defaultLow, for: .horizontal)
        systemProcessToggle.setContentHuggingPriority(.required, for: .horizontal)

        let innerStack = NSStackView(views: [makeSectionLabel("Visibility"), rowStack])
        innerStack.orientation = .vertical
        innerStack.alignment = .leading
        innerStack.spacing = 8

        return makeSectionCard(containing: innerStack)
    }

    private func buildRuntimeFiltersCard() -> NSView {
        // Developer-relevant runtime kinds (excludes .system which is covered by the visibility toggle)
        let pills: [(RuntimeKind, String)] = [
            (.app, "Apps"),
            (.node, "Node"),
            (.java, "Java"),
            (.python, "Python"),
            (.genericCLI, "CLI"),
            (.browserHelper, "Browser")
        ]

        var pillButtons: [NSButton] = []

        for (kind, label) in pills {
            let btn = NSButton(title: label, target: self, action: #selector(runtimePillPressed(_:)))
            btn.setButtonType(.toggle)
            btn.bezelStyle = .roundRect
            btn.font = .systemFont(ofSize: 12, weight: .medium)
            btn.state = filterState.enabledRuntimeKinds.contains(kind) ? .on : .off
            btn.tag = RuntimeKind.allCases.firstIndex(of: kind) ?? 0
            runtimePills[kind] = btn
            pillButtons.append(btn)
        }

        // Two rows of pills (3 per row)
        let row1 = NSStackView(views: Array(pillButtons.prefix(3)))
        row1.orientation = .horizontal
        row1.spacing = 6
        row1.distribution = .fillEqually

        let row2 = NSStackView(views: Array(pillButtons.dropFirst(3)))
        row2.orientation = .horizontal
        row2.spacing = 6
        row2.distribution = .fillEqually

        let innerStack = NSStackView(views: [makeSectionLabel("Runtime Filters"), row1, row2])
        innerStack.orientation = .vertical
        innerStack.alignment = .leading
        innerStack.spacing = 8

        // Make rows fill full width
        NSLayoutConstraint.activate([
            row1.widthAnchor.constraint(equalTo: innerStack.widthAnchor),
            row2.widthAnchor.constraint(equalTo: innerStack.widthAnchor)
        ])

        return makeSectionCard(containing: innerStack)
    }

    private func buildThresholdsCard() -> NSView {
        // CPU stepper
        cpuStepper.minValue = 0
        cpuStepper.maxValue = 100
        cpuStepper.increment = 5
        cpuStepper.doubleValue = filterState.minimumCPUPercent
        cpuStepper.target = self
        cpuStepper.action = #selector(cpuStepperChanged(_:))

        cpuValueField.stringValue = "\(Int(filterState.minimumCPUPercent))"
        cpuValueField.font = .monospacedDigitSystemFont(ofSize: 12, weight: .regular)
        cpuValueField.alignment = .right
        cpuValueField.setContentHuggingPriority(.required, for: .horizontal)

        let cpuLabel = NSTextField(labelWithString: "Min CPU %")
        cpuLabel.font = .systemFont(ofSize: 13)

        let cpuRow = NSStackView(views: [cpuLabel, cpuValueField, cpuStepper])
        cpuRow.orientation = .horizontal
        cpuRow.alignment = .centerY
        cpuRow.spacing = 6
        cpuLabel.setContentHuggingPriority(.defaultLow, for: .horizontal)

        // Memory stepper
        memStepper.minValue = 0
        memStepper.maxValue = 1000
        memStepper.increment = 50
        memStepper.integerValue = filterState.minimumFootprintMB
        memStepper.target = self
        memStepper.action = #selector(memStepperChanged(_:))

        memValueField.stringValue = "\(filterState.minimumFootprintMB)"
        memValueField.font = .monospacedDigitSystemFont(ofSize: 12, weight: .regular)
        memValueField.alignment = .right
        memValueField.setContentHuggingPriority(.required, for: .horizontal)

        let memLabel = NSTextField(labelWithString: "Min Memory MB")
        memLabel.font = .systemFont(ofSize: 13)

        let memRow = NSStackView(views: [memLabel, memValueField, memStepper])
        memRow.orientation = .horizontal
        memRow.alignment = .centerY
        memRow.spacing = 6
        memLabel.setContentHuggingPriority(.defaultLow, for: .horizontal)

        let innerStack = NSStackView(views: [makeSectionLabel("Thresholds"), cpuRow, memRow])
        innerStack.orientation = .vertical
        innerStack.alignment = .leading
        innerStack.spacing = 8

        NSLayoutConstraint.activate([
            cpuRow.widthAnchor.constraint(equalTo: innerStack.widthAnchor),
            memRow.widthAnchor.constraint(equalTo: innerStack.widthAnchor)
        ])

        return makeSectionCard(containing: innerStack)
    }

    private func buildSortCard() -> NSView {
        sortPopup.removeAllItems()
        sortPopup.addItems(withTitles: ["CPU Usage", "Memory", "Name", "PID", "Process Age"])
        sortPopup.target = self
        sortPopup.action = #selector(sortPopupChanged(_:))

        // Select the item matching the initial sortField
        let initialIndex = sortFieldToPopupIndex(sortField)
        sortPopup.selectItem(at: initialIndex)

        let sortLabel = NSTextField(labelWithString: "Sort By")
        sortLabel.font = .systemFont(ofSize: 13)

        let innerStack = NSStackView(views: [makeSectionLabel("Sort By"), sortPopup])
        innerStack.orientation = .vertical
        innerStack.alignment = .leading
        innerStack.spacing = 8

        NSLayoutConstraint.activate([
            sortPopup.widthAnchor.constraint(equalTo: innerStack.widthAnchor)
        ])

        return makeSectionCard(containing: innerStack)
    }

    // MARK: - Actions

    @objc private func systemToggleChanged(_ sender: NSSwitch) {
        notifyFilterChanged()
    }

    @objc private func runtimePillPressed(_ sender: NSButton) {
        notifyFilterChanged()
    }

    @objc private func cpuStepperChanged(_ sender: NSStepper) {
        cpuValueField.stringValue = "\(Int(sender.doubleValue))"
        notifyFilterChanged()
    }

    @objc private func memStepperChanged(_ sender: NSStepper) {
        memValueField.stringValue = "\(sender.integerValue)"
        notifyFilterChanged()
    }

    @objc private func sortPopupChanged(_ sender: NSPopUpButton) {
        sortField = popupIndexToSortField(sender.indexOfSelectedItem)
        delegate?.sidebarViewController(self, didUpdateSort: sortField)
    }

    // MARK: - State helpers

    private func notifyFilterChanged() {
        // Rebuild enabledRuntimeKinds from pill states
        var enabled = Set<RuntimeKind>()
        for (kind, btn) in runtimePills {
            if btn.state == .on {
                enabled.insert(kind)
            }
        }
        // .unknown and .system are not shown as pills; include unknown always,
        // system inclusion is governed by the hide toggle (filtered downstream)
        enabled.insert(.unknown)
        if systemProcessToggle.state == .off {
            // If system processes are not hidden, include .system in the kind set
            enabled.insert(.system)
        }

        filterState = ProcessFilterState(
            hideSystemProcesses: systemProcessToggle.state == .on,
            enabledRuntimeKinds: enabled,
            minimumCPUPercent: cpuStepper.doubleValue,
            minimumFootprintMB: memStepper.integerValue
        )

        delegate?.sidebarViewController(self, didUpdateFilter: filterState)
    }

    private func sortFieldToPopupIndex(_ field: ProcessSortField) -> Int {
        switch field {
        case .cpu:       return 0
        case .footprint: return 1
        case .name:      return 2
        case .pid:       return 3
        case .age:       return 4
        }
    }

    private func popupIndexToSortField(_ index: Int) -> ProcessSortField {
        switch index {
        case 0: return .cpu
        case 1: return .footprint
        case 2: return .name
        case 3: return .pid
        case 4: return .age
        default: return .cpu
        }
    }
}
