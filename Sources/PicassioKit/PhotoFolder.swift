import Foundation
import UniformTypeIdentifiers

/// The list of photos to page through, and where to start.
public struct PhotoFolder: Equatable, Sendable {
    public var photos: [URL]
    public var startIndex: Int
    /// macOS refused to list the folder, so only the opened photo is available.
    public var accessDenied: Bool

    public init(photos: [URL], startIndex: Int = 0, accessDenied: Bool = false) {
        self.photos = photos
        self.startIndex = startIndex
        self.accessDenied = accessDenied
    }

    /// - One photo: every photo in its folder, starting there.
    /// - Several photos: just those.
    /// - Folders: the photos inside them.
    public static func opening(_ urls: [URL]) -> PhotoFolder {
        guard urls.count == 1, let url = urls.first else {
            var denied = false
            var photos: [URL] = []
            for url in urls {
                if isDirectory(url) {
                    do { photos += try list(url.resolvingSymlinksInPath()) } catch { denied = true }
                } else {
                    photos.append(url)
                }
            }
            return PhotoFolder(photos: photos, accessDenied: denied)
        }

        if isDirectory(url) {
            do { return PhotoFolder(photos: try list(url.resolvingSymlinksInPath())) } catch {
                return PhotoFolder(photos: [], accessDenied: true)
            }
        }

        guard var photos = try? list(url.deletingLastPathComponent()) else {
            return PhotoFolder(photos: [url], accessDenied: true)
        }
        // Compare names, not URLs: /tmp and /private/tmp are the same folder.
        if let index = photos.firstIndex(where: { $0.lastPathComponent == url.lastPathComponent }) {
            return PhotoFolder(photos: photos, startIndex: index)
        }
        // Opened on purpose, but hidden or without a known extension.
        let index = insertionIndex(of: url, in: photos)
        photos.insert(url, at: index)
        return PhotoFolder(photos: photos, startIndex: index)
    }

    /// Photos directly inside a folder, in the order Finder sorts names.
    public static func list(_ folder: URL) throws -> [URL] {
        try FileManager.default.contentsOfDirectory(
            at: folder,
            includingPropertiesForKeys: [.isDirectoryKey],
            options: [.skipsHiddenFiles]
        )
        .filter { looksLikePhoto($0) && !isDirectory($0) }
        .sorted(by: finderOrder)
    }

    /// Decides by file type, not by ImageIO's list of identifiers: some RAW
    /// extensions (.orf, for one) map to identifiers that list leaves out.
    public static func looksLikePhoto(_ url: URL) -> Bool {
        guard let type = UTType(filenameExtension: url.pathExtension) else { return false }
        if type.conforms(to: .svg) { return false }
        return type.conforms(to: .image) || type.conforms(to: .rawImage)
    }

    public static func insertionIndex(of url: URL, in photos: [URL]) -> Int {
        photos.firstIndex { finderOrder(url, $0) } ?? photos.count
    }

    private static func finderOrder(_ a: URL, _ b: URL) -> Bool {
        a.lastPathComponent.localizedStandardCompare(b.lastPathComponent) == .orderedAscending
    }

    /// True for a link to a folder too.
    public static func isDirectory(_ url: URL) -> Bool {
        var isDirectory: ObjCBool = false
        return FileManager.default.fileExists(atPath: url.path, isDirectory: &isDirectory) && isDirectory.boolValue
    }
}

/// Enough to notice that another app changed a file.
public struct FileFingerprint: Equatable, Sendable {
    public let modified: Date
    public let size: Int

    public init?(_ url: URL) {
        guard let info = try? FileManager.default.attributesOfItem(atPath: url.resolvingSymlinksInPath().path),
              let modified = info[.modificationDate] as? Date,
              let size = info[.size] as? Int
        else { return nil }
        self.modified = modified
        self.size = size
    }
}
