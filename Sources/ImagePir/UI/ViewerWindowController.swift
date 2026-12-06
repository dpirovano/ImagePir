import AppKit

/// Borderless window that covers a whole screen and can take keyboard focus.
final class FullScreenWindow: NSWindow {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { true }
}

/// Owns the full-screen window, the folder being browsed and image loading.
@MainActor
final class ViewerWindowController: NSWindowController, NSWindowDelegate {
    private let canvas: ImageCanvasView
    private var folder: FolderModel?
    private var loadTask: Task<Void, Never>?

    var hasContent: Bool { folder != nil }

    init() {
        let screen = Self.screenUnderMouse()
        let window = FullScreenWindow(
            contentRect: screen.frame, styleMask: [.borderless], backing: .buffered, defer: false)
        window.backgroundColor = .black
        window.isOpaque = true
        window.hasShadow = false
        window.isReleasedWhenClosed = false
        window.collectionBehavior = [.fullScreenNone, .managed]
        window.acceptsMouseMovedEvents = true

        canvas = ImageCanvasView(frame: CGRect(origin: .zero, size: screen.frame.size))
        canvas.autoresizingMask = [.width, .height]
        window.contentView = canvas

        super.init(window: window)
        window.delegate = self
        canvas.onKeyDown = { [weak self] event in self?.handleKey(event) ?? false }

        NotificationCenter.default.addObserver(
            self, selector: #selector(screensChanged),
            name: NSApplication.didChangeScreenParametersNotification, object: nil)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    private static func screenUnderMouse() -> NSScreen {
        let mouse = NSEvent.mouseLocation
        return NSScreen.screens.first { $0.frame.contains(mouse) } ?? NSScreen.main ?? NSScreen.screens[0]
    }

    // MARK: Opening

    func open(_ url: URL) {
        let model = FolderModel(opening: url)
        folder = model
        if let window, !window.isVisible {
            window.setFrame(Self.screenUnderMouse().frame, display: false)
        }
        showWindow(nil)
        window?.makeFirstResponder(canvas)
        NSApp.activate()
        if model.isEmpty {
            window?.title = model.folder.lastPathComponent
            canvas.showMessage("Nessuna immagine in “\(model.folder.lastPathComponent)”")
        } else {
            showCurrent()
        }
    }

    private func showCurrent() {
        guard let url = folder?.current else { return }
        window?.title = url.lastPathComponent
        window?.representedURL = url

        loadTask?.cancel()
        let maxPixelSize = canvas.maxDisplayPixelSize
        loadTask = Task { [weak self] in
            let result = await Task.detached(priority: .userInitiated) {
                ImageLoader.loadFitted(url: url, maxPixelSize: maxPixelSize)
            }.value
            guard !Task.isCancelled, let self, self.folder?.current == url else { return }
            if let result {
                self.canvas.show(result)
            } else {
                self.canvas.showMessage("Impossibile aprire “\(url.lastPathComponent)”")
            }
        }
    }

    // MARK: Keyboard

    private enum Key {
        static let space: UInt16 = 49, backspace: UInt16 = 51, escape: UInt16 = 53
        static let home: UInt16 = 115, pageUp: UInt16 = 116, end: UInt16 = 119, pageDown: UInt16 = 121
        static let left: UInt16 = 123, right: UInt16 = 124, down: UInt16 = 125, up: UInt16 = 126
    }

    private func handleKey(_ event: NSEvent) -> Bool {
        let modifiers = event.modifierFlags.intersection([.command, .option, .control])
        guard modifiers.isEmpty else { return false }

        switch event.keyCode {
        case Key.escape:
            NSApp.terminate(nil)
            return true
        case Key.right, Key.down, Key.space, Key.pageDown:
            navigate { $0.next() }
        case Key.left, Key.up, Key.backspace, Key.pageUp:
            navigate { $0.previous() }
        case Key.home:
            navigate { $0.first() }
        case Key.end:
            navigate { $0.last() }
        default:
            return false
        }
        return true
    }

    private func navigate(_ step: (inout FolderModel) -> Bool) {
        guard var model = folder else { return }
        if step(&model) {
            folder = model
            showCurrent()
        } else {
            NSSound.beep()
        }
    }

    // MARK: Screen changes

    @objc private func screensChanged() {
        guard let window else { return }
        let screen = window.screen ?? Self.screenUnderMouse()
        window.setFrame(screen.frame, display: true)
        if folder?.current != nil { showCurrent() }
    }

    func windowWillClose(_ notification: Notification) {
        loadTask?.cancel()
    }
}
