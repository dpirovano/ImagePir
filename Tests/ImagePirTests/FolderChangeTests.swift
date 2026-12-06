import Foundation
import Testing
@testable import ImagePir

@Suite struct FolderReloadTests {
    let dir: URL

    init() throws {
        dir = FileManager.default.temporaryDirectory.appendingPathComponent("ImagePirReload-\(UUID())", isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        for name in ["a.jpg", "b.jpg", "c.jpg", "d.jpg"] {
            try Data().write(to: dir.appendingPathComponent(name))
        }
    }

    private func isImage(_ url: URL) -> Bool { url.pathExtension == "jpg" }
    private func names(_ model: FolderModel) -> [String] { model.files.map(\.lastPathComponent) }

    @Test func keepsTheCurrentFileWhenOthersChange() throws {
        let model = FolderModel(opening: dir.appendingPathComponent("c.jpg"), isSupported: isImage)
        try FileManager.default.removeItem(at: dir.appendingPathComponent("a.jpg"))
        try Data().write(to: dir.appendingPathComponent("e.jpg"))
        let reloaded = model.reloaded(isSupported: isImage)
        #expect(names(reloaded) == ["b.jpg", "c.jpg", "d.jpg", "e.jpg"])
        #expect(reloaded.current?.lastPathComponent == "c.jpg")
    }

    @Test func deletedCurrentFileMovesToTheNextOne() throws {
        let model = FolderModel(opening: dir.appendingPathComponent("b.jpg"), isSupported: isImage)
        try FileManager.default.removeItem(at: dir.appendingPathComponent("b.jpg"))
        let reloaded = model.reloaded(isSupported: isImage)
        #expect(reloaded.current?.lastPathComponent == "c.jpg")
    }

    @Test func deletingTheLastFileSelectsTheNewLast() throws {
        let model = FolderModel(opening: dir.appendingPathComponent("d.jpg"), isSupported: isImage)
        try FileManager.default.removeItem(at: dir.appendingPathComponent("d.jpg"))
        #expect(model.reloaded(isSupported: isImage).current?.lastPathComponent == "c.jpg")
    }

    @Test func emptiedFolder() throws {
        let model = FolderModel(opening: dir.appendingPathComponent("a.jpg"), isSupported: isImage)
        try FileManager.default.removeItem(at: dir)
        let reloaded = model.reloaded(isSupported: isImage)
        #expect(reloaded.isEmpty)
        #expect(reloaded.current == nil)
    }
}

@MainActor @Suite struct FolderChangeTests {
    let dir: URL

    init() throws {
        dir = FileManager.default.temporaryDirectory.appendingPathComponent("ImagePirWatch-\(UUID())", isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        try ImagePipelineTests.writePNG(width: 400, height: 300, to: dir.appendingPathComponent("one.png"))
        try ImagePipelineTests.writePNG(width: 400, height: 300, to: dir.appendingPathComponent("two.png"))
    }

    @Test func watcherReportsAddedFilesOnce() async throws {
        var calls = 0
        let watcher = try #require(FolderWatcher(folder: dir) { calls += 1 })
        try Data().write(to: dir.appendingPathComponent("new1.jpg"))
        try Data().write(to: dir.appendingPathComponent("new2.jpg"))
        try await Task.sleep(for: .milliseconds(900))
        #expect(calls == 1)
        withExtendedLifetime(watcher) {}
    }

    @Test func pipelineForgetsRemovedAndChangedFiles() async throws {
        let one = dir.appendingPathComponent("one.png"), two = dir.appendingPathComponent("two.png")
        let pipeline = ImagePipeline(maxPixelSize: 200)
        _ = await pipeline.load(one)
        _ = await pipeline.load(two)
        #expect(pipeline.forgetStale(keeping: [one, two]).isEmpty)

        // Rewrite "one" with a later modification date, as an editor saving over it would.
        try ImagePipelineTests.writePNG(width: 800, height: 300, to: one)
        try FileManager.default.setAttributes([.modificationDate: Date().addingTimeInterval(60)], ofItemAtPath: one.path)
        let stale = pipeline.forgetStale(keeping: [one])
        #expect(stale == [one, two]) // one changed, two no longer listed
        #expect(pipeline.cachedURLs.isEmpty)

        let reloaded = await pipeline.load(one)
        #expect(reloaded?.image?.originalPixelSize.width == 800)
    }
}
