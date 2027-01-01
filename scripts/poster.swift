// 사용: swift poster.swift 켜짐.png 꺼짐.png 출력.png   (4:5, 1080×1350)
import AppKit
import CoreImage

let W: CGFloat = 1080, H: CGFloat = 1350
/// 원본에서 잘라 쓸 영역(비율, 왼쪽 위 기준). 두 장에 똑같이 적용한다.
let crop = (x: 0.40, y: 0.325, w: 0.60)
let photo = NSSize(width: 960, height: 390)

func load(_ path: String) throws -> NSImage {
    let r = NSBitmapImageRep(data: try Data(contentsOf: URL(fileURLWithPath: path)))!
    let k = CGFloat(r.pixelsWide) / 2720
    eraseLogo(r, x: Int(1462 * k), y: Int(1048 * k), w: Int(86 * k), h: Int(44 * k))
    // 폰에서 보이도록 두 장을 똑같이 밝힌다
    let ci = CIImage(bitmapImageRep: r)!.applyingFilter("CIExposureAdjust", parameters: ["inputEV": 0.7])
    let cg = CIContext().createCGImage(ci, from: ci.extent)!
    return NSImage(cgImage: cg, size: NSSize(width: cg.width, height: cg.height))
}

/// 본체 윗면의 로고를 양옆 평균색으로 메운다
func eraseLogo(_ r: NSBitmapImageRep, x: Int, y: Int, w: Int, h: Int) {
    func avg(_ x0: Int, _ y0: Int) -> [CGFloat] {
        var s: [CGFloat] = [0, 0, 0]
        for yy in y0 - 4...y0 + 4 { for xx in x0..<x0 + 10 {
            let c = r.colorAt(x: xx, y: yy)!
            s[0] += c.redComponent / 90; s[1] += c.greenComponent / 90; s[2] += c.blueComponent / 90
        } }
        return s
    }
    for yy in y..<y + h {
        let a = avg(x - 10, yy), b = avg(x + w, yy)
        for i in 0..<w {
            let t = CGFloat(i) / CGFloat(w - 1), n = CGFloat.random(in: -0.012...0.012)
            let m = (0..<3).map { min(1, max(0, a[$0] + (b[$0] - a[$0]) * t + n)) }
            r.setColor(NSColor(deviceRed: m[0], green: m[1], blue: m[2], alpha: 1), atX: x + i, y: yy)
        }
    }
}

let out = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(W), pixelsHigh: Int(H), bitsPerSample: 8, samplesPerPixel: 4,
                           hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: out)
NSGraphicsContext.current!.imageInterpolation = .high
let paper = NSColor(srgbRed: 0.925, green: 0.91, blue: 0.875, alpha: 1), ink = NSColor(white: 0.07, alpha: 1)
paper.setFill(); NSRect(x: 0, y: 0, width: W, height: H).fill()

func text(_ s: String, _ size: CGFloat, _ weight: NSFont.Weight, _ color: NSColor, x: CGFloat, top: CGFloat) {
    let p = NSMutableParagraphStyle(); p.lineHeightMultiple = 1.05
    let a = NSAttributedString(string: s, attributes: [.font: NSFont.systemFont(ofSize: size, weight: weight),
        .kern: -size * 0.02, .foregroundColor: color, .paragraphStyle: p])
    a.draw(at: NSPoint(x: x, y: H - top - a.size().height))
}
func place(_ img: NSImage, top: CGFloat, label: String) {
    let r = NSRect(x: 60, y: H - top - photo.height, width: photo.width, height: photo.height)
    let w = img.size.width * crop.w, h = w * photo.height / photo.width
    img.draw(in: r, from: NSRect(x: img.size.width * crop.x, y: img.size.height * (1 - crop.y) - h, width: w, height: h),
             operation: .copy, fraction: 1)
    text(label, 34, .semibold, .white, x: 84, top: top + 22)
}

text("검은 영상을 틀어도\n모니터는 켜져 있습니다", 76, .bold, ink, x: 58, top: 60)
place(try load(CommandLine.arguments[1]), top: 270, label: "검은 영상")
place(try load(CommandLine.arguments[2]), top: 672, label: "검은화면 앱")
text("모니터는 끄고, 맥은 계속 돌립니다", 46, .bold, ink, x: 59, top: 1096)
text("맥용 앱 ‘검은화면’. 버튼을 누르면 5초 뒤 화면을 끄고\n8시간 동안 맥이 잠들지 않게 합니다.", 31, .regular, NSColor(white: 0.25, alpha: 1), x: 60, top: 1166)
text("AI로 만든 연출 사진 · LCD 모니터 기준", 22, .regular, NSColor(white: 0.42, alpha: 1), x: 60, top: 1284)
try out.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: CommandLine.arguments[3]))

var sum = 0.0, n = 0.0
for y in stride(from: 0, to: Int(H), by: 6) { for x in stride(from: 0, to: Int(W), by: 6) {
    let c = out.colorAt(x: x, y: y)!
    sum += 0.2126 * c.redComponent + 0.7152 * c.greenComponent + 0.0722 * c.blueComponent; n += 1
} }
print(String(format: "평균 밝기 %.0f/255", sum / n * 255))
