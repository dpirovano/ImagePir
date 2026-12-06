import AppKit
import QuartzCore

/// Horizontal strip of thumbnails of the folder's images, shown at the top of the screen.
/// Clicking a thumbnail selects that image; the wheel scrolls the strip.
@MainActor
final class ThumbnailStripView: NSView, NSCollectionViewDataSource {
    nonisolated static let height: CGFloat = 112
    nonisolated static let cellSize = CGSize(width: 128, height: 96)

    private let scrollView = HorizontalWheelScrollView()
    private let collectionView = PassiveCollectionView()
    private(set) var files: [URL] = []
    private(set) var currentIndex = 0

    /// A thumbnail was clicked.
    var onSelect: ((Int) -> Void)?

    override init(frame: NSRect) {
        super.init(frame: frame)
        wantsLayer = true
        layer?.backgroundColor = NSColor(white: 0, alpha: 0.78).cgColor

        let layout = NSCollectionViewFlowLayout()
        layout.scrollDirection = .horizontal
        layout.itemSize = Self.cellSize
        layout.minimumLineSpacing = 6
        layout.minimumInteritemSpacing = 6
        let vertical = (Self.height - Self.cellSize.height) / 2
        layout.sectionInset = NSEdgeInsets(top: vertical, left: 10, bottom: vertical, right: 10)

        collectionView.collectionViewLayout = layout
        collectionView.dataSource = self
        collectionView.isSelectable = false
        collectionView.backgroundColors = [.clear]
        collectionView.register(ThumbnailItem.self, forItemWithIdentifier: ThumbnailItem.identifier)

        scrollView.documentView = collectionView
        scrollView.drawsBackground = false
        scrollView.hasHorizontalScroller = false
        scrollView.hasVerticalScroller = false
        scrollView.horizontalScrollElasticity = .none
        scrollView.verticalScrollElasticity = .none
        scrollView.translatesAutoresizingMaskIntoConstraints = false
        addSubview(scrollView)
        NSLayoutConstraint.activate([
            scrollView.leadingAnchor.constraint(equalTo: leadingAnchor),
            scrollView.trailingAnchor.constraint(equalTo: trailingAnchor),
            scrollView.topAnchor.constraint(equalTo: topAnchor),
            scrollView.bottomAnchor.constraint(equalTo: bottomAnchor),
        ])
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    // MARK: Content

    func setFiles(_ files: [URL], current: Int) {
        self.files = files
        currentIndex = current
        collectionView.reloadData()
        scrollToCurrent(animated: false)
    }

    func setCurrent(_ index: Int, animated: Bool) {
        guard files.indices.contains(index) else { return }
        currentIndex = index
        for case let item as ThumbnailItem in collectionView.visibleItems() {
            item.isCurrent = item.index == index
        }
        scrollToCurrent(animated: animated)
    }

    /// Centers the current thumbnail in the strip.
    func scrollToCurrent(animated: Bool) {
        guard files.indices.contains(currentIndex) else { return }
        layoutSubtreeIfNeeded()
        collectionView.layoutSubtreeIfNeeded()
        let paths: Set<IndexPath> = [IndexPath(item: currentIndex, section: 0)]
        if animated {
            NSAnimationContext.runAnimationGroup { context in
                context.duration = 0.2
                context.allowsImplicitAnimation = true
                collectionView.animator().scrollToItems(at: paths, scrollPosition: .centeredHorizontally)
            }
        } else {
            collectionView.scrollToItems(at: paths, scrollPosition: .centeredHorizontally)
        }
    }

    // MARK: NSCollectionViewDataSource

    func collectionView(_ collectionView: NSCollectionView, numberOfItemsInSection section: Int) -> Int {
        files.count
    }

    func collectionView(_ collectionView: NSCollectionView,
                        itemForRepresentedObjectAt indexPath: IndexPath) -> NSCollectionViewItem {
        let item = collectionView.makeItem(withIdentifier: ThumbnailItem.identifier, for: indexPath)
        guard let thumbnail = item as? ThumbnailItem else { return item }
        let index = indexPath.item
        thumbnail.configure(url: files[index], index: index, isCurrent: index == currentIndex)
        thumbnail.onClick = { [weak self] in self?.onSelect?(index) }
        return thumbnail
    }
}

// MARK: - Cell

@MainActor
final class ThumbnailItem: NSCollectionViewItem {
    static let identifier = NSUserInterfaceItemIdentifier("ThumbnailItem")

    private(set) var url: URL?
    private(set) var index = -1
    private var request: ThumbnailRequest?
    var onClick: (() -> Void)?

    private var cell: ThumbnailCellView { view as! ThumbnailCellView }

    var isCurrent = false {
        didSet { cell.isCurrent = isCurrent }
    }

    override func loadView() {
        let cell = ThumbnailCellView(frame: CGRect(origin: .zero, size: ThumbnailStripView.cellSize))
        cell.onClick = { [weak self] in self?.onClick?() }
        view = cell
    }

    func configure(url: URL, index: Int, isCurrent: Bool) {
        self.url = url
        self.index = index
        self.isCurrent = isCurrent
        cell.toolTip = url.lastPathComponent
        request?.cancel()
        if let cached = ThumbnailProvider.shared.cached(url) {
            cell.image = cached
            return
        }
        cell.image = nil
        request = ThumbnailProvider.shared.request(url) { [weak self] image in
            guard let self, self.url == url else { return }
            self.cell.image = image
            self.cell.isBroken = image == nil
        }
    }

    override func prepareForReuse() {
        super.prepareForReuse()
        request?.cancel()
        request = nil
        url = nil
        cell.image = nil
        onClick = nil
    }
}

@MainActor
final class ThumbnailCellView: NSView {
    private let imageLayer = CALayer()
    var onClick: (() -> Void)?

    var image: CGImage? {
        didSet {
            imageLayer.contents = image
            if image != nil { isBroken = false }
        }
    }

    var isBroken = false {
        didSet { layer?.backgroundColor = NSColor(white: isBroken ? 0.25 : 0.12, alpha: 1).cgColor }
    }

    var isCurrent = false {
        didSet {
            layer?.borderWidth = isCurrent ? 2 : 0
            alphaValue = isCurrent ? 1 : 0.8
        }
    }

    override init(frame: NSRect) {
        super.init(frame: frame)
        wantsLayer = true
        layer?.cornerRadius = 4
        layer?.masksToBounds = true
        layer?.backgroundColor = NSColor(white: 0.12, alpha: 1).cgColor
        layer?.borderColor = NSColor.white.cgColor
        imageLayer.contentsGravity = .resizeAspect
        imageLayer.minificationFilter = .trilinear
        imageLayer.actions = ["contents": NSNull(), "bounds": NSNull(), "position": NSNull()]
        layer?.addSublayer(imageLayer)
        alphaValue = 0.8
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    override func layout() {
        super.layout()
        imageLayer.frame = bounds.insetBy(dx: 3, dy: 3)
    }

    override func viewDidChangeBackingProperties() {
        super.viewDidChangeBackingProperties()
        imageLayer.contentsScale = window?.backingScaleFactor ?? 2
    }

    override func hitTest(_ point: NSPoint) -> NSView? {
        frame.contains(point) ? self : nil
    }

    override func mouseDown(with event: NSEvent) {
        onClick?()
    }
}

// MARK: - Scrolling helpers

/// Collection view that never takes keyboard focus, so arrow keys keep navigating photos.
final class PassiveCollectionView: NSCollectionView {
    override var acceptsFirstResponder: Bool { false }
}

/// Scroll view that turns a vertical wheel into horizontal scrolling.
final class HorizontalWheelScrollView: NSScrollView {
    override func scrollWheel(with event: NSEvent) {
        guard abs(event.scrollingDeltaY) > abs(event.scrollingDeltaX),
              let document = documentView else {
            super.scrollWheel(with: event)
            return
        }
        let step = event.hasPreciseScrollingDeltas ? event.scrollingDeltaY : event.scrollingDeltaY * 24
        let maxX = max(document.frame.width - contentView.bounds.width, 0)
        let x = min(max(contentView.bounds.origin.x - step, 0), maxX)
        contentView.scroll(to: CGPoint(x: x, y: contentView.bounds.origin.y))
        reflectScrolledClipView(contentView)
    }
}
