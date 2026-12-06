import AppKit
import Observation
import SwiftUI

/// What the top-left overlay shows.
@MainActor @Observable
final class InfoOverlayModel {
    var lines: [String] = []
    /// "3 / 120" — position of the photo in its folder.
    var position: String?
    var isVisible: Bool {
        didSet { UserDefaults.standard.set(isVisible, forKey: Self.visibleKey) }
    }

    private static let visibleKey = "InfoOverlayVisible"

    init() {
        isVisible = UserDefaults.standard.object(forKey: Self.visibleKey) as? Bool ?? true
    }

    func update(metadata: PhotoMetadata?, index: Int, count: Int) {
        lines = metadata?.overlayLines() ?? []
        setPosition(index: index, count: count)
    }

    func setPosition(index: Int, count: Int) {
        position = count > 0 ? "\(index + 1) / \(count)" : nil
    }
}

/// Semi-transparent box with the main facts about the photo.
struct InfoOverlayView: View {
    let model: InfoOverlayModel

    var body: some View {
        if model.isVisible, !model.lines.isEmpty {
            VStack(alignment: .leading, spacing: 3) {
                ForEach(Array(model.lines.enumerated()), id: \.offset) { index, line in
                    if index == 0 {
                        HStack(alignment: .firstTextBaseline, spacing: 8) {
                            Text(line).font(.system(size: 13, weight: .semibold))
                            if let position = model.position {
                                Text(position).font(.system(size: 11)).foregroundStyle(.white.opacity(0.6))
                            }
                        }
                    } else {
                        Text(line).font(.system(size: 12))
                    }
                }
            }
            .monospacedDigit()
            .foregroundStyle(.white.opacity(0.92))
            .lineLimit(1)
            .padding(.horizontal, 12)
            .padding(.vertical, 9)
            .background(.black.opacity(0.45), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
            .shadow(color: .black.opacity(0.3), radius: 4)
            .fixedSize()
        }
    }
}

/// Hosting view that lets every click through to the canvas below.
final class PassthroughHostingView<Content: View>: NSHostingView<Content> {
    override func hitTest(_ point: NSPoint) -> NSView? { nil }
}
