import Foundation

/// Calls back (on the main thread, at most every 0.3 s) when files are added to, removed
/// from or renamed in a folder, or when the folder itself goes away.
@MainActor
final class FolderWatcher {
    private let source: DispatchSourceFileSystemObject
    private let onChange: @MainActor () -> Void
    private var pending: Task<Void, Never>?

    init?(folder: URL, onChange: @escaping @MainActor () -> Void) {
        let descriptor = open(folder.path, O_EVTONLY)
        guard descriptor >= 0 else { return nil }
        self.onChange = onChange
        source = DispatchSource.makeFileSystemObjectSource(
            fileDescriptor: descriptor, eventMask: [.write, .delete, .rename], queue: .main)
        source.setEventHandler { [weak self] in
            MainActor.assumeIsolated { self?.schedule() }
        }
        source.setCancelHandler { close(descriptor) }
        source.resume()
    }

    isolated deinit {
        pending?.cancel()
        source.cancel()
    }

    /// Several events usually arrive together (a copy, an atomic save): report them once.
    private func schedule() {
        pending?.cancel()
        pending = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(300))
            guard !Task.isCancelled else { return }
            self?.onChange()
        }
    }
}
