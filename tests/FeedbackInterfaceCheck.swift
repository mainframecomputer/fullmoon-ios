// Created by Sébastien DAGUIN
import CoreGraphics
import Foundation
import ImageIO

let url = URL(fileURLWithPath: CommandLine.arguments[1])
guard let source = CGImageSourceCreateWithURL(url as CFURL, nil),
      let image = CGImageSourceCreateImageAtIndex(source, 0, nil)
else { exit(1) }

let width = 144
let height = 224
var pixels = [UInt8](repeating: 0, count: width * height)
let visible = pixels.withUnsafeMutableBytes { bytes in
    guard let context = CGContext(
        data: bytes.baseAddress, width: width, height: height,
        bitsPerComponent: 8, bytesPerRow: width, space: CGColorSpaceCreateDeviceGray(),
        bitmapInfo: CGImageAlphaInfo.none.rawValue
    ) else { return false }
    context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
    // Ignore system bars and require several rows of contrasting detail inside the form.
    let detailedRows = (24..<(height - 24)).filter { row in
        let offset = row * width
        return (8..<(width - 8)).filter { column in
            abs(Int(bytes[offset + column]) - Int(bytes[offset + column - 1])) > 20
        }.count >= 4
    }
    return detailedRows.count >= 12
}
exit(visible ? 0 : 1)
