import AppKit
import MonitorCore

final class PlaceholderWindowController: NSWindowController {
    private static let artifactWindowSize = NSSize(width: 1440, height: 900)

    init(
        initialOutput: LiveSnapshotOutput,
        snapshotFeed: SnapshotFeed,
        launchContextProvider: ProcessLaunchContextProvider,
        rulesCoordinator: RulesCoordinator,
        initialMode: SidebarViewMode = .flat
    ) {
        let contentViewController = PlaceholderViewController(
            initialOutput: initialOutput,
            snapshotFeed: snapshotFeed,
            launchContextProvider: launchContextProvider,
            rulesCoordinator: rulesCoordinator,
            initialMode: initialMode
        )
        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 1320, height: 820),
            styleMask: [.titled, .closable, .miniaturizable, .resizable],
            backing: .buffered,
            defer: false
        )
        window.center()
        window.title = "Dev Monitor"
        window.contentViewController = contentViewController
        window.isReleasedWhenClosed = false
        window.minSize = NSSize(width: 1080, height: 640)
        window.toolbarStyle = .unified
        window.sharingType = .readOnly

        super.init(window: window)
    }

    @MainActor
    func exportWindowPNG(to path: String) throws {
        guard let window else {
            throw WindowExportError.missingWindow
        }

        let exportFrame = NSRect(origin: .zero, size: Self.artifactWindowSize)
        window.setFrame(exportFrame, display: true)
        window.center()
        window.displayIfNeeded()

        guard let targetView = window.contentView else {
            throw WindowExportError.missingContentView
        }

        targetView.layoutSubtreeIfNeeded()
        let bounds = targetView.bounds
        guard let bitmap = targetView.bitmapImageRepForCachingDisplay(in: bounds) else {
            throw WindowExportError.bitmapCreationFailed
        }

        targetView.cacheDisplay(in: bounds, to: bitmap)
        guard let data = bitmap.representation(using: .png, properties: [:]) else {
            throw WindowExportError.encodingFailed
        }

        let url = URL(fileURLWithPath: path)
        try FileManager.default.createDirectory(
            at: url.deletingLastPathComponent(),
            withIntermediateDirectories: true
        )
        try data.write(to: url, options: .atomic)
    }

    @MainActor
    func showRulesWindow() {
        (contentViewController as? PlaceholderViewController)?.showRulesWindow()
    }

    @MainActor
    func exportRulesWindowPNG(to path: String) throws {
        showRulesWindow()
        try (contentViewController as? PlaceholderViewController)?.exportRulesWindowPNG(to: path)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }
}

private enum WindowExportError: Error {
    case missingWindow
    case missingContentView
    case bitmapCreationFailed
    case encodingFailed
}
