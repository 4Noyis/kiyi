import CoreGraphics
import Foundation
import ImageIO

@main
struct Icon {
    static func main() throws {
        let directory = URL(fileURLWithPath: CommandLine.arguments[1])
        for points in [16, 32, 128, 256, 512] {
            for scale in 1...2 {
                let n = points * scale
                let colorSpace = CGColorSpace(name: CGColorSpace.sRGB)!
                let ctx = CGContext(data: nil, width: n, height: n, bitsPerComponent: 8,
                                    bytesPerRow: 0, space: colorSpace,
                                    bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
                let factor = CGFloat(n) / 1024
                ctx.translateBy(x: 0, y: CGFloat(n))
                ctx.scaleBy(x: factor, y: -factor)
                let tile = CGPath(roundedRect: CGRect(x: 100, y: 100, width: 824, height: 824),
                                  cornerWidth: 192, cornerHeight: 192, transform: nil)
                ctx.saveGState()
                ctx.setShadow(offset: CGSize(width: 0, height: -12 * factor), blur: 22 * factor,
                              color: CGColor(gray: 0, alpha: 0.25))
                ctx.addPath(tile)
                ctx.setFillColor(CGColor(red: 0, green: 0.49, blue: 0.55, alpha: 1))
                ctx.fillPath()
                ctx.restoreGState()
                ctx.addPath(tile)
                ctx.clip()
                let gradient = CGGradient(colorSpace: colorSpace,
                    colorComponents: [0.18,0.92,0.82,1, 0,0.68,0.68,1, 0,0.32,0.49,1],
                    locations: [0,0.52,1], count: 3)!
                ctx.drawLinearGradient(gradient, start: CGPoint(x: 220,y: 100),
                    end: CGPoint(x: 770,y: 924), options: [.drawsBeforeStartLocation,.drawsAfterEndLocation])
                ctx.addPath(Wave.path(in: CGRect(x: 167, y: 164, width: 690, height: 690)))
                ctx.setShadow(offset: CGSize(width: 0, height: -12 * factor), blur: 16 * factor,
                              color: CGColor(red: 0, green: 0.21, blue: 0.31, alpha: 0.24))
                ctx.setFillColor(CGColor(gray: 1, alpha: 1))
                ctx.fillPath()
                let name = "icon_\(points)x\(points)" + (scale == 2 ? "@2x" : "") + ".png"
                let file = directory.appendingPathComponent(name)
                let dest = CGImageDestinationCreateWithURL(file as CFURL, "public.png" as CFString, 1, nil)!
                CGImageDestinationAddImage(dest, ctx.makeImage()!, nil)
                precondition(CGImageDestinationFinalize(dest))
            }
        }
    }
}
