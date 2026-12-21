import AppKit
import Observation
import SwiftUI

/// What the EXIF side panel shows.
@MainActor @Observable
final class ExifPanelModel {
    var sections: [MetadataSection] = []
    var showsAllTags = false
}

/// Side panel listing file data, shooting data and every stored tag.
struct ExifPanelView: View {
    static let width: CGFloat = 340

    @Bindable var model: ExifPanelModel

    var body: some View {
        let readable = model.sections.filter { !$0.isRaw }
        let raw = model.sections.filter(\.isRaw)
        ScrollView(.vertical) {
            VStack(alignment: .leading, spacing: 18) {
                ForEach(readable) { section in
                    SectionView(section: section)
                }
                if !raw.isEmpty {
                    DisclosureGroup(isExpanded: $model.showsAllTags) {
                        VStack(alignment: .leading, spacing: 14) {
                            ForEach(raw) { section in
                                SectionView(section: section, monospaced: true)
                            }
                        }
                        .padding(.top, 8)
                    } label: {
                        Text("ALL TAGS (\(raw.reduce(0) { $0 + $1.rows.count }))")
                            .font(.system(size: 10, weight: .semibold))
                            .foregroundStyle(.white.opacity(0.5))
                            .tracking(0.6)
                    }
                    .tint(.white.opacity(0.6))
                }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 18)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .scrollIndicators(.automatic)
        .frame(width: Self.width)
        .frame(maxHeight: .infinity)
        .background(Color.black.opacity(0.84))
        .overlay(alignment: .leading) {
            Rectangle().fill(.white.opacity(0.12)).frame(width: 1)
        }
        .environment(\.colorScheme, .dark)
    }
}

private struct SectionView: View {
    let section: MetadataSection
    var monospaced = false

    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(section.title.uppercased())
                .font(.system(size: 10, weight: .semibold))
                .foregroundStyle(.white.opacity(0.5))
                .tracking(0.6)
            ForEach(Array(section.rows.enumerated()), id: \.offset) { _, row in
                HStack(alignment: .firstTextBaseline, spacing: 10) {
                    Text(row.label)
                        .foregroundStyle(.white.opacity(0.55))
                        .frame(width: monospaced ? 120 : 118, alignment: .leading)
                        .lineLimit(monospaced ? 2 : 1)
                    Text(row.value)
                        .foregroundStyle(.white.opacity(0.92))
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .font(.system(size: monospaced ? 10.5 : 12, design: monospaced ? .monospaced : .default))
            }
        }
    }
}

/// Hosting view that never takes keyboard focus, so arrow keys keep navigating photos.
final class NonFocusingHostingView<Content: View>: NSHostingView<Content> {
    override var acceptsFirstResponder: Bool { false }

    /// NSHostingView takes clicks even while hidden: without this the closed menu, which
    /// covers the whole window, would steal every other click from the bars below (seen only
    /// with real events in an on-screen window, so no unit test covers it).
    override func hitTest(_ point: NSPoint) -> NSView? {
        isHiddenOrHasHiddenAncestor ? nil : super.hitTest(point)
    }
}
