import AppKit
import SwiftUI

/// The bat as shown inside the UI (popover, settings, About): a sprite frame cropped to the bat's
/// bounding box (x 14–24, y 9–22 of the 40 x 24 frame, 11 x 14 px), scaled with nearest neighbour.
/// Loaded from the same frame files as the overlay, so swapping the art updates both.
enum BatPortraitPose: String {
    case idle = "idle_0"
    case blink = "idle_1"
    case sleep = "sleep_0"
}

struct BatPortrait: View {
    var pose: BatPortraitPose = .idle
    /// Pixel scale: 4 gives 44 x 56 pt.
    var scale: CGFloat = 4

    static let cropSize = CGSize(width: 11, height: 14)

    var body: some View {
        Group {
            if let image = Self.image(pose) {
                Image(decorative: image, scale: 1)
                    .resizable()
                    .interpolation(.none)
                    .antialiased(false)
            } else {
                Color.clear
            }
        }
        .frame(width: Self.cropSize.width * scale, height: Self.cropSize.height * scale)
    }

    private static var cache: [BatPortraitPose: CGImage] = [:]

    static func image(_ pose: BatPortraitPose) -> CGImage? {
        if let cached = cache[pose] { return cached }
        guard let url = Bundle.main.resourceURL?.appendingPathComponent("frames/\(pose.rawValue).png"),
              let full = NSImage(contentsOf: url)?.cgImage(forProposedRect: nil, context: nil, hints: nil),
              let cropped = full.cropping(to: CGRect(x: 14, y: 9, width: cropSize.width, height: cropSize.height))
        else { return nil }
        cache[pose] = cropped
        return cropped
    }
}
