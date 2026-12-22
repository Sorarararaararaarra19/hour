import Foundation
import ImageIO
import UIKit

enum PhotoProcessor {
    /// Decode a bounded thumbnail so large HEIC/JPEG originals do not expand at full resolution.
    static func jpeg(from data: Data) throws -> Data {
        guard !data.isEmpty, data.count <= 40 * 1024 * 1024 else { throw LibraryError.photoTooLarge }
        guard let source = CGImageSourceCreateWithData(data as CFData, nil),
              let cgImage = CGImageSourceCreateThumbnailAtIndex(source, 0, [
                kCGImageSourceCreateThumbnailFromImageAlways: true,
                kCGImageSourceCreateThumbnailWithTransform: true,
                kCGImageSourceThumbnailMaxPixelSize: 1600
              ] as CFDictionary),
              let jpeg = UIImage(cgImage: cgImage).jpegData(compressionQuality: 0.85) else {
            throw LibraryError.invalidPhoto
        }
        guard jpeg.count <= LibraryStorage.maximumPhotoBytes else { throw LibraryError.photoTooLarge }
        return jpeg
    }
}
