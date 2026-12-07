import Observation
import SwiftUI

/// What the bottom bar shows and what its controls do.
@MainActor @Observable
final class BottomBarModel {
    /// nil when the photo is fitted to the screen, otherwise the zoom (1 = 100%).
    var zoom: CGFloat?
    /// When false, RAW files with a JPEG/HEIC twin are skipped while browsing.
    var opensRawTwins = true

    @ObservationIgnored var onZoom: ((CGFloat?) -> Void)?
    @ObservationIgnored var onOpensRawTwinsChange: ((Bool) -> Void)?

    var zoomText: String {
        guard let zoom else { return "Adatta" }
        return "\(Int((zoom * 100).rounded()))%"
    }
}

/// Bar that slides in from the bottom edge: zoom presets and the RAW twin filter.
struct BottomBarView: View {
    static let height: CGFloat = 44

    @Bindable var model: BottomBarModel

    var body: some View {
        HStack(spacing: 8) {
            Button {
                model.onZoom?(nil)
            } label: {
                Label("Reset zoom", systemImage: "arrow.counterclockwise")
            }
            .help("Torna ad adatta allo schermo")

            Divider().frame(height: 18)

            ZoomButton(title: "Adatta", isOn: model.zoom == nil) { model.onZoom?(nil) }
            ZoomButton(title: "100%", isOn: model.zoom == 1) { model.onZoom?(1) }
            ZoomButton(title: "200%", isOn: model.zoom == 2) { model.onZoom?(2) }

            Text(model.zoomText)
                .font(.system(size: 12).monospacedDigit())
                .foregroundStyle(.white.opacity(0.6))
                .frame(minWidth: 48, alignment: .leading)
                .padding(.leading, 4)

            Spacer(minLength: 16)

            Toggle("Apri RAW con JPG gemello", isOn: Binding(
                get: { model.opensRawTwins },
                set: { value in
                    model.opensRawTwins = value
                    model.onOpensRawTwinsChange?(value)
                }))
                .toggleStyle(.checkbox)
                .help("Se disattivato, scorrendo la cartella i RAW con un JPG o HEIC dello stesso nome vengono saltati")
        }
        .buttonStyle(.bordered)
        .controlSize(.small)
        .font(.system(size: 12))
        .padding(.horizontal, 16)
        .frame(height: Self.height)
        .frame(maxWidth: .infinity)
        .background(Color.black.opacity(0.84))
        .overlay(alignment: .top) {
            Rectangle().fill(.white.opacity(0.12)).frame(height: 1)
        }
        .focusEffectDisabled()
        .environment(\.colorScheme, .dark)
    }
}

private struct ZoomButton: View {
    let title: String
    let isOn: Bool
    let action: () -> Void

    var body: some View {
        Button(title, action: action)
            .tint(isOn ? .accentColor : nil)
            .buttonStyle(.bordered)
    }
}
