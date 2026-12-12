import AppKit

let size = 1024
let pixels = NSSize(width: size, height: size)
let bitmap = NSBitmapImageRep(
    bitmapDataPlanes: nil,
    pixelsWide: size,
    pixelsHigh: size,
    bitsPerSample: 8,
    samplesPerPixel: 4,
    hasAlpha: true,
    isPlanar: false,
    colorSpaceName: .deviceRGB,
    bytesPerRow: 0,
    bitsPerPixel: 0
)!
NSGraphicsContext.saveGraphicsState()
let context = NSGraphicsContext(bitmapImageRep: bitmap)!
NSGraphicsContext.current = context
context.imageInterpolation = .high

let bounds = NSRect(origin: .zero, size: pixels)
let background = NSGradient(
    starting: NSColor(calibratedRed: 0.20, green: 0.08, blue: 0.62, alpha: 1),
    ending: NSColor(calibratedRed: 0.78, green: 0.08, blue: 0.82, alpha: 1)
)!
background.draw(in: bounds, angle: 35)

// A simple, high-contrast open-book mark.
let book = NSBezierPath()
book.lineWidth = 42
book.lineCapStyle = .round
book.lineJoinStyle = .round
book.move(to: NSPoint(x: 512, y: 250))
book.curve(to: NSPoint(x: 170, y: 320),
           controlPoint1: NSPoint(x: 390, y: 300),
           controlPoint2: NSPoint(x: 275, y: 365))
book.line(to: NSPoint(x: 170, y: 735))
book.curve(to: NSPoint(x: 512, y: 650),
           controlPoint1: NSPoint(x: 300, y: 705),
           controlPoint2: NSPoint(x: 415, y: 675))
book.curve(to: NSPoint(x: 854, y: 735),
           controlPoint1: NSPoint(x: 610, y: 675),
           controlPoint2: NSPoint(x: 724, y: 705))
book.line(to: NSPoint(x: 854, y: 320))
book.curve(to: NSPoint(x: 512, y: 250),
           controlPoint1: NSPoint(x: 749, y: 365),
           controlPoint2: NSPoint(x: 634, y: 300))
NSColor.white.setStroke()
book.stroke()

let spine = NSBezierPath()
spine.lineWidth = 30
spine.lineCapStyle = .round
spine.move(to: NSPoint(x: 512, y: 250))
spine.line(to: NSPoint(x: 512, y: 650))
NSColor.white.setStroke()
spine.stroke()

// Minimal page-panel lines on the left and reading lines on the right.
let details = NSBezierPath()
details.lineWidth = 18
details.lineCapStyle = .round
details.move(to: NSPoint(x: 235, y: 520))
details.line(to: NSPoint(x: 420, y: 520))
details.move(to: NSPoint(x: 235, y: 430))
details.line(to: NSPoint(x: 420, y: 430))
details.move(to: NSPoint(x: 600, y: 520))
details.line(to: NSPoint(x: 790, y: 520))
details.move(to: NSPoint(x: 600, y: 430))
details.line(to: NSPoint(x: 790, y: 430))
NSColor.white.withAlphaComponent(0.88).setStroke()
details.stroke()

context.flushGraphics()
NSGraphicsContext.restoreGraphicsState()

let output = URL(fileURLWithPath: "MangaDownloader/Assets.xcassets/AppIcon.appiconset/AppIcon.png")
try FileManager.default.createDirectory(at: output.deletingLastPathComponent(), withIntermediateDirectories: true)
try bitmap.representation(using: .png, properties: [:])!.write(to: output)
print("Generated \(output.path)")
