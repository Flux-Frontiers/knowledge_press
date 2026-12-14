// © 2026 Eric G. Suchanek, PhD -- Flux-Frontiers -- SPDX-License-Identifier: LicenseRef-Flux-Frontiers-Proprietary
// The Knowledge Press. Not redistributable; see app/LICENSE.
//
// Compares two Forest Viewer snapshots pixel by pixel, for `make forest-picture-check`.
//
//   swift scripts/forest_picture_diff.swift A.png B.png [--limit SHARE]
//
// Prints the largest difference in any channel (0-255), the share of pixels that differ at
// all, and the share that differ by more than 8. Exits 1 when that last share is over the
// limit (default 0.0001): the ray-traced picture differs from itself by up to about 11 on a
// few pixels a million, so small, rare differences are noise and a changed picture is not.

import AppKit

func pixels(_ path: String) -> (width: Int, height: Int, bytes: [UInt8]) {
    guard let image = NSImage(contentsOfFile: path)?.cgImage(forProposedRect: nil, context: nil, hints: nil) else {
        FileHandle.standardError.write(Data("cannot read \(path)\n".utf8))
        exit(2)
    }
    let (w, h) = (image.width, image.height)
    var bytes = [UInt8](repeating: 0, count: w * h * 4)
    let context = CGContext(
        data: &bytes, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4,
        space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!
    context.draw(image, in: CGRect(x: 0, y: 0, width: w, height: h))
    return (w, h, bytes)
}

var args = Array(CommandLine.arguments.dropFirst())
var limit = 0.0001
if let i = args.firstIndex(of: "--limit"), i + 1 < args.count {
    limit = Double(args[i + 1]) ?? limit
    args.removeSubrange(i...i + 1)
}
guard args.count == 2 else {
    FileHandle.standardError.write(Data("usage: forest_picture_diff.swift A.png B.png [--limit SHARE]\n".utf8))
    exit(2)
}
let a = pixels(args[0]), b = pixels(args[1])
guard a.width == b.width, a.height == b.height else {
    print("sizes differ: \(a.width)x\(a.height) and \(b.width)x\(b.height)")
    exit(1)
}
var largest = 0, differ = 0, far = 0
for p in stride(from: 0, to: a.bytes.count, by: 4) {
    let d = (0..<3).map { abs(Int(a.bytes[p + $0]) - Int(b.bytes[p + $0])) }.max()!
    largest = max(largest, d)
    if d > 0 { differ += 1 }
    if d > 8 { far += 1 }
}
let count = Double(a.width * a.height)
print(String(format: "max %d, differing %.2e, by more than 8 %.2e", largest, Double(differ) / count, Double(far) / count))
exit(Double(far) / count > limit ? 1 : 0)
