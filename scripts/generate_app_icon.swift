import AppKit

let size = 1024
let pixels = NSSize(width: size, height: size)
let bitmap = NSBitmapImageRep(
    bitmapDataPlanes: nil, pixelsWide: size, pixelsHigh: size,
    bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true,
    isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0
)!
NSGraphicsContext.saveGraphicsState()
let context = NSGraphicsContext(bitmapImageRep: bitmap)!
NSGraphicsContext.current = context
context.imageInterpolation = .high
let bounds = NSRect(origin: .zero, size: pixels)

let red = NSColor(calibratedRed: 0.96, green: 0.035, blue: 0.045, alpha: 1)
let deepRed = NSColor(calibratedRed: 0.43, green: 0.012, blue: 0.025, alpha: 1)
let background = NSGradient(starting: red, ending: NSColor(calibratedRed: 0.72, green: 0.012, blue: 0.025, alpha: 1))!
background.draw(in: bounds, angle: 35)

// Subtle manga-panel collage behind the central mark.
let panelColor = deepRed.withAlphaComponent(0.48)
panelColor.setFill()
let panels: [NSRect] = [
    NSRect(x: -45, y: 675, width: 510, height: 390),
    NSRect(x: 485, y: 675, width: 590, height: 390),
    NSRect(x: -65, y: 285, width: 410, height: 350),
    NSRect(x: 690, y: 285, width: 410, height: 350),
    NSRect(x: 160, y: -80, width: 390, height: 350),
    NSRect(x: 560, y: -80, width: 390, height: 350)
]
for (index, rect) in panels.enumerated() {
    let path = NSBezierPath(roundedRect: rect, xRadius: 26, yRadius: 26)
    path.fill()
    let eye = NSBezierPath()
    eye.lineWidth = 17
    eye.lineCapStyle = .round
    let y = rect.midY
    eye.move(to: NSPoint(x: rect.minX + 85, y: y))
    eye.curve(to: NSPoint(x: rect.minX + 245, y: y),
              controlPoint1: NSPoint(x: rect.minX + 125, y: y + 55),
              controlPoint2: NSPoint(x: rect.minX + 205, y: y + 55))
    eye.move(to: NSPoint(x: rect.minX + 165, y: y + 5))
    eye.line(to: NSPoint(x: rect.minX + 165, y: y - 35))
    eye.stroke()
    if index.isMultiple(of: 2) {
        let slash = NSBezierPath()
        slash.lineWidth = 13
        slash.move(to: NSPoint(x: rect.minX + 35, y: rect.minY + 35))
        slash.line(to: NSPoint(x: rect.maxX - 35, y: rect.maxY - 35))
        slash.stroke()
    }
}

// White open manga-book symbol with a deep-red lower edge.
let shadow = NSBezierPath()
shadow.lineWidth = 52
shadow.lineCapStyle = .round
shadow.lineJoinStyle = .round
shadow.move(to: NSPoint(x: 512, y: 205))
shadow.curve(to: NSPoint(x: 135, y: 285),
             controlPoint1: NSPoint(x: 370, y: 275), controlPoint2: NSPoint(x: 245, y: 340))
shadow.line(to: NSPoint(x: 135, y: 690))
shadow.curve(to: NSPoint(x: 512, y: 605),
             controlPoint1: NSPoint(x: 280, y: 660), controlPoint2: NSPoint(x: 405, y: 630))
shadow.curve(to: NSPoint(x: 889, y: 690),
             controlPoint1: NSPoint(x: 620, y: 630), controlPoint2: NSPoint(x: 744, y: 660))
shadow.line(to: NSPoint(x: 889, y: 285))
shadow.curve(to: NSPoint(x: 512, y: 205),
             controlPoint1: NSPoint(x: 779, y: 340), controlPoint2: NSPoint(x: 654, y: 275))
deepRed.setStroke()
shadow.stroke()

let book = NSBezierPath()
book.lineWidth = 39
book.lineCapStyle = .round
book.lineJoinStyle = .round
book.move(to: NSPoint(x: 512, y: 245))
book.curve(to: NSPoint(x: 165, y: 320),
           controlPoint1: NSPoint(x: 385, y: 300), controlPoint2: NSPoint(x: 270, y: 360))
book.line(to: NSPoint(x: 165, y: 705))
book.curve(to: NSPoint(x: 512, y: 625),
           controlPoint1: NSPoint(x: 300, y: 675), controlPoint2: NSPoint(x: 410, y: 650))
book.curve(to: NSPoint(x: 859, y: 705),
           controlPoint1: NSPoint(x: 614, y: 650), controlPoint2: NSPoint(x: 724, y: 675))
book.line(to: NSPoint(x: 859, y: 320))
book.curve(to: NSPoint(x: 512, y: 245),
           controlPoint1: NSPoint(x: 754, y: 360), controlPoint2: NSPoint(x: 639, y: 300))
NSColor.white.setStroke()
book.stroke()

let spine = NSBezierPath()
spine.lineWidth = 30
spine.lineCapStyle = .round
spine.move(to: NSPoint(x: 512, y: 245))
spine.line(to: NSPoint(x: 512, y: 625))
NSColor.white.setStroke()
spine.stroke()

context.flushGraphics()
NSGraphicsContext.restoreGraphicsState()

let output = URL(fileURLWithPath: "MangaDownloader/Assets.xcassets/AppIcon.appiconset/AppIcon.png")
try FileManager.default.createDirectory(at: output.deletingLastPathComponent(), withIntermediateDirectories: true)
try bitmap.representation(using: .png, properties: [:])!.write(to: output)
print("Generated \(output.path)")
