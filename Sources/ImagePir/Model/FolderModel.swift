import Foundation

/// The image files of one folder, in Finder order, plus the one being shown.
struct FolderModel {
    let folder: URL
    private(set) var files: [URL]
    private(set) var index: Int

    var current: URL? { files.indices.contains(index) ? files[index] : nil }
    var isEmpty: Bool { files.isEmpty }

    /// Opens a file (selecting it within its folder) or a folder (selecting its first image).
    init(opening url: URL, isSupported: (URL) -> Bool = SupportedTypes.isSupported) {
        let url = url.standardizedFileURL
        let isDirectory = (try? url.resourceValues(forKeys: [.isDirectoryKey]))?.isDirectory ?? false
        folder = isDirectory ? url : url.deletingLastPathComponent()
        files = Self.listImages(in: folder, isSupported: isSupported)
        index = 0
        if !isDirectory {
            if let found = files.firstIndex(where: { $0.lastPathComponent == url.lastPathComponent }) {
                index = found
            } else {
                // A file whose type ImageIO doesn't list may still decode: keep it reachable.
                files.append(url)
                files.sort(by: Self.finderOrder)
                index = files.firstIndex(of: url) ?? 0
            }
        }
    }

    /// The folder listed again: the current file stays selected if it still exists,
    /// otherwise the file now at the same position is.
    func reloaded(isSupported: (URL) -> Bool = SupportedTypes.isSupported) -> FolderModel {
        var copy = self
        copy.files = Self.listImages(in: folder, isSupported: isSupported)
        if let current, !copy.files.contains(current), FileManager.default.fileExists(atPath: current.path) {
            copy.files.append(current) // opened although its type isn't listed: keep it reachable
            copy.files.sort(by: Self.finderOrder)
        }
        if let current, let found = copy.files.firstIndex(of: current) {
            copy.index = found
        } else {
            copy.index = min(index, max(copy.files.count - 1, 0))
        }
        return copy
    }

    static func listImages(in folder: URL, isSupported: (URL) -> Bool) -> [URL] {
        let keys: [URLResourceKey] = [.isRegularFileKey, .contentTypeKey]
        let contents = (try? FileManager.default.contentsOfDirectory(
            at: folder, includingPropertiesForKeys: keys, options: [.skipsHiddenFiles])) ?? []
        return contents
            .filter { (try? $0.resourceValues(forKeys: [.isRegularFileKey]))?.isRegularFile == true }
            .filter(isSupported)
            .map(\.standardizedFileURL)
            .sorted(by: finderOrder)
    }

    /// Finder-like "natural" order: IMG_2 before IMG_10, case-insensitive.
    static func finderOrder(_ a: URL, _ b: URL) -> Bool {
        a.lastPathComponent.localizedStandardCompare(b.lastPathComponent) == .orderedAscending
    }

    // MARK: Navigation (returns true if the index changed)

    @discardableResult mutating func next() -> Bool { move(to: index + 1) }
    @discardableResult mutating func previous() -> Bool { move(to: index - 1) }
    @discardableResult mutating func first() -> Bool { move(to: 0) }
    @discardableResult mutating func last() -> Bool { move(to: files.count - 1) }

    @discardableResult mutating func move(to newIndex: Int) -> Bool {
        guard files.indices.contains(newIndex), newIndex != index else { return false }
        index = newIndex
        return true
    }
}
