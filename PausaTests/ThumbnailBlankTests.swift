import CoreGraphics
import Testing
@testable import Pausa

struct ThumbnailBlankTests {
    func image(_ draw: (CGContext) -> Void) -> CGImage {
        let context = CGContext(data: nil, width: 64, height: 40, bitsPerComponent: 8, bytesPerRow: 0,
                                space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        draw(context)
        return context.makeImage()!
    }

    @Test func transparentImageIsBlank() {
        #expect(ThumbnailService.looksBlank(image { _ in }))
    }

    @Test func flatColourIsBlank() {
        #expect(ThumbnailService.looksBlank(image { ctx in
            ctx.setFillColor(gray: 0.2, alpha: 1)
            ctx.fill(CGRect(x: 0, y: 0, width: 64, height: 40))
        }))
    }

    @Test func imageWithContentIsNotBlank() {
        #expect(!ThumbnailService.looksBlank(image { ctx in
            ctx.setFillColor(gray: 1, alpha: 1)
            ctx.fill(CGRect(x: 0, y: 0, width: 64, height: 40))
            ctx.setFillColor(gray: 0, alpha: 1)
            ctx.fill(CGRect(x: 0, y: 0, width: 32, height: 20))
        }))
    }
}
