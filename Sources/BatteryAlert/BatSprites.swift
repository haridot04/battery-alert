import AppKit

/// The bat frames from BatAssets/frames, plus per-frame hit masks for click testing.
struct BatSprites {
    static let width = 40
    static let height = 24

    private(set) var images: [String: CGImage] = [:]
    /// Opaque pixels (dilated by 1 px so the bat is easier to click). Row 0 is the top row.
    private var masks: [String: [Bool]] = [:]

    init() {
        let dir = Bundle.main.resourceURL?.appendingPathComponent("frames")
        let names = ["fly", "land", "idle", "shake"].flatMap { set in
            (0..<4).map { "\(set)_\($0)" }
        }
        for name in names {
            guard let url = dir?.appendingPathComponent("\(name).png"),
                  let image = NSImage(contentsOf: url)?.cgImage(forProposedRect: nil, context: nil, hints: nil)
            else { continue }
            images[name] = image
            masks[name] = Self.mask(for: image)
        }
        if images.isEmpty { NSLog("BatteryAlert: no bat frames found in \(dir?.path ?? "nil")") }
    }

    func image(_ name: String) -> CGImage? { images[name] }

    /// x, y in sprite pixels with y = 0 at the top.
    func isOpaque(_ name: String, x: Int, y: Int) -> Bool {
        guard let mask = masks[name], (0..<Self.width).contains(x), (0..<Self.height).contains(y) else { return false }
        return mask[y * Self.width + x]
    }

    private static func mask(for image: CGImage) -> [Bool] {
        let w = width, h = height
        var pixels = [UInt8](repeating: 0, count: w * h * 4)
        let drawn = pixels.withUnsafeMutableBytes { buffer -> Bool in
            guard let ctx = CGContext(
                data: buffer.baseAddress, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4,
                space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
            ) else { return false }
            ctx.draw(image, in: CGRect(x: 0, y: 0, width: w, height: h))
            return true
        }
        guard drawn else { return [] }

        // CGContext memory starts at the top row.
        let opaque = (0..<(w * h)).map { pixels[$0 * 4 + 3] > 0 }
        var dilated = opaque
        for y in 0..<h {
            for x in 0..<w where opaque[y * w + x] {
                for dy in -1...1 {
                    for dx in -1...1 {
                        let nx = x + dx, ny = y + dy
                        if (0..<w).contains(nx), (0..<h).contains(ny) { dilated[ny * w + nx] = true }
                    }
                }
            }
        }
        return dilated
    }
}
