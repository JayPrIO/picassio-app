import Foundation
import ImageIO
import Testing
@testable import PicassioKit

/// Files made to attack or trick the app, which may arrive as a download and
/// load just by being in the same folder.
@Suite(.serialized) struct HostileFileTests {
    @Test func aPDFNamedLikeAPhotoIsRefused() throws {
        let folder = try TestFolder(), url = folder.file("a.jpg")
        var page = CGRect(x: 0, y: 0, width: 200, height: 100)
        let pdf = try #require(CGContext(url as CFURL, mediaBox: &page, nil))
        pdf.beginPDFPage(nil); pdf.fill(page); pdf.endPDFPage(); pdf.closePDF()
        #expect(throws: PhotoError.unreadable("a.jpg")) { try PhotoFile(url) }
    }

    @Test func everyPhotoTypeMacOSReadsIsAccepted() throws {
        let folder = try TestFolder()
        for type in try #require(CGImageDestinationCopyTypeIdentifiers() as? [String]) where type != "com.adobe.pdf" {
            let url = folder.file("a-\(type)")
            guard let output = CGImageDestinationCreateWithURL(url as CFURL, type as CFString, 1, nil) else { continue }
            CGImageDestinationAddImage(output, Fixture.grey(0.5, size: 128), nil)
            // Some types need special pixels, and some can't be read back.
            guard CGImageDestinationFinalize(output), let source = CGImageSourceCreateWithURL(url as CFURL, nil),
                  CGImageSourceCreateImageAtIndex(source, 0, nil) != nil else { continue }
            #expect(throws: Never.self, "\(type)") { try PhotoFile(url) }
        }
    }

    @Test func aPictureOverTheSizeLimitIsRefusedUnread() throws {
        let folder = try TestFolder(), url = folder.file("a.png")
        Fixture.write([Fixture.corners(width: 240, height: 160)], type: "public.png", to: url)
        #expect(throws: Never.self) { try PhotoFile(url, maxPixels: 240 * 160) }
        #expect(throws: PhotoError.tooLarge("a.png")) { try PhotoFile(url, maxPixels: 240 * 160 - 1) }
    }

    @Test func croppingRemovesPicturesHiddenInTheMetadata() throws {
        let folder = try TestFolder(), url = folder.file("a.jpg")
        let xmp = """
        <x:xmpmeta xmlns:x="adobe:ns:meta/"><rdf:RDF xmlns:rdf="http://www.w3.org/1999/02/22-rdf-syntax-ns#">
        <rdf:Description rdf:about="" xmlns:xmp="http://ns.adobe.com/xap/1.0/" xmlns:g="http://ns.adobe.com/xap/1.0/g/img/"
         xmlns:dc="http://purl.org/dc/elements/1.1/" xmlns:GImage="http://ns.google.com/photos/1.0/image/"
         xmlns:GDepth="http://ns.google.com/photos/1.0/depthmap/" GImage:Data="GOOGLE-ORIGINAL" GDepth:Data="GOOGLE-DEPTH">
        <dc:creator><rdf:Seq><rdf:li>PHOTOGRAPHER</rdf:li></rdf:Seq></dc:creator>
        <xmp:Thumbnails><rdf:Alt><rdf:li rdf:parseType="Resource"><g:image>ADOBE-PREVIEW</g:image></rdf:li></rdf:Alt></xmp:Thumbnails>
        </rdf:Description></rdf:RDF></x:xmpmeta>
        """
        let metadata = try #require(CGImageMetadataCreateFromXMPData(Data(xmp.utf8) as CFData))
        let output = try #require(CGImageDestinationCreateWithURL(url as CFURL, "public.jpeg" as CFString, 1, nil))
        CGImageDestinationAddImageAndMetadata(output, Fixture.corners(), metadata, nil)
        #expect(CGImageDestinationFinalize(output))
        func contains(_ text: String) throws -> Bool { try Data(contentsOf: url).range(of: Data(text.utf8)) != nil }
        let hidden = ["ADOBE-PREVIEW", "GOOGLE-ORIGINAL", "GOOGLE-DEPTH"]
        for text in hidden + ["PHOTOGRAPHER"] { #expect(try contains(text), "\(text) should start out in the file") }

        var recipe = EditRecipe()
        recipe.crop = CGRect(x: 0, y: 0, width: 0.5, height: 0.5)
        try ImageWriter.save(url, recipe: recipe)
        for text in hidden { #expect(try !contains(text), "\(text)") }
        #expect(try contains("PHOTOGRAPHER"))
    }

    @Test func anHDRLayerMustFitItsData() {
        func layout(_ width: Int, _ height: Int, _ row: Int, bytes: Int, format: Int = 0x4C30_3038) -> ImageWriter.GainMapLayout? {
            .init(["Width": width, "Height": height, "BytesPerRow": row, "PixelFormat": format], byteCount: bytes)
        }
        #expect(layout(120, 80, 128, bytes: 128 * 80) != nil)
        #expect(layout(120, 80, 128, bytes: 128 * 80 - 1) == nil, "too little data")
        #expect(layout(200, 80, 128, bytes: 128 * 80) == nil, "rows longer than their bytes")
        #expect(layout(120, .max, 128, bytes: 128 * 80) == nil, "size too big to multiply")
        #expect(layout(-1, 80, 128, bytes: 128 * 80) == nil && layout(120, 0, 128, bytes: 0) == nil)
        #expect(layout(120, 80, 128, bytes: 128 * 80, format: 0) == nil)
    }
}
