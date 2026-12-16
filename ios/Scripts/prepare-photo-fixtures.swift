import Foundation
import ImageIO
import UniformTypeIdentifiers

// CI-only fixture preparation. Preserve the source PNGs and the simulator's
// existing photos. Distinct EXIF dates let XCUITest select our artificial
// images by their actual Photos accessibility labels, never by grid index.
guard CommandLine.arguments.count == 2 else {
    fatalError("Usage: swift ios/Scripts/prepare-photo-fixtures.swift <output-directory>")
}
let directory = URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true)
try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
let fixtures = [
    ("ios/Hour/Resources/sample-garden.png", "garden.jpg", "2001:01:02 03:04:00"),
    ("ios/Hour/Assets.xcassets/AppIcon.appiconset/AppIcon.png", "icon.jpg", "2001:01:03 03:04:00")
]
for (input, filename, timestamp) in fixtures {
    let inputURL = URL(fileURLWithPath: input)
    let outputURL = directory.appendingPathComponent(filename)
    guard let source = CGImageSourceCreateWithURL(inputURL as CFURL, nil),
          let destination = CGImageDestinationCreateWithURL(outputURL as CFURL, UTType.jpeg.identifier as CFString, 1, nil) else {
        fatalError("Cannot prepare fixture: \(input)")
    }
    let properties: [CFString: Any] = [
        kCGImageDestinationLossyCompressionQuality: 0.95,
        kCGImagePropertyExifDictionary: [
            kCGImagePropertyExifDateTimeOriginal: timestamp,
            kCGImagePropertyExifDateTimeDigitized: timestamp,
            kCGImagePropertyExifOffsetTimeOriginal: "+00:00"
        ],
        kCGImagePropertyTIFFDictionary: [kCGImagePropertyTIFFDateTime: timestamp]
    ]
    CGImageDestinationAddImageFromSource(destination, source, 0, properties as CFDictionary)
    guard CGImageDestinationFinalize(destination),
          let result = CGImageSourceCreateWithURL(outputURL as CFURL, nil),
          let metadata = CGImageSourceCopyPropertiesAtIndex(result, 0, nil) as? [CFString: Any],
          let exif = metadata[kCGImagePropertyExifDictionary] as? [CFString: Any],
          exif[kCGImagePropertyExifDateTimeOriginal] as? String == timestamp else {
        fatalError("Fixture EXIF round-trip failed: \(filename)")
    }
    print("\(filename): EXIF DateTimeOriginal=\(timestamp) UTC")
}
