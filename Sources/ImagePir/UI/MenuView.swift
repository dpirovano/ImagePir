import AppKit
import Observation
import SwiftUI

/// The sections of the menu, in the order they are listed. To add one: a case here and
/// its view in `MenuView.content`.
enum MenuSection: CaseIterable, Identifiable {
    case display
    case updates
    case about

    var id: Self { self }

    var title: String {
        switch self {
        case .display: loc("Display settings")
        case .updates: loc("Updates")
        case .about: loc("About")
        }
    }

    var icon: String {
        switch self {
        case .display: "photo"
        case .updates: "arrow.down.circle"
        case .about: "info.circle"
        }
    }
}

/// What the menu shows and what its controls do.
@MainActor @Observable
final class MenuModel {
    var section = MenuSection.display
    /// When false, RAW files with a JPEG/HEIC twin are skipped while browsing.
    var opensRawTwins = true
    let updates: UpdateController

    @ObservationIgnored var onOpensRawTwinsChange: ((Bool) -> Void)?
    @ObservationIgnored var onClose: (() -> Void)?

    init(updates: UpdateController) {
        self.updates = updates
    }
}

/// Modal menu over the photo: section titles on the left, the chosen section on the right.
/// A click outside the box closes it.
struct MenuView: View {
    @Bindable var model: MenuModel

    var body: some View {
        ZStack {
            Color.black.opacity(0.55)
                .contentShape(Rectangle())
                .onTapGesture { model.onClose?() }
                .accessibilityHidden(true)

            HStack(spacing: 0) {
                sidebar
                Rectangle().fill(.white.opacity(0.12)).frame(width: 1)
                VStack(alignment: .leading, spacing: 0) {
                    header
                    ScrollView(.vertical) {
                        content
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.horizontal, 20)
                            .padding(.bottom, 20)
                    }
                    .id(model.section) // each section starts scrolled to the top
                }
            }
            .frame(width: 640, height: 420)
            .background(Color(white: 0.11))
            .clipShape(RoundedRectangle(cornerRadius: 12))
            .overlay {
                RoundedRectangle(cornerRadius: 12).strokeBorder(.white.opacity(0.14))
            }
            .shadow(color: .black.opacity(0.5), radius: 30, y: 10)
            .accessibilityAddTraits(.isModal)
        }
        .font(.system(size: 13))
        .focusEffectDisabled()
        .environment(\.colorScheme, .dark)
    }

    private var sidebar: some View {
        VStack(spacing: 2) {
            ForEach(MenuSection.allCases) { section in
                SectionButton(section: section, isSelected: section == model.section) {
                    model.section = section
                }
            }
            Spacer()
        }
        .padding(10)
        .frame(width: 200)
        .background(.white.opacity(0.04))
    }

    private var header: some View {
        HStack {
            Text(verbatim: model.section.title)
                .font(.system(size: 17, weight: .semibold))
                .accessibilityAddTraits(.isHeader)
            Spacer()
            Button {
                model.onClose?()
            } label: {
                Label("Close", systemImage: "xmark.circle.fill")
                    .labelStyle(.iconOnly)
                    .font(.system(size: 18))
                    .foregroundStyle(.white.opacity(0.5))
            }
            .buttonStyle(.plain)
            .help("Close")
        }
        .padding(20)
    }

    @ViewBuilder private var content: some View {
        switch model.section {
        case .display: DisplaySettingsView(model: model)
        case .updates: UpdatesView(updates: model.updates) { model.onClose?() }
        case .about: AboutView()
        }
    }
}

private struct SectionButton: View {
    let section: MenuSection
    let isSelected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Image(systemName: section.icon).frame(width: 18)
                Text(verbatim: section.title).multilineTextAlignment(.leading)
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 7)
            .foregroundStyle(.white.opacity(isSelected ? 1 : 0.75))
            .background(isSelected ? Color.accentColor : .clear, in: RoundedRectangle(cornerRadius: 6))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

private struct DisplaySettingsView: View {
    @Bindable var model: MenuModel

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Toggle("Open RAW with JPEG twin", isOn: Binding(
                get: { model.opensRawTwins },
                set: { value in
                    model.opensRawTwins = value
                    model.onOpensRawTwinsChange?(value)
                }))
                .toggleStyle(.checkbox)
            Text("When off, browsing the folder skips RAW files that have a JPEG or HEIC with the same name")
                .font(.system(size: 11))
                .foregroundStyle(.white.opacity(0.55))
                .fixedSize(horizontal: false, vertical: true)
                .padding(.leading, 20)
        }
    }
}

private struct AboutView: View {
    private static let sourceCode = URL(string: "https://github.com/dpirovano/ImagePir")!
    private static let contact = URL(string: "mailto:imagepir@alpenglow.it")!

    /// "–" when running outside the app bundle (`swift run`).
    private var version: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "–"
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(spacing: 14) {
                Image(nsImage: NSApp.applicationIconImage)
                    .resizable()
                    .frame(width: 64, height: 64)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 3) {
                    Text(verbatim: "ImagePir").font(.system(size: 20, weight: .semibold))
                    Text("Version \(version)")
                        .foregroundStyle(.white.opacity(0.6))
                        .textSelection(.enabled)
                }
            }
            Text("Fast, full-screen image viewer for macOS")
            VStack(alignment: .leading, spacing: 4) {
                Text(verbatim: "© 2026 Daniele Pirovano")
                Text("Free software under the GNU GPL v3, with no warranty")
            }
            .font(.system(size: 12))
            .foregroundStyle(.white.opacity(0.6))
            HStack(spacing: 8) {
                if let license = Bundle.main.url(forResource: "LICENSE", withExtension: "txt") {
                    Button { NSWorkspace.shared.open(license) } label: { Text("License") }
                }
                Button { NSWorkspace.shared.open(Self.sourceCode) } label: { Text("Source code") }
                Button { NSWorkspace.shared.open(Self.contact) } label: { Text("Contact") }
            }
            .buttonStyle(.bordered)
        }
        .fixedSize(horizontal: false, vertical: true)
    }
}
