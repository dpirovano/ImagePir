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
    private let overlay = InfoOverlayModel()
    private var folder: FolderModel?
    private var loadTask: Task<Void, Never>?
    private var fullResolutionTask: Task<Void, Never>?
    /// The fitted image whose full-resolution decode `fullResolutionTask` is producing.
    private var fullResolutionOwner: LoadedImage?
    private var displayed: (url: URL, image: LoadedImage)?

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

        let overlayView = PassthroughHostingView(rootView: InfoOverlayView(model: overlay))
        overlayView.sizingOptions = [.intrinsicContentSize]
        overlayView.translatesAutoresizingMaskIntoConstraints = false
        canvas.addSubview(overlayView)
        NSLayoutConstraint.activate([
            overlayView.topAnchor.constraint(equalTo: canvas.topAnchor, constant: 16),
            overlayView.leadingAnchor.constraint(equalTo: canvas.leadingAnchor, constant: 16),
        ])

        super.init(window: window)
        window.delegate = self
        canvas.onKeyDown = { [weak self] event in self?.handleKey(event) ?? false }
        canvas.onNavigate = { [weak self] forward in
            self?.navigate { forward ? $0.next() : $0.previous() }
        }
        canvas.onNeedFullResolution = { [weak self] in self?.loadFullResolution(delay: .zero) }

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
            overlay.update(metadata: nil, index: 0, count: 0)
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
        fullResolutionTask?.cancel()
        fullResolutionOwner = nil
        displayed = nil
        let maxPixelSize = canvas.maxDisplayPixelSize
        loadTask = Task { [weak self] in
            let (result, metadata) = await Task.detached(priority: .userInitiated) {
                (ImageLoader.loadFitted(url: url, maxPixelSize: maxPixelSize), PhotoMetadata.read(url: url))
            }.value
            guard !Task.isCancelled, let self, let folder = self.folder, folder.current == url else { return }
            self.overlay.update(metadata: metadata, index: folder.index, count: folder.files.count)
            if let result {
                self.displayed = (url, result)
                self.canvas.show(result)
                // Decode the full-size image shortly after, so pressing the mouse shows sharp
                // pixels at once; the pause skips it while flipping quickly through photos.
                self.loadFullResolution(delay: .milliseconds(350))
            } else {
                self.canvas.showMessage("Impossibile aprire “\(url.lastPathComponent)”")
            }
        }
    }

    /// Starts decoding the displayed image at full size, unless already done or under way.
    private func loadFullResolution(delay: Duration) {
        guard let displayed, displayed.image.isDownsampled,
              fullResolutionOwner?.image !== displayed.image.image else { return }
        fullResolutionTask?.cancel()
        fullResolutionOwner = displayed.image
        let (url, owner) = displayed
        fullResolutionTask = Task { [weak self] in
            if delay > .zero {
                try? await Task.sleep(for: delay)
                if Task.isCancelled { return }
            }
            let full = await Task.detached(priority: .userInitiated) {
                ImageLoader.loadFullResolution(url: url)
            }.value
            guard !Task.isCancelled, let self, let full else { return }
            self.canvas.setFullResolution(full.image, for: owner)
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
            switch event.charactersIgnoringModifiers?.lowercased() {
            case "f":
                overlay.isVisible.toggle()
            default:
                return false
            }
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
        fullResolutionTask?.cancel()
    }
}
