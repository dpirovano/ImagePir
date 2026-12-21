import AppKit
import SwiftUI

/// The "Updates" section of the menu: the preference, the manual check and what came of it.
struct UpdatesView: View {
    @Bindable var updates: UpdateController
    let close: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            VStack(alignment: .leading, spacing: 4) {
                Toggle("Check for updates automatically", isOn: $updates.checksAutomatically)
                    .toggleStyle(.checkbox)
                Text("Once a day, ImagePir asks GitHub whether there is a new version")
                    .font(.system(size: 11))
                    .foregroundStyle(.white.opacity(0.55))
                    .padding(.leading, 20)
            }
            Button { updates.checkNow() } label: { Text("Check now") }
                .disabled(isBusy)
            outcome
        }
        .buttonStyle(.bordered)
        .fixedSize(horizontal: false, vertical: true)
    }

    private var isBusy: Bool {
        switch updates.state {
        case .checking, .downloading: true
        default: false
        }
    }

    @ViewBuilder private var outcome: some View {
        switch updates.state {
        case .idle:
            EmptyView()
        case .checking:
            progress(loc("Checking for updates…"))
        case .upToDate:
            Label("ImagePir is up to date", systemImage: "checkmark.circle.fill")
        case .available(let update):
            proposal(update)
        case .downloading(let update):
            progress(loc("Downloading ImagePir \(update.version.description)…"))
        case .downloaded(let file):
            Text("The new version is in the Downloads folder. Quit ImagePir, open the zip and replace the old app with the new one.")
            Button { NSWorkspace.shared.activateFileViewerSelecting([file]) } label: { Text("Show in Finder") }
        case .failed(let error):
            Label { Text(verbatim: message(error)) } icon: { Image(systemName: "exclamationmark.triangle.fill") }
            Button { NSWorkspace.shared.open(UpdateChecker.releasesPage) } label: { Text("Open the GitHub page") }
        }
    }

    private func progress(_ text: String) -> some View {
        HStack(spacing: 8) {
            ProgressView().controlSize(.small)
            Text(verbatim: text)
        }
    }

    @ViewBuilder private func proposal(_ update: AvailableUpdate) -> some View {
        Text("ImagePir \(update.version.description) is available")
            .font(.system(size: 15, weight: .semibold))
        HStack(spacing: 8) {
            Button { updates.download(update) } label: {
                if update.download != nil { Text("Download") } else { Text("Open the GitHub page") }
            }
            .buttonStyle(.borderedProminent)
            Button(action: close) { Text("Later") }
            Button {
                updates.skip(update)
                close()
            } label: { Text("Skip this version") }
        }
        if !update.summary.isEmpty {
            Text(verbatim: update.summary)
                .font(.system(size: 12))
                .foregroundStyle(.white.opacity(0.75))
                .textSelection(.enabled)
        }
    }

    private func message(_ error: UpdateError) -> String {
        switch error {
        case .network: loc("Unable to reach GitHub. Check your internet connection.")
        case .rateLimited: loc("Too many requests to GitHub. Try again in an hour.")
        case .invalidResponse, .unknownCurrentVersion: loc("Unable to check for updates. Try again later.")
        case .corruptedDownload: loc("The downloaded file was damaged and has been deleted. Try again.")
        case .cannotSave: loc("Unable to save the file in the Downloads folder.")
        }
    }
}
