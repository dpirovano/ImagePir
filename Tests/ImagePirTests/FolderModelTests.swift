import Foundation
import Testing
@testable import ImagePir

@Suite struct FolderModelTests {
    let dir: URL

    init() throws {
        dir = FileManager.default.temporaryDirectory
            .appendingPathComponent("ImagePirTests-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        for name in ["IMG_10.jpg", "IMG_2.jpg", "img_1.JPG", "notes.txt", ".hidden.jpg", "b.heic"] {
            try Data().write(to: dir.appendingPathComponent(name))
        }
        try FileManager.default.createDirectory(
            at: dir.appendingPathComponent("sub.jpg", isDirectory: true), withIntermediateDirectories: true)
    }

    private func isImage(_ url: URL) -> Bool { ["jpg", "heic"].contains(url.pathExtension.lowercased()) }

    @Test func listsOnlyVisibleImageFilesInNaturalOrder() {
        let model = FolderModel(opening: dir, isSupported: isImage)
        #expect(model.files.map(\.lastPathComponent) == ["b.heic", "img_1.JPG", "IMG_2.jpg", "IMG_10.jpg"])
        #expect(model.index == 0)
    }

    @Test func openingAFileSelectsIt() {
        let model = FolderModel(opening: dir.appendingPathComponent("IMG_2.jpg"), isSupported: isImage)
        #expect(model.current?.lastPathComponent == "IMG_2.jpg")
        #expect(model.index == 2)
    }

    @Test func navigationStopsAtTheEnds() {
        var model = FolderModel(opening: dir.appendingPathComponent("IMG_10.jpg"), isSupported: isImage)
        #expect(model.next() == false)
        #expect(model.previous() == true)
        #expect(model.current?.lastPathComponent == "IMG_2.jpg")
        #expect(model.first() == true)
        #expect(model.previous() == false)
        #expect(model.last() == true)
        #expect(model.current?.lastPathComponent == "IMG_10.jpg")
    }

    @Test func unlistedFileStaysReachable() {
        let model = FolderModel(opening: dir.appendingPathComponent("notes.txt"), isSupported: isImage)
        #expect(model.current?.lastPathComponent == "notes.txt")
        #expect(model.files.count == 5)
    }

    @Test func emptyFolder() throws {
        let empty = dir.appendingPathComponent("sub.jpg", isDirectory: true)
        let model = FolderModel(opening: empty, isSupported: isImage)
        #expect(model.isEmpty)
        #expect(model.current == nil)
    }

    // MARK: RAW twins

    private func isRaw(_ url: URL) -> Bool { ["cr3", "nef"].contains(url.pathExtension.lowercased()) }
    private func isPhoto(_ url: URL) -> Bool { isImage(url) || isRaw(url) }

    @Test func rawTwinsAreRemovedOnlyWhenADevelopedTwinExists() {
        let folder = URL(fileURLWithPath: "/photos")
        let files = ["IMG_1.CR3", "img_1.jpg", "IMG_2.CR3", "IMG_3.NEF", "IMG_3.HEIC"]
            .map { folder.appendingPathComponent($0) }
        let kept = FolderModel.removingRawTwins(files, isRaw: isRaw).map(\.lastPathComponent)
        #expect(kept == ["img_1.jpg", "IMG_2.CR3", "IMG_3.HEIC"])
    }

    @Test func hidingRawTwinsSelectsTheTwinOfTheShownRaw() throws {
        for name in ["IMG_2.CR3", "solo.nef"] { try Data().write(to: dir.appendingPathComponent(name)) }
        let model = FolderModel(opening: dir.appendingPathComponent("IMG_2.CR3"), isSupported: isPhoto, isRaw: isRaw)
        #expect(model.files.count == 6)
        let hidden = model.reloaded(hidesRawTwins: true, isSupported: isPhoto, isRaw: isRaw)
        #expect(hidden.files.map(\.lastPathComponent) == ["b.heic", "img_1.JPG", "IMG_2.jpg", "IMG_10.jpg", "solo.nef"])
        #expect(hidden.current?.lastPathComponent == "IMG_2.jpg")
        let shown = hidden.reloaded(hidesRawTwins: false, isSupported: isPhoto, isRaw: isRaw)
        #expect(shown.files.count == 6)
        #expect(shown.current?.lastPathComponent == "IMG_2.jpg")
    }

    @Test func rawOpenedExplicitlyStaysReachable() throws {
        try Data().write(to: dir.appendingPathComponent("IMG_2.CR3"))
        let model = FolderModel(opening: dir.appendingPathComponent("IMG_2.CR3"), hidesRawTwins: true,
                                isSupported: isPhoto, isRaw: isRaw)
        #expect(model.current?.lastPathComponent == "IMG_2.CR3")
        #expect(model.reloaded(isSupported: isPhoto, isRaw: isRaw).current?.lastPathComponent == "IMG_2.CR3")
    }
}
