import Foundation
import Testing
@testable import PicassioKit

@Suite struct FolderTests {
    @Test func openingOnePhotoLoadsItsFolderInFinderOrder() throws {
        let folder = try TestFolder()
        for name in ["IMG_10.jpg", "IMG_2.JPG", "IMG_1.heic", "b.arw", "c.orf", "d.CR3", "e.webp", "notes.txt", "clip.mov", "logo.svg", ".hidden.jpg"] {
            try folder.touch(name)
        }
        try FileManager.default.createDirectory(at: folder.file("album.jpg"), withIntermediateDirectories: true)
        let result = PhotoFolder.opening([folder.file("IMG_2.JPG")])
        #expect(result.photos.map(\.lastPathComponent) == ["b.arw", "c.orf", "d.CR3", "e.webp", "IMG_1.heic", "IMG_2.JPG", "IMG_10.jpg"])
        #expect(result.photos[result.startIndex].lastPathComponent == "IMG_2.JPG")
        #expect(!result.accessDenied)
    }

    @Test func openingSeveralPhotosShowsOnlyThose() throws {
        let folder = try TestFolder()
        for name in ["a.jpg", "b.jpg", "c.jpg"] { try folder.touch(name) }
        let result = PhotoFolder.opening([folder.file("c.jpg"), folder.file("a.jpg")])
        #expect(result.photos.map(\.lastPathComponent) == ["c.jpg", "a.jpg"])
        #expect(result.startIndex == 0)
    }

    @Test func openingAFolderStartsAtItsFirstPhoto() throws {
        let folder = try TestFolder()
        for name in ["b.jpg", "a.png"] { try folder.touch(name) }
        let result = PhotoFolder.opening([folder.url])
        #expect(result.photos.map(\.lastPathComponent) == ["a.png", "b.jpg"])
        #expect(result.startIndex == 0)
    }

    @Test func aLinkToAFolderOpensLikeTheFolder() throws {
        let folder = try TestFolder(), elsewhere = try TestFolder()
        for name in ["b.jpg", "a.png"] { try folder.touch(name) }
        let link = elsewhere.file("link")
        try FileManager.default.createSymbolicLink(at: link, withDestinationURL: folder.url)
        let result = PhotoFolder.opening([link])
        #expect(result.photos.map(\.lastPathComponent) == ["a.png", "b.jpg"])
        #expect(!result.accessDenied)
    }

    @Test func aPhotoWithoutAnExtensionIsStillShown() throws {
        let folder = try TestFolder()
        for name in ["a.jpg", "photo", "z.jpg"] { try folder.touch(name) }
        let result = PhotoFolder.opening([folder.file("photo")])
        #expect(result.photos.map(\.lastPathComponent) == ["a.jpg", "photo", "z.jpg"])
        #expect(result.startIndex == 1)
    }

    @Test func anUnreadableFolderStillShowsTheOpenedPhoto() throws {
        let folder = try TestFolder()
        let photo = try folder.touch("a.jpg")
        try FileManager.default.setAttributes([.posixPermissions: 0o300], ofItemAtPath: folder.url.path)
        defer { try? FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: folder.url.path) }
        let result = PhotoFolder.opening([photo])
        #expect(result.photos == [photo])
        #expect(result.accessDenied)
    }
}
