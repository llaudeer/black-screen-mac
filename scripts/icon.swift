// 사용: swift icon.swift 출력폴더.iconset
import AppKit
let out = CommandLine.arguments[1]
try FileManager.default.createDirectory(atPath: out, withIntermediateDirectories: true)
for base in [16, 32, 128, 256, 512] {
    for scale in [1, 2] {
        let px = base * scale, s = CGFloat(px)
        let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: px, pixelsHigh: px, bitsPerSample: 8, samplesPerPixel: 4,
                                   hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
        NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
        let r = NSRect(x: s * 0.1, y: s * 0.1, width: s * 0.8, height: s * 0.8)
        NSColor(white: 0.03, alpha: 1).setFill()
        NSBezierPath(roundedRect: r, xRadius: s * 0.18, yRadius: s * 0.18).fill()
        // 꺼진 화면과 작은 전원 불빛
        NSColor(white: 0.32, alpha: 1).setStroke()
        let screen = NSBezierPath(roundedRect: NSRect(x: s * 0.24, y: s * 0.36, width: s * 0.52, height: s * 0.34), xRadius: s * 0.03, yRadius: s * 0.03)
        screen.lineWidth = s * 0.022; screen.stroke()
        NSColor(white: 0.95, alpha: 1).setFill()
        let d = s * 0.05
        NSBezierPath(ovalIn: NSRect(x: s * 0.5 - d / 2, y: s * 0.25, width: d, height: d)).fill()
        let name = "icon_\(base)x\(base)" + (scale == 2 ? "@2x" : "") + ".png"
        try rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: out + "/" + name))
    }
}
