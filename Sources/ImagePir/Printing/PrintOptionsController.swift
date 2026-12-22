import AppKit
import Observation
import SwiftUI

/// What ImagePir's section of the print panel shows, and its choices.
@MainActor @Observable
final class PrintOptionsModel {
    var settings: PrintSettings {
        didSet { if settings != oldValue { onChange?() } }
    }
    /// Whether the printer has a borderless variant of the selected paper size.
    fileprivate(set) var canPrintBorderless = false
    fileprivate(set) var paperName = ""
    fileprivate(set) var layout: PrintLayout?

    @ObservationIgnored fileprivate var onChange: (() -> Void)?

    init(settings: PrintSettings) {
        self.settings = settings
    }

    /// The printed photo, such as "14.8 × 9.9 cm".
    var printedSizeText: String? {
        guard let printed = layout?.printed else { return nil }
        func centimeters(_ points: CGFloat) -> String {
            (Double(points) / PrintLayout.pointsPerMillimeter / 10).formatted(.number.precision(.fractionLength(1)))
        }
        return loc("\(centimeters(printed.width)) × \(centimeters(printed.height)) cm")
    }

    var resolutionText: String? {
        layout.map { loc("\(Int($0.pixelsPerInch.rounded())) pixels per inch") }
    }

    var isLowResolution: Bool { (layout?.pixelsPerInch ?? .infinity) < PrintLayout.lowResolution }
}

/// Puts ImagePir's section in the print panel and keeps it in step with the panel's own
/// controls: borderless printing is a paper size, which can be chosen in either place.
@MainActor
final class PrintOptionsController: NSViewController, @MainActor NSPrintPanelAccessorizing {
    /// Presets saved in the print panel include ImagePir's choices under this key.
    private static let presetKey = "ImagePirLayout"

    let model: PrintOptionsModel
    private let imagePixelSize: CGSize
    private var paperID: String?
    private var preset: String?
    private var isUpdating = false

    /// Changes whenever the preview must be drawn again; observed by the panel.
    @objc private dynamic var revision = 0

    init(settings: PrintSettings, imagePixelSize: CGSize) {
        model = PrintOptionsModel(settings: settings)
        self.imagePixelSize = imagePixelSize
        super.init(nibName: nil, bundle: nil)
        title = "ImagePir"
        model.onChange = { [weak self] in self?.settingsChanged() }
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    override func loadView() {
        let host = NSHostingView(rootView: PrintOptionsView(model: model))
        host.frame.size = host.fittingSize
        view = host
    }

    /// The panel hands over its `NSPrintInfo` here.
    override var representedObject: Any? {
        didSet {
            guard let info = printInfo else { return }
            isUpdating = true
            applyBorder(to: info)
            isUpdating = false
            paperID = PrintPaper.current(in: info)?.id
            finishUpdate(info)
        }
    }

    private var printInfo: NSPrintInfo? { representedObject as? NSPrintInfo }

    // MARK: Changes

    /// A choice in ImagePir's section.
    private func settingsChanged() {
        guard !isUpdating, let info = printInfo else { return }
        isUpdating = true
        applyBorder(to: info)
        isUpdating = false
        paperID = PrintPaper.current(in: info)?.id
        finishUpdate(info)
    }

    /// Something may have changed in the panel: printer, paper, orientation or preset.
    func printInfoChanged() {
        guard let info = printInfo else { return }
        isUpdating = true
        if let saved = info.printSettings[Self.presetKey] as? String, saved != preset,
           let settings = Self.decode(saved) {
            model.settings = settings
            applyBorder(to: info)
        } else if let paper = PrintPaper.current(in: info), paper.id != paperID {
            // The paper size chosen in the panel decides whether there are borders.
            if paper.isBorderless {
                model.settings.border = .borderless
            } else if model.settings.border == .borderless {
                model.settings.border = .minimum
            }
        }
        isUpdating = false
        paperID = PrintPaper.current(in: info)?.id
        finishUpdate(info)
    }

    /// Selects the paper size, with or without borders, that the settings ask for.
    private func applyBorder(to info: NSPrintInfo) {
        let borderless = model.settings.border == .borderless
        guard let paper = PrintPaper.variant(of: info, borderless: borderless) else {
            if borderless { model.settings.border = .minimum }
            return
        }
        if paper.id != PrintPaper.current(in: info)?.id { PrintPaper.select(paper, in: info) }
    }

    /// Refreshes what depends on the print info; redraws the preview only if something
    /// changed, because drawing it leads back to `printInfoChanged`.
    private func finishUpdate(_ info: NSPrintInfo) {
        let layout = PrintLayout(imagePixelSize: imagePixelSize, paperSize: info.paperSize,
                                 imageable: info.imageablePageBounds, settings: model.settings)
        model.canPrintBorderless = PrintPaper.variant(of: info, borderless: true) != nil
        model.paperName = info.localizedPaperName ?? ""
        let encoded = Self.encode(model.settings)
        guard layout != model.layout || encoded != preset else { return }
        willChangeValue(forKey: "localizedSummaryItems")
        model.layout = layout
        preset = encoded
        info.printSettings[Self.presetKey] = encoded
        didChangeValue(forKey: "localizedSummaryItems")
        revision += 1
    }

    static func encode(_ settings: PrintSettings) -> String? {
        let encoder = JSONEncoder()
        encoder.outputFormatting = .sortedKeys // equal settings give equal text
        return (try? encoder.encode(settings)).map { String(decoding: $0, as: UTF8.self) }
    }

    static func decode(_ text: String) -> PrintSettings? {
        try? JSONDecoder().decode(PrintSettings.self, from: Data(text.utf8))
    }

    // MARK: NSPrintPanelAccessorizing

    func localizedSummaryItems() -> [[NSPrintPanel.AccessorySummaryKey: String]] {
        [
            [.itemName: loc("Size"), .itemDescription: model.settings.scaling.title],
            [.itemName: loc("Borders"), .itemDescription: model.settings.border.title],
        ]
    }

    func keyPathsForValuesAffectingPreview() -> Set<String> { ["revision"] }
}

private extension PrintSettings.Scaling {
    var title: String {
        switch self {
        case .fit: loc("Fit")
        case .fill: loc("Fill")
        case .custom: loc("Custom")
        }
    }
}

private extension PrintSettings.Border {
    var title: String {
        switch self {
        case .borderless: loc("Borderless")
        case .minimum: loc("Printer minimum")
        case .custom: loc("Custom")
        }
    }
}

private struct PrintOptionsView: View {
    @Bindable var model: PrintOptionsModel

    var body: some View {
        Grid(alignment: .leadingFirstTextBaseline, horizontalSpacing: 12, verticalSpacing: 10) {
            GridRow {
                Text("Size").gridColumnAlignment(.trailing)
                HStack {
                    Picker(selection: $model.settings.scaling) {
                        ForEach(PrintSettings.Scaling.allCases, id: \.self) { Text(verbatim: $0.title) }
                    } label: {
                        Text("Size")
                    }
                    .fixedSize()
                    if model.settings.scaling == .custom {
                        NumberField(title: loc("Size"), unit: "%", value: $model.settings.percent,
                                    range: PrintSettings.percentRange, step: 5)
                    }
                }
            }
            GridRow {
                Text("Borders")
                VStack(alignment: .leading, spacing: 4) {
                    HStack {
                        Picker(selection: $model.settings.border) {
                            ForEach(PrintSettings.Border.allCases, id: \.self) { border in
                                Text(verbatim: border.title)
                                    .selectionDisabled(border == .borderless && !model.canPrintBorderless)
                            }
                        } label: {
                            Text("Borders")
                        }
                        .fixedSize()
                        if model.settings.border == .custom {
                            NumberField(title: loc("Borders"), unit: "mm", value: $model.settings.borderMillimeters,
                                        range: PrintSettings.borderRange, step: 1)
                        }
                    }
                    // Always takes up its space: the panel doesn't resize the section.
                    Text("This printer or paper size does not support borderless printing")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                        .opacity(model.canPrintBorderless ? 0 : 1)
                        .accessibilityHidden(model.canPrintBorderless)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            GridRow {
                Text("Position")
                PositionPicker(settings: $model.settings)
                    // Its label sits halfway down.
                    .alignmentGuide(.firstTextBaseline) { $0[VerticalAlignment.center] + 4 }
            }
            GridRow {
                Text("Result")
                VStack(alignment: .leading, spacing: 2) {
                    Text(verbatim: model.paperName)
                    Text(verbatim: model.printedSizeText ?? "–")
                    Text(verbatim: model.resolutionText ?? "–")
                    Label("Low resolution: the print may look blurry", systemImage: "exclamationmark.triangle.fill")
                        .font(.caption)
                        .foregroundStyle(.orange)
                        .fixedSize(horizontal: false, vertical: true)
                        .opacity(model.isLowResolution ? 1 : 0)
                        .accessibilityHidden(!model.isLowResolution)
                }
                .monospacedDigit()
            }
        }
        .labelsHidden()
        .padding(16)
        .frame(width: 440, alignment: .leading)
    }
}

/// A number typed in or changed with the arrows, kept within `range`.
private struct NumberField: View {
    let title: String
    let unit: String
    @Binding var value: Double
    let range: ClosedRange<Double>
    let step: Double

    private var limited: Binding<Double> {
        Binding(get: { value }, set: { value = min(max($0, range.lowerBound), range.upperBound) })
    }

    var body: some View {
        HStack(spacing: 4) {
            TextField(title, value: limited, format: .number.precision(.fractionLength(0...1)))
                .multilineTextAlignment(.trailing)
                .frame(width: 48)
            Stepper(title, value: limited, in: range, step: step)
            Text(verbatim: unit).fixedSize()
        }
    }
}

/// Nine squares, one for each place on the sheet.
private struct PositionPicker: View {
    @Binding var settings: PrintSettings

    var body: some View {
        VStack(spacing: 2) {
            ForEach(PrintSettings.Alignment.allCases, id: \.self) { vertical in
                HStack(spacing: 2) {
                    ForEach(PrintSettings.Alignment.allCases, id: \.self) { horizontal in
                        let isSelected = settings.horizontal == horizontal && settings.vertical == vertical
                        Button {
                            settings.horizontal = horizontal
                            settings.vertical = vertical
                        } label: {
                            RoundedRectangle(cornerRadius: 3)
                                .fill(isSelected ? Color.accentColor : Color.primary.opacity(0.15))
                                .frame(width: 22, height: 16)
                        }
                        .buttonStyle(.plain)
                        .help(Self.title(horizontal, vertical))
                        .accessibilityLabel(Self.title(horizontal, vertical))
                        .accessibilityAddTraits(isSelected ? .isSelected : [])
                    }
                }
            }
        }
    }

    private static func title(_ horizontal: PrintSettings.Alignment, _ vertical: PrintSettings.Alignment) -> String {
        switch (vertical, horizontal) {
        case (.start, .start): loc("Top left")
        case (.start, .center): loc("Top")
        case (.start, .end): loc("Top right")
        case (.center, .start): loc("Left")
        case (.center, .center): loc("Center")
        case (.center, .end): loc("Right")
        case (.end, .start): loc("Bottom left")
        case (.end, .center): loc("Bottom")
        case (.end, .end): loc("Bottom right")
        }
    }
}
