import AppKit
import Foundation
import ImageIO
import UniformTypeIdentifiers

public enum ImageLoader {
    public static func load(data: Data, thumbnailMaxPixel: Int = 160) -> ClipboardImage? {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil),
              CGImageSourceGetCount(source) > 0,
              CGImageSourceGetStatus(source) == .statusComplete,
              CGImageSourceGetStatusAtIndex(source, 0) == .statusComplete,
              let cgImage = CGImageSourceCreateImageAtIndex(source, 0, nil)
        else { return nil }

        let type = CGImageSourceGetType(source) as String?
        let pngData: Data
        if type == UTType.png.identifier {
            pngData = data
        } else if let encoded = encode(cgImage, as: .png) {
            pngData = encoded
        } else {
            return nil
        }

        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: thumbnailMaxPixel
        ]
        let thumb = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary) ?? cgImage
        let thumbnail = NSImage(cgImage: thumb, size: NSSize(width: thumb.width, height: thumb.height))

        return ClipboardImage(
            pngData: pngData,
            pixelSize: CGSize(width: cgImage.width, height: cgImage.height),
            thumbnail: thumbnail
        )
    }

    public static func tiffData(fromPNG pngData: Data) -> Data? {
        guard let source = CGImageSourceCreateWithData(pngData as CFData, nil),
              let cgImage = CGImageSourceCreateImageAtIndex(source, 0, nil)
        else { return nil }
        return encode(cgImage, as: .tiff)
    }

    private static func encode(_ image: CGImage, as type: UTType) -> Data? {
        let output = NSMutableData()
        guard let destination = CGImageDestinationCreateWithData(output, type.identifier as CFString, 1, nil) else {
            return nil
        }
        CGImageDestinationAddImage(destination, image, nil)
        guard CGImageDestinationFinalize(destination) else { return nil }
        return output as Data
    }
}
