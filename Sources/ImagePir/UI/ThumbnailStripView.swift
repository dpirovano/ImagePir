import AppKit
import QuartzCore

/// Horizontal strip of thumbnails of the folder's images, shown at the top of the screen.
/// Clicking a thumbnail selects that image; the wheel scrolls the strip.
@MainActor
final class ThumbnailStripView: NSView, NSCollectionViewDataSource {
    nonisolated static let height: CGFloat = 132
    /// A 128×96 thumbnail with the file name below it.
    nonisolated static let cellSize = CGSize(width: 128, height: 114)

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
        cell.name = url.lastPathComponent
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
    static let labelHeight: CGFloat = 16

    private let boxLayer = CALayer()
    private let imageLayer = CALayer()
    let nameField = NSTextField(labelWithString: "")  // internal for tests
    var onClick: (() -> Void)?

    var image: CGImage? {
        didSet {
            imageLayer.contents = image
            if image != nil { isBroken = false }
        }
    }

    var name: String {
        get { nameField.stringValue }
        set { nameField.stringValue = newValue }
    }

    var isBroken = false {
        didSet { boxLayer.backgroundColor = NSColor(white: isBroken ? 0.25 : 0.12, alpha: 1).cgColor }
    }

    var isCurrent = false {
        didSet {
            boxLayer.borderWidth = isCurrent ? 2 : 0
            boxLayer.opacity = isCurrent ? 1 : 0.8
            nameField.textColor = NSColor(white: 1, alpha: isCurrent ? 1 : 0.6)
        }
    }

    override init(frame: NSRect) {
        super.init(frame: frame)
        wantsLayer = true
        let noAnimations: [String: any CAAction] = [
            "contents": NSNull(), "bounds": NSNull(), "position": NSNull(),
            "borderWidth": NSNull(), "opacity": NSNull(),
        ]
        boxLayer.cornerRadius = 4
        boxLayer.masksToBounds = true
        boxLayer.backgroundColor = NSColor(white: 0.12, alpha: 1).cgColor
        boxLayer.borderColor = NSColor.white.cgColor
        boxLayer.opacity = 0.8
        boxLayer.actions = noAnimations
        imageLayer.contentsGravity = .resizeAspect
        imageLayer.minificationFilter = .trilinear
        imageLayer.actions = noAnimations
        boxLayer.addSublayer(imageLayer)
        layer?.addSublayer(boxLayer)

        nameField.font = .systemFont(ofSize: 10)
        nameField.textColor = NSColor(white: 1, alpha: 0.6)
        nameField.alignment = .center
        nameField.lineBreakMode = .byTruncatingMiddle // keeps the extension visible
        nameField.cell?.truncatesLastVisibleLine = true
        addSubview(nameField)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    override func layout() {
        super.layout()
        let label = Self.labelHeight
        boxLayer.frame = CGRect(x: 0, y: label, width: bounds.width, height: max(bounds.height - label, 0))
        imageLayer.frame = boxLayer.bounds.insetBy(dx: 3, dy: 3)
        nameField.frame = CGRect(x: 2, y: 0, width: bounds.width - 4, height: label - 2)
    }

    override func viewDidChangeBackingProperties() {
        super.viewDidChangeBackingProperties()
        let scale = window?.backingScaleFactor ?? 2
        boxLayer.contentsScale = scale
        imageLayer.contentsScale = scale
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
