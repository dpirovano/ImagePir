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
    private let strip = ThumbnailStripView(frame: .zero)
    private var stripTop: NSLayoutConstraint!
    private var overlayTop: NSLayoutConstraint!
    private var isStripVisible = false
    private let panel = ExifPanelModel()
    private var panelTrailing: NSLayoutConstraint!
    private var panelHost: NSView!
    private var isPanelVisible = false
    /// EXIF panel kept on screen with I (remembered between launches).
    private var isPanelPinned = UserDefaults.standard.bool(forKey: "ExifPanelPinned") {
        didSet { UserDefaults.standard.set(isPanelPinned, forKey: "ExifPanelPinned") }
    }
    /// Strip kept on screen with T (remembered between launches).
    private var isStripPinned = UserDefaults.standard.bool(forKey: "ThumbnailStripPinned") {
        didSet { UserDefaults.standard.set(isStripPinned, forKey: "ThumbnailStripPinned") }
    }
    private let bottomBar = BottomBarModel()
    private var bottomBarBottom: NSLayoutConstraint!
    private var bottomBarHost: NSView!
    private var isBottomBarVisible = false
    /// Bottom bar kept on screen with B (remembered between launches).
    private var isBottomBarPinned = UserDefaults.standard.bool(forKey: "BottomBarPinned") {
        didSet { UserDefaults.standard.set(isBottomBarPinned, forKey: "BottomBarPinned") }
    }
    private let menuModel: MenuModel
    private var menuHost: NSView!
    private var isMenuOpen: Bool { !menuHost.isHidden }
    /// Whether RAW files with a JPEG/HEIC twin are shown while browsing (remembered between launches).
    private var opensRawTwins = UserDefaults.standard.object(forKey: "OpensRawTwins") as? Bool ?? true {
        didSet { UserDefaults.standard.set(opensRawTwins, forKey: "OpensRawTwins") }
    }
    private let printer = PrintController()
    /// From the print command until its panel closes.
    private var isPrinting = false
    private var folder: FolderModel?
    private var watcher: FolderWatcher?
    private var loadTask: Task<Void, Never>?
    private var fullResolutionTask: Task<Void, Never>?
    /// The fitted image whose full-resolution decode `fullResolutionTask` is producing.
    private var fullResolutionOwner: LoadedImage?
    private var displayed: (url: URL, image: LoadedImage)?
    private lazy var pipeline = ImagePipeline(maxPixelSize: canvas.maxDisplayPixelSize)
    /// +1 when moving forward through the folder, -1 backward: prefetch goes that way.
    private var direction = 1

    var hasContent: Bool { folder != nil }

    init(updates: UpdateController) {
        menuModel = MenuModel(updates: updates)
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
        overlayTop = overlayView.topAnchor.constraint(equalTo: canvas.topAnchor, constant: 16)

        strip.translatesAutoresizingMaskIntoConstraints = false
        canvas.addSubview(strip)
        stripTop = strip.topAnchor.constraint(equalTo: canvas.topAnchor, constant: -ThumbnailStripView.height)
        NSLayoutConstraint.activate([
            overlayTop,
            overlayView.leadingAnchor.constraint(equalTo: canvas.leadingAnchor, constant: 16),
            stripTop,
            strip.leadingAnchor.constraint(equalTo: canvas.leadingAnchor),
            strip.trailingAnchor.constraint(equalTo: canvas.trailingAnchor),
            strip.heightAnchor.constraint(equalToConstant: ThumbnailStripView.height),
        ])
        strip.isHidden = true

        let panelView = NonFocusingHostingView(rootView: ExifPanelView(model: panel))
        panelView.translatesAutoresizingMaskIntoConstraints = false
        canvas.addSubview(panelView)
        panelTrailing = panelView.trailingAnchor.constraint(equalTo: canvas.trailingAnchor, constant: ExifPanelView.width)
        NSLayoutConstraint.activate([
            panelTrailing,
            panelView.topAnchor.constraint(equalTo: canvas.topAnchor),
            panelView.bottomAnchor.constraint(equalTo: canvas.bottomAnchor),
            panelView.widthAnchor.constraint(equalToConstant: ExifPanelView.width),
        ])
        panelView.isHidden = true
        panelHost = panelView

        let barView = NonFocusingHostingView(rootView: BottomBarView(model: bottomBar))
        barView.translatesAutoresizingMaskIntoConstraints = false
        canvas.addSubview(barView)
        // Ends where the EXIF panel starts, so the two never overlap.
        bottomBarBottom = barView.bottomAnchor.constraint(equalTo: canvas.bottomAnchor, constant: BottomBarView.height)
        NSLayoutConstraint.activate([
            bottomBarBottom,
            barView.leadingAnchor.constraint(equalTo: canvas.leadingAnchor),
            barView.trailingAnchor.constraint(equalTo: panelView.leadingAnchor),
            barView.heightAnchor.constraint(equalToConstant: BottomBarView.height),
        ])
        barView.isHidden = true
        bottomBarHost = barView

        // Last, so it covers everything else.
        let menuView = NonFocusingHostingView(rootView: MenuView(model: menuModel))
        menuView.sizingOptions = []
        menuView.frame = canvas.bounds
        menuView.autoresizingMask = [.width, .height]
        menuView.isHidden = true
        canvas.addSubview(menuView)
        menuHost = menuView
        menuModel.opensRawTwins = opensRawTwins

        super.init(window: window)
        window.delegate = self
        canvas.onKeyDown = { [weak self] event in self?.handleKey(event) ?? false }
        canvas.onNavigate = { [weak self] forward in
            self?.navigate { forward ? $0.next() : $0.previous() }
        }
        canvas.onNeedFullResolution = { [weak self] in self?.loadFullResolution(delay: .zero) }
        canvas.onMouseMoved = { [weak self] point in self?.mouseMoved(to: point) }
        canvas.onZoomChanged = { [weak self] zoom in self?.bottomBar.zoom = zoom }
        bottomBar.onZoom = { [weak self] zoom in
            guard let self else { return }
            self.canvas.setZoom(zoom)
            self.window?.makeFirstResponder(self.canvas)
        }
        bottomBar.onPrint = { [weak self] in self?.printCurrent() }
        bottomBar.onMenu = { [weak self] in self?.setMenuOpen(true) }
        menuModel.onClose = { [weak self] in self?.setMenuOpen(false) }
        menuModel.onOpensRawTwinsChange = { [weak self] opens in self?.setOpensRawTwins(opens) }
        updates.onUpdateFound = { [weak self] _ in self?.proposeUpdate() }
        strip.onSelect = { [weak self] index in
            guard let self else { return }
            self.navigate { $0.move(to: index) }
            self.window?.makeFirstResponder(self.canvas)
        }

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
        setMenuOpen(false)
        let model = FolderModel(opening: url, hidesRawTwins: !opensRawTwins)
        if model.folder != folder?.folder {
            pipeline.removeAll()
            watcher = FolderWatcher(folder: model.folder) { [weak self] in self?.folderChanged() }
        }
        folder = model
        direction = 1
        if let window, !window.isVisible {
            window.setFrame(Self.screenUnderMouse().frame, display: false)
        }
        showWindow(nil)
        window?.makeFirstResponder(canvas)
        NSApp.activate()
        strip.setFiles(model.files, current: model.index)
        if isStripPinned { setStripVisible(true, animated: false) }
        if isPanelPinned { setPanelVisible(true, animated: false) }
        if isBottomBarPinned { setBottomBarVisible(true, animated: false) }
        if model.isEmpty {
            showEmptyFolder(model)
        } else {
            showCurrent()
        }
    }

    private func showEmptyFolder(_ model: FolderModel) {
        loadTask?.cancel()
        fullResolutionTask?.cancel()
        displayed = nil
        window?.title = model.folder.lastPathComponent
        overlay.update(metadata: nil, index: 0, count: 0)
        panel.sections = []
        canvas.showMessage(loc("No images in “\(model.folder.lastPathComponent)”"))
    }

    /// Files were added, removed or renamed in the folder: list it again, keep the current
    /// photo if it is still there, and reload any photo whose file changed.
    private func folderChanged() {
        guard let old = folder else { return }
        let new = old.reloaded()
        let stale = pipeline.forgetStale(keeping: Set(new.files))
        stale.forEach(ThumbnailProvider.shared.forget)
        let currentChanged = new.current != old.current || old.current.map(stale.contains) == true
        guard new.files != old.files || currentChanged else { return }
        adopt(new, reloadCurrent: currentChanged)
    }

    /// The RAW twin checkbox changed: list the folder again with the new filter.
    private func setOpensRawTwins(_ opens: Bool) {
        opensRawTwins = opens
        window?.makeFirstResponder(canvas)
        guard let old = folder else { return }
        let new = old.reloaded(hidesRawTwins: !opens)
        guard new.files != old.files || new.current != old.current else { return }
        adopt(new, reloadCurrent: new.current != old.current)
    }

    /// Switches to a new listing of the same folder.
    private func adopt(_ new: FolderModel, reloadCurrent: Bool) {
        folder = new
        strip.setFiles(new.files, current: new.index)
        if new.isEmpty {
            showEmptyFolder(new)
        } else if reloadCurrent {
            showCurrent()
        } else {
            overlay.setPosition(index: new.index, count: new.files.count)
            let neighbours = Self.prefetchOrder(around: new.index, count: new.files.count, direction: direction)
                .map { new.files[$0] }
            pipeline.keep(Set(neighbours + [new.files[new.index]]))
            pipeline.prefetch(neighbours)
        }
    }

    private func showCurrent() {
        guard let folder, let url = folder.current else { return }
        window?.title = url.lastPathComponent
        window?.representedURL = url
        strip.setCurrent(folder.index, animated: isStripVisible)

        loadTask?.cancel()
        fullResolutionTask?.cancel()
        fullResolutionOwner = nil
        displayed = nil
        pipeline.maxPixelSize = canvas.maxDisplayPixelSize
        let neighbours = Self.prefetchOrder(around: folder.index, count: folder.files.count, direction: direction)
            .map { folder.files[$0] }
        pipeline.keep(Set(neighbours + [url]))

        if let entry = pipeline.cached(url) {
            display(entry, for: url)
            pipeline.prefetch(neighbours)
            return
        }
        loadTask = Task { [weak self] in
            guard let entry = await self?.pipeline.load(url), let self, !Task.isCancelled,
                  self.folder?.current == url else { return }
            self.display(entry, for: url)
            self.pipeline.prefetch(neighbours)
        }
    }

    /// Photos to decode ahead of time: two in the direction of travel, one behind.
    static func prefetchOrder(around index: Int, count: Int, direction: Int) -> [Int] {
        let step = direction < 0 ? -1 : 1
        return [index + step, index + 2 * step, index - step].filter { (0..<count).contains($0) }
    }

    private func display(_ entry: PhotoEntry, for url: URL) {
        guard let folder else { return }
        overlay.update(metadata: entry.overlay, index: folder.index, count: folder.files.count)
        panel.sections = entry.sections
        guard let image = entry.image else {
            canvas.showMessage(loc("Unable to open “\(url.lastPathComponent)”"))
            return
        }
        displayed = (url, image)
        canvas.show(image)
        if image.isPreview {
            refine(url)
        } else {
            // Decode the full-size image shortly after, so pressing the mouse shows sharp
            // pixels at once; the pause skips it while flipping quickly through photos.
            loadFullResolution(delay: .milliseconds(350))
        }
    }

    /// Swaps a RAW's quick embedded preview for a proper development.
    private func refine(_ url: URL) {
        loadTask = Task { [weak self] in
            guard let entry = await self?.pipeline.refine(url), let self, !Task.isCancelled,
                  self.folder?.current == url, let image = entry.image else { return }
            self.displayed = (url, image)
            self.canvas.replaceFitted(image)
            self.loadFullResolution(delay: .milliseconds(350))
        }
    }

    /// Starts decoding the displayed image at full size, unless already done or under way.
    private func loadFullResolution(delay: Duration) {
        guard let displayed, displayed.image.isDownsampled,
              fullResolutionOwner?.image !== displayed.image.image else { return }
        fullResolutionTask?.cancel()
        fullResolutionOwner = displayed.image
        let (url, owner) = displayed
        fullResolutionTask = Task(priority: .utility) { [weak self] in
            if delay > .zero {
                try? await Task.sleep(for: delay)
                if Task.isCancelled { return }
            }
            let full = await Self.decodeFullResolution(url)
            guard !Task.isCancelled, let self, let full else { return }
            self.canvas.setFullResolution(full.image, for: owner)
        }
    }

    @concurrent
    private static func decodeFullResolution(_ url: URL) async -> LoadedImage? {
        guard !Task.isCancelled else { return nil }
        let state = ImagePipeline.signposter.beginInterval("full resolution", id: ImagePipeline.signposter.makeSignpostID())
        defer { ImagePipeline.signposter.endInterval("full resolution", state) }
        return ImageLoader.loadFullResolution(url: url)
    }

    // MARK: Printing

    var canPrint: Bool { displayed != nil && !isMenuOpen && !isPrinting && !canvas.isHeldZoom }

    /// Opens the print panel for the displayed photo, which stays the one being printed
    /// even if the folder changes meanwhile.
    func printCurrent() {
        guard canPrint, let displayed, let window else { return }
        isPrinting = true
        canvas.ignoresGestures = true
        let (url, image) = displayed
        let decoded = canvas.fullResolution
        Task {
            var full = decoded
            if full == nil { full = await Self.decodeFullResolution(url)?.image }
            // The strip and the bar still work during the decode: don't print a photo that is
            // no longer the one on screen.
            guard self.displayed?.url == url, !isMenuOpen else { return printingEnded() }
            printer.print(title: url.deletingPathExtension().lastPathComponent, preview: image.image, full: full ?? image.image, on: window) { [weak self] in
                self?.printingEnded()
            }
        }
    }

    private func printingEnded() {
        isPrinting = false
        canvas.ignoresGestures = isMenuOpen
        window?.makeFirstResponder(canvas)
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
        if isPrinting { return true } // the full-size photo is being decoded for the print panel

        if isMenuOpen {
            // The menu is modal: Esc closes it instead of quitting, other keys do nothing.
            if event.keyCode == Key.escape || event.charactersIgnoringModifiers?.lowercased() == "m" {
                setMenuOpen(false)
            }
            return true
        }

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
            case "t":
                isStripPinned.toggle()
                setStripVisible(isStripPinned, animated: true)
            case "i":
                isPanelPinned.toggle()
                setPanelVisible(isPanelPinned, animated: true)
            case "b":
                isBottomBarPinned.toggle()
                setBottomBarVisible(isBottomBarPinned, animated: true)
            case "m":
                setMenuOpen(true)
            case "p":
                printCurrent()
            default:
                return false
            }
        }
        return true
    }

    private func navigate(_ step: (inout FolderModel) -> Bool) {
        guard var model = folder else { return }
        let before = model.index
        if step(&model) {
            direction = model.index < before ? -1 : 1
            folder = model
            showCurrent()
        } else {
            NSSound.beep()
        }
    }

    // MARK: Thumbnail strip

    private func mouseMoved(to point: CGPoint) {
        guard !canvas.isHeldZoom, !isMenuOpen, !isPrinting else { return }
        if !isStripPinned,
           let show = CanvasGeometry.stripVisibilityChange(
               mouseY: point.y, viewHeight: canvas.bounds.height,
               stripHeight: ThumbnailStripView.height, isVisible: isStripVisible) {
            setStripVisible(show, animated: true)
        }
        if !isPanelPinned,
           let show = CanvasGeometry.edgePanelVisibilityChange(
               distanceFromEdge: canvas.bounds.width - point.x,
               panelSize: ExifPanelView.width, isVisible: isPanelVisible) {
            setPanelVisible(show, animated: true)
        }
        if !isBottomBarPinned,
           let show = CanvasGeometry.edgePanelVisibilityChange(
               distanceFromEdge: point.y, panelSize: BottomBarView.height, isVisible: isBottomBarVisible) {
            setBottomBarVisible(show, animated: true)
        }
    }

    // MARK: Bottom bar

    private func setBottomBarVisible(_ visible: Bool, animated: Bool) {
        guard visible != isBottomBarVisible else { return }
        isBottomBarVisible = visible
        if visible { bottomBarHost.isHidden = false }
        let constant = visible ? 0 : BottomBarView.height
        guard animated else {
            bottomBarBottom.constant = constant
            bottomBarHost.isHidden = !visible
            return
        }
        NSAnimationContext.runAnimationGroup({ context in
            context.duration = 0.18
            context.allowsImplicitAnimation = true
            bottomBarBottom.animator().constant = constant
            canvas.layoutSubtreeIfNeeded()
        }, completionHandler: { [weak self] in
            MainActor.assumeIsolated {
                guard let self, !self.isBottomBarVisible else { return }
                self.bottomBarHost.isHidden = true
            }
        })
    }

    // MARK: Menu

    private func setMenuOpen(_ open: Bool) {
        guard open != isMenuOpen, let window else { return }
        menuHost.isHidden = !open
        canvas.ignoresGestures = open
        window.makeFirstResponder(canvas)
        // The mouse may have left the edge panels while they were covered.
        if !open { mouseMoved(to: canvas.convert(window.mouseLocationOutsideOfEventStream, from: nil)) }
    }

    /// An automatic check found a new version: show it, unless the menu is already in use
    /// (its Updates section has it anyway).
    private func proposeUpdate() {
        guard hasContent, !isMenuOpen, !isPrinting else { return }
        menuModel.section = .updates
        setMenuOpen(true)
    }

    // MARK: EXIF panel

    private func setPanelVisible(_ visible: Bool, animated: Bool) {
        guard visible != isPanelVisible else { return }
        isPanelVisible = visible
        if visible { panelHost.isHidden = false }
        let constant = visible ? 0 : ExifPanelView.width
        guard animated else {
            panelTrailing.constant = constant
            panelHost.isHidden = !visible
            return
        }
        NSAnimationContext.runAnimationGroup({ context in
            context.duration = 0.18
            context.allowsImplicitAnimation = true
            panelTrailing.animator().constant = constant
            canvas.layoutSubtreeIfNeeded()
        }, completionHandler: { [weak self] in
            MainActor.assumeIsolated {
                guard let self, !self.isPanelVisible else { return }
                self.panelHost.isHidden = true
            }
        })
    }

    private func setStripVisible(_ visible: Bool, animated: Bool) {
        guard visible != isStripVisible else { return }
        isStripVisible = visible
        if visible {
            strip.isHidden = false
            strip.scrollToCurrent(animated: false)
        }
        let stripConstant = visible ? 0 : -ThumbnailStripView.height
        let overlayConstant = visible ? ThumbnailStripView.height + 16 : 16
        guard animated else {
            stripTop.constant = stripConstant
            overlayTop.constant = overlayConstant
            strip.isHidden = !visible
            return
        }
        NSAnimationContext.runAnimationGroup({ context in
            context.duration = 0.18
            context.allowsImplicitAnimation = true
            stripTop.animator().constant = stripConstant
            overlayTop.animator().constant = overlayConstant
            canvas.layoutSubtreeIfNeeded()
        }, completionHandler: { [weak self] in
            MainActor.assumeIsolated {
                guard let self, !self.isStripVisible else { return }
                self.strip.isHidden = true
            }
        })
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
        pipeline.removeAll()
    }
}
