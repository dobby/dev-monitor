import AppKit
import MonitorCore

final class ProcessListViewController: NSViewController, NSTableViewDataSource, NSTableViewDelegate, NSSearchFieldDelegate, NSMenuDelegate {
    weak var delegate: ProcessListViewControllerDelegate?

    private let titleLabel = NSTextField(labelWithString: "Processes")
    private let statusLabel = NSTextField(labelWithString: "")
    private let searchField = NSSearchField()
    private let rulesButton = NSButton(title: "Rules", target: nil, action: nil)
    private let pauseButton = NSButton(title: "Pause Refresh", target: nil, action: nil)
    private let footerLabel = NSTextField(labelWithString: "No selection")
    private let tableView = NSTableView()
    private let tableScrollView = NSScrollView()

    private var rows: [ProcessRowModel] = []
    private var visibleTargets: Set<SelectionTarget> = []
    private var visibleSelectedTargets: Set<SelectionTarget> = []
    private var isApplyingSelectionProgrammatically = false
    private var isApplyingSortDescriptorsProgrammatically = false
    private var iconCache: [String: NSImage] = [:]

    private var hasActiveSearchQuery: Bool {
        !searchField.stringValue.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    override func loadView() {
        view = NSView(frame: .zero)
        configureViews()
        configureTable()
        layoutViews()
    }

    func render(_ renderState: ProcessListRenderState) {
        titleLabel.stringValue = renderState.title
        if searchField.stringValue != renderState.searchQuery {
            searchField.stringValue = renderState.searchQuery
        }
        visibleTargets = renderState.visibleTargets
        visibleSelectedTargets = renderState.visibleSelectedTargets
        syncSortDescriptors(for: renderState.sortState)

        let newRows = renderState.content
        let previousStableKeys = rows.map(\.stableKey)
        let newStableKeys = newRows.map(\.stableKey)
        let scrollOrigin = tableScrollView.contentView.bounds.origin

        rows = newRows
        applyTableChanges(from: previousStableKeys, to: newStableKeys)
        restoreFlatSelection()
        restoreScrollOrigin(of: tableScrollView, to: scrollOrigin)

        footerLabel.stringValue = footerText(for: renderState.totals)
        pauseButton.title = renderState.isPaused ? "Resume Refresh" : "Pause Refresh"
        pauseButton.state = renderState.isPaused ? .on : .off

        let timestamp = listTimestampFormatter.string(from: renderState.snapshotTimestamp)
        var statusParts = ["Updated \(timestamp)", "\(renderState.sampledProcessCount) live rows"]
        if renderState.hasPendingPausedUpdate {
            statusParts.append("1 pending refresh")
        }
        statusLabel.stringValue = renderState.statusMessage ?? statusParts.joined(separator: "  •  ")
        statusLabel.invalidateIntrinsicContentSize()
        footerLabel.invalidateIntrinsicContentSize()
        view.layoutSubtreeIfNeeded()
    }

    private func configureViews() {
        titleLabel.font = .systemFont(ofSize: 18, weight: .semibold)

        statusLabel.font = .systemFont(ofSize: 11, weight: .regular)
        statusLabel.textColor = .secondaryLabelColor

        searchField.delegate = self
        searchField.placeholderString = "Search name, path, bundle ID, or PID"

        rulesButton.target = self
        rulesButton.action = #selector(openRulesWorkspace)

        pauseButton.target = self
        pauseButton.action = #selector(togglePause)
        pauseButton.setButtonType(.pushOnPushOff)

        footerLabel.font = .monospacedSystemFont(ofSize: 12, weight: .medium)
    }

    private func configureTable() {
        tableView.headerView = NSTableHeaderView()
        tableView.usesAlternatingRowBackgroundColors = true
        tableView.allowsMultipleSelection = true
        tableView.rowHeight = 32
        tableView.delegate = self
        tableView.dataSource = self
        tableView.columnAutoresizingStyle = .lastColumnOnlyAutoresizingStyle
        configureColumns()

        let contextMenu = NSMenu()
        contextMenu.delegate = self
        tableView.menu = contextMenu

        tableScrollView.documentView = tableView
        tableScrollView.hasVerticalScroller = true
        tableScrollView.borderType = .bezelBorder
        tableScrollView.translatesAutoresizingMaskIntoConstraints = false
    }

    private func configureColumns() {
        let columns: [(identifier: String, title: String, width: CGFloat)] = [
            ("icon", "", 32),
            ("name", "Name", 260),
            ("pid", "PID", 84),
            ("cpu", "CPU", 90),
            ("footprint", "Footprint", 120),
            ("diskRead", "Disk Read", 120),
            ("diskWrite", "Disk Write", 120),
            ("runtime", "Runtime", 50),
            ("age", "Age", 55)
        ]

        for column in columns {
            let tableColumn = NSTableColumn(identifier: NSUserInterfaceItemIdentifier(column.identifier))
            tableColumn.title = column.title
            tableColumn.width = column.width
            tableColumn.minWidth = column.width

            switch column.identifier {
            case "name":
                tableColumn.sortDescriptorPrototype = NSSortDescriptor(key: ProcessSortField.name.rawValue, ascending: true)
            case "pid":
                tableColumn.sortDescriptorPrototype = NSSortDescriptor(key: ProcessSortField.pid.rawValue, ascending: true)
            case "cpu":
                tableColumn.sortDescriptorPrototype = NSSortDescriptor(key: ProcessSortField.cpu.rawValue, ascending: false)
            case "footprint":
                tableColumn.sortDescriptorPrototype = NSSortDescriptor(key: ProcessSortField.footprint.rawValue, ascending: false)
            case "age":
                tableColumn.sortDescriptorPrototype = NSSortDescriptor(key: ProcessSortField.age.rawValue, ascending: true)
            default:
                break
            }

            tableView.addTableColumn(tableColumn)
        }

        tableView.sortDescriptors = [NSSortDescriptor(key: ProcessSortField.footprint.rawValue, ascending: false)]
    }

    private func layoutViews() {
        let controlsStack = NSStackView(views: [titleLabel, searchField, rulesButton, pauseButton])
        controlsStack.orientation = .horizontal
        controlsStack.alignment = .centerY
        controlsStack.spacing = 12
        controlsStack.translatesAutoresizingMaskIntoConstraints = false
        statusLabel.translatesAutoresizingMaskIntoConstraints = false
        footerLabel.translatesAutoresizingMaskIntoConstraints = false

        statusLabel.setContentCompressionResistancePriority(.required, for: .vertical)
        footerLabel.setContentCompressionResistancePriority(.required, for: .vertical)
        tableScrollView.setContentCompressionResistancePriority(.defaultLow, for: .vertical)
        tableScrollView.setContentHuggingPriority(.defaultLow, for: .vertical)

        view.addSubview(controlsStack)
        view.addSubview(statusLabel)
        view.addSubview(tableScrollView)
        view.addSubview(footerLabel)

        NSLayoutConstraint.activate([
            controlsStack.topAnchor.constraint(equalTo: view.topAnchor, constant: 18),
            controlsStack.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 18),
            controlsStack.trailingAnchor.constraint(lessThanOrEqualTo: view.trailingAnchor, constant: -18),
            searchField.widthAnchor.constraint(greaterThanOrEqualToConstant: 360),
            searchField.widthAnchor.constraint(lessThanOrEqualToConstant: 520),

            statusLabel.topAnchor.constraint(equalTo: controlsStack.bottomAnchor, constant: 8),
            statusLabel.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 18),
            statusLabel.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -18),

            tableScrollView.topAnchor.constraint(equalTo: statusLabel.bottomAnchor, constant: 8),
            tableScrollView.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 18),
            tableScrollView.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -18),
            tableScrollView.bottomAnchor.constraint(equalTo: footerLabel.topAnchor, constant: -10),
            tableScrollView.heightAnchor.constraint(greaterThanOrEqualToConstant: 320),

            footerLabel.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 18),
            footerLabel.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -18),
            footerLabel.bottomAnchor.constraint(equalTo: view.bottomAnchor, constant: -18)
        ])
    }

    private func syncSortDescriptors(for sortState: ProcessSortState) {
        let descriptor = NSSortDescriptor(key: sortState.field.rawValue, ascending: sortState.ascending)
        isApplyingSortDescriptorsProgrammatically = true
        defer { isApplyingSortDescriptorsProgrammatically = false }
        if tableView.sortDescriptors != [descriptor] {
            tableView.sortDescriptors = [descriptor]
        }
    }

    private func applyTableChanges(from previousStableKeys: [String], to newStableKeys: [String]) {
        guard !previousStableKeys.isEmpty else {
            tableView.reloadData()
            return
        }

        let difference = newStableKeys.difference(from: previousStableKeys)
        let insertionCount = difference.insertions.count
        let removalCount = difference.removals.count

        if insertionCount + removalCount > 120 {
            tableView.reloadData()
            return
        }

        tableView.beginUpdates()

        let removals = difference.removals.sorted { lhs, rhs in
            switch (lhs, rhs) {
            case let (.remove(leftOffset, _, _), .remove(rightOffset, _, _)):
                return leftOffset > rightOffset
            default:
                return false
            }
        }

        for change in removals {
            if case let .remove(offset, _, _) = change {
                tableView.removeRows(at: IndexSet(integer: offset), withAnimation: [.effectFade, .slideUp])
            }
        }

        let insertions = difference.insertions.sorted { lhs, rhs in
            switch (lhs, rhs) {
            case let (.insert(leftOffset, _, _), .insert(rightOffset, _, _)):
                return leftOffset < rightOffset
            default:
                return false
            }
        }

        for change in insertions {
            if case let .insert(offset, _, _) = change {
                tableView.insertRows(at: IndexSet(integer: offset), withAnimation: [.effectFade, .slideDown])
            }
        }

        tableView.endUpdates()
        tableView.reloadData(
            forRowIndexes: IndexSet(integersIn: 0..<rows.count),
            columnIndexes: IndexSet(integersIn: 0..<tableView.tableColumns.count)
        )
    }

    private func restoreFlatSelection() {
        let rowIndexes = rows.enumerated().compactMap { index, row in
            visibleSelectedTargets.contains(row.target) ? index : nil
        }

        isApplyingSelectionProgrammatically = true
        tableView.selectRowIndexes(IndexSet(rowIndexes), byExtendingSelection: false)
        isApplyingSelectionProgrammatically = false
    }

    private func restoreScrollOrigin(of scrollView: NSScrollView, to origin: CGPoint) {
        scrollView.contentView.scroll(to: origin)
        scrollView.reflectScrolledClipView(scrollView.contentView)
    }

    private func footerText(for totals: SelectionTotals) -> String {
        guard totals.selectedCount > 0 else {
            return "No selection"
        }

        var parts = [
            "\(totals.selectedCount) selected",
            "Footprint \(totals.footprint.text)",
            "Resident \(totals.resident.text)",
            "CPU \(totals.cpu.text)"
        ]

        if totals.hiddenSelectionCount > 0 {
            parts.append("\(totals.hiddenSelectionCount) hidden by search")
        }

        return parts.joined(separator: "  •  ")
    }

    @objc
    private func togglePause() {
        delegate?.processListViewController(self, didChangePauseState: pauseButton.state == .on)
    }

    @objc
    private func openRulesWorkspace() {
        delegate?.processListViewControllerDidRequestRulesWorkspace(self)
    }

    func numberOfRows(in tableView: NSTableView) -> Int {
        rows.count
    }

    func tableView(_ tableView: NSTableView, viewFor tableColumn: NSTableColumn?, row: Int) -> NSView? {
        guard row < rows.count, let tableColumn else {
            return nil
        }
        return view(for: tableColumn, rowModel: rows[row])
    }

    func tableViewSelectionDidChange(_ notification: Notification) {
        guard notification.object as? NSTableView === tableView,
              !isApplyingSelectionProgrammatically else {
            return
        }

        let selectedTargets = Set(tableView.selectedRowIndexes.compactMap { index in
            rows.indices.contains(index) ? rows[index].target : nil
        })
        delegate?.processListViewController(
            self,
            didUpdateVisibleSelection: selectedTargets,
            visibleTargets: visibleTargets
        )
    }

    func tableView(_ tableView: NSTableView, sortDescriptorsDidChange oldDescriptors: [NSSortDescriptor]) {
        _ = oldDescriptors
        guard !isApplyingSortDescriptorsProgrammatically else {
            return
        }
        guard let descriptor = tableView.sortDescriptors.first,
              let key = descriptor.key,
              let field = ProcessSortField(rawValue: key) else {
            return
        }

        delegate?.processListViewController(
            self,
            didUpdateSort: ProcessSortState(field: field, ascending: descriptor.ascending)
        )
    }

    func controlTextDidChange(_ obj: Notification) {
        _ = obj
        delegate?.processListViewController(self, didUpdateSearchQuery: searchField.stringValue)
    }

    // MARK: - Heat Color Row Tinting

    func tableView(_ tableView: NSTableView, rowViewForRow row: Int) -> NSTableRowView? {
        guard row < rows.count else { return nil }
        let rowView = NSTableRowView()
        let heat = HeatLevel(cpuPercent: rows[row].cpuPercent)
        switch heat {
        case .idle:
            break
        case .warm:
            rowView.wantsLayer = true
            rowView.layer?.backgroundColor = NSColor.systemYellow.withAlphaComponent(0.06).cgColor
        case .hot:
            rowView.wantsLayer = true
            rowView.layer?.backgroundColor = NSColor.systemOrange.withAlphaComponent(0.10).cgColor
        case .critical:
            rowView.wantsLayer = true
            rowView.layer?.backgroundColor = NSColor.systemRed.withAlphaComponent(0.12).cgColor
        }
        return rowView
    }

    // MARK: - Cell Rendering

    private func view(for tableColumn: NSTableColumn, rowModel: ProcessRowModel) -> NSView? {
        switch tableColumn.identifier.rawValue {
        case "icon":
            return makeIconView(rowModel: rowModel)
        case "name":
            return makeNameCell(rowModel: rowModel)
        case "pid":
            return makeTextCell(identifier: "pidCell", text: "\(rowModel.identity.pid)", tooltip: nil, alignment: .right, monospaced: true)
        case "cpu":
            return makeTextCell(identifier: "cpuCell", text: formatCPU(rowModel.cpuPercent), tooltip: nil, alignment: .right, monospaced: true)
        case "footprint":
            return makeTextCell(identifier: "footprintCell", text: formatBytes(rowModel.footprintBytes), tooltip: nil, alignment: .right, monospaced: true)
        case "diskRead":
            return makeTextCell(identifier: "diskReadCell", text: formatBytes(rowModel.diskReadBytes), tooltip: nil, alignment: .right, monospaced: true)
        case "diskWrite":
            return makeTextCell(identifier: "diskWriteCell", text: formatBytes(rowModel.diskWriteBytes), tooltip: nil, alignment: .right, monospaced: true)
        case "runtime":
            return makeTextCell(identifier: "runtimeCell", text: formatRuntime(rowModel.runtimeKind), tooltip: nil, alignment: .center, monospaced: false)
        case "age":
            return makeTextCell(identifier: "ageCell", text: formatAge(rowModel.startTime), tooltip: nil, alignment: .right, monospaced: true)
        default:
            return nil
        }
    }

    private func makeIconView(rowModel: ProcessRowModel) -> NSView {
        let cell = NSTableCellView(frame: .zero)
        let imageView = NSImageView(frame: NSRect(x: 8, y: 8, width: 16, height: 16))
        imageView.imageScaling = .scaleProportionallyDown

        // Use actual app icon for .app processes, runtime SF Symbol for others
        if rowModel.runtimeKind == .app, let path = rowModel.iconLookupPath {
            imageView.image = icon(for: path)
        } else {
            imageView.image = runtimeSymbolImage(for: rowModel.runtimeKind)
            imageView.contentTintColor = .secondaryLabelColor
        }

        cell.addSubview(imageView)
        return cell
    }

    private func makeNameCell(rowModel: ProcessRowModel) -> NSView {
        let cell = NSTableCellView(frame: .zero)
        cell.identifier = NSUserInterfaceItemIdentifier("nameCell")

        let primaryLabel = NSTextField(labelWithString: rowModel.displayName)
        primaryLabel.font = .systemFont(ofSize: 12, weight: .medium)
        primaryLabel.lineBreakMode = .byTruncatingMiddle

        let secondaryText = rowModel.parentDisplayName ?? rowModel.subtitle ?? ""
        let secondaryLabel = NSTextField(labelWithString: secondaryText)
        secondaryLabel.font = .systemFont(ofSize: 10, weight: .regular)
        secondaryLabel.textColor = .tertiaryLabelColor
        secondaryLabel.lineBreakMode = .byTruncatingMiddle

        let stack = NSStackView(views: [primaryLabel, secondaryLabel])
        stack.orientation = .vertical
        stack.alignment = .leading
        stack.spacing = 1
        stack.translatesAutoresizingMaskIntoConstraints = false

        cell.addSubview(stack)
        cell.textField = primaryLabel

        NSLayoutConstraint.activate([
            stack.leadingAnchor.constraint(equalTo: cell.leadingAnchor, constant: 6),
            stack.trailingAnchor.constraint(equalTo: cell.trailingAnchor, constant: -6),
            stack.centerYAnchor.constraint(equalTo: cell.centerYAnchor)
        ])
        return cell
    }

    private func makeTextCell(
        identifier: String,
        text: String,
        tooltip: String?,
        alignment: NSTextAlignment,
        monospaced: Bool
    ) -> NSView {
        let cell = NSTableCellView(frame: .zero)
        let textField = NSTextField(labelWithString: text)
        textField.translatesAutoresizingMaskIntoConstraints = false
        textField.lineBreakMode = .byTruncatingMiddle
        textField.alignment = alignment
        textField.toolTip = tooltip
        textField.font = monospaced ? .monospacedSystemFont(ofSize: 12, weight: .regular) : .systemFont(ofSize: 12, weight: .regular)
        cell.identifier = NSUserInterfaceItemIdentifier(identifier)
        cell.addSubview(textField)
        cell.textField = textField

        NSLayoutConstraint.activate([
            textField.leadingAnchor.constraint(equalTo: cell.leadingAnchor, constant: 6),
            textField.trailingAnchor.constraint(equalTo: cell.trailingAnchor, constant: -6),
            textField.centerYAnchor.constraint(equalTo: cell.centerYAnchor)
        ])
        return cell
    }

    // MARK: - Icons

    private func runtimeSymbolImage(for kind: RuntimeKind) -> NSImage {
        let symbolName: String
        switch kind {
        case .app: symbolName = "macwindow"
        case .node: symbolName = "terminal"
        case .java: symbolName = "cup.and.saucer"
        case .python: symbolName = "chevron.left.forwardslash.chevron.right"
        case .system: symbolName = "gearshape"
        case .genericCLI: symbolName = "terminal.fill"
        case .browserHelper: symbolName = "globe"
        case .unknown: symbolName = "questionmark.square"
        }
        let image = NSImage(systemSymbolName: symbolName, accessibilityDescription: kind.rawValue) ?? NSImage()
        image.size = NSSize(width: 14, height: 14)
        return image
    }

    private func icon(for iconLookupPath: String?) -> NSImage {
        if let iconLookupPath,
           let cachedImage = iconCache[iconLookupPath] {
            return cachedImage
        }

        let image: NSImage
        if let iconLookupPath,
           FileManager.default.fileExists(atPath: iconLookupPath) {
            image = NSWorkspace.shared.icon(forFile: iconLookupPath)
        } else {
            image = NSImage(systemSymbolName: "terminal", accessibilityDescription: nil)
                ?? NSImage(named: NSImage.applicationIconName)
                ?? NSImage()
        }

        image.size = NSSize(width: 16, height: 16)
        if let iconLookupPath {
            iconCache[iconLookupPath] = image
        }
        return image
    }

    // MARK: - Context Menu

    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()

        let clickedRow = tableView.clickedRow
        guard clickedRow >= 0, clickedRow < rows.count else { return }

        let row = rows[clickedRow]

        if !tableView.selectedRowIndexes.contains(clickedRow) {
            tableView.selectRowIndexes(IndexSet(integer: clickedRow), byExtendingSelection: false)
        }

        menu.addItem(withTitle: "Force Quit", action: #selector(contextForceQuit(_:)), keyEquivalent: "")
        menu.addItem(withTitle: "Terminate", action: #selector(contextTerminate(_:)), keyEquivalent: "")
        menu.addItem(withTitle: "Kill Tree", action: #selector(contextKillTree(_:)), keyEquivalent: "")
        menu.addItem(NSMenuItem.separator())
        menu.addItem(withTitle: "Copy PID (\(row.identity.pid))", action: #selector(contextCopyPID(_:)), keyEquivalent: "")
        menu.addItem(withTitle: "Copy Path", action: #selector(contextCopyPath(_:)), keyEquivalent: "")
        menu.addItem(NSMenuItem.separator())
        menu.addItem(withTitle: "Watch", action: #selector(contextToggleWatch(_:)), keyEquivalent: "")
    }

    @objc private func contextForceQuit(_ sender: Any) {
        guard tableView.clickedRow >= 0, tableView.clickedRow < rows.count else { return }
        delegate?.processListViewController(self, didRequestAction: .forceQuit, forTarget: rows[tableView.clickedRow].target)
    }

    @objc private func contextTerminate(_ sender: Any) {
        guard tableView.clickedRow >= 0, tableView.clickedRow < rows.count else { return }
        delegate?.processListViewController(self, didRequestAction: .terminate, forTarget: rows[tableView.clickedRow].target)
    }

    @objc private func contextKillTree(_ sender: Any) {
        guard tableView.clickedRow >= 0, tableView.clickedRow < rows.count else { return }
        delegate?.processListViewController(self, didRequestAction: .killTree, forTarget: rows[tableView.clickedRow].target)
    }

    @objc private func contextCopyPID(_ sender: Any) {
        guard tableView.clickedRow >= 0, tableView.clickedRow < rows.count else { return }
        let pasteboard = NSPasteboard.general
        pasteboard.clearContents()
        pasteboard.setString("\(rows[tableView.clickedRow].identity.pid)", forType: .string)
    }

    @objc private func contextCopyPath(_ sender: Any) {
        guard tableView.clickedRow >= 0, tableView.clickedRow < rows.count else { return }
        if let path = rows[tableView.clickedRow].iconLookupPath {
            let pasteboard = NSPasteboard.general
            pasteboard.clearContents()
            pasteboard.setString(path, forType: .string)
        }
    }

    @objc private func contextToggleWatch(_ sender: Any) {
        guard tableView.clickedRow >= 0, tableView.clickedRow < rows.count else { return }
        delegate?.processListViewController(self, didRequestToggleWatch: rows[tableView.clickedRow].target)
    }

    // MARK: - Formatters

    private func formatRuntime(_ kind: RuntimeKind) -> String {
        switch kind {
        case .app: return "App"
        case .node: return "Node"
        case .java: return "Java"
        case .python: return "Py"
        case .genericCLI: return "CLI"
        case .browserHelper: return "Browser"
        case .system: return "Sys"
        case .unknown: return "—"
        }
    }

    private func formatAge(_ startTime: Date) -> String {
        let elapsed = Date().timeIntervalSince(startTime)
        if elapsed < 60 { return "\(Int(elapsed))s" }
        if elapsed < 3600 { return "\(Int(elapsed / 60))m" }
        if elapsed < 86400 { return "\(Int(elapsed / 3600))h" }
        return "\(Int(elapsed / 86400))d"
    }
}
