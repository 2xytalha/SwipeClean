import AppKit
let size = NSSize(width: 1024, height: 1024)
let image = NSImage(size: size, flipped: false) { rect in
    NSColor(calibratedRed: 0.055, green: 0.09, blue: 0.10, alpha: 1).setFill()
    NSBezierPath(rect: rect).fill()
    let back = NSBezierPath(roundedRect: NSRect(x: 315, y: 235, width: 430, height: 520), xRadius: 75, yRadius: 75)
    NSColor(calibratedRed: 0.18, green: 0.34, blue: 0.32, alpha: 1).setFill()
    back.fill()
    let front = NSBezierPath(roundedRect: NSRect(x: 240, y: 290, width: 430, height: 520), xRadius: 75, yRadius: 75)
    NSColor(calibratedRed: 0.38, green: 0.94, blue: 0.76, alpha: 1).setFill()
    front.fill()
    let check = NSBezierPath()
    check.move(to: NSPoint(x: 340, y: 550))
    check.line(to: NSPoint(x: 425, y: 465))
    check.line(to: NSPoint(x: 570, y: 620))
    check.lineWidth = 42
    check.lineCapStyle = .round
    check.lineJoinStyle = .round
    NSColor(calibratedRed: 0.055, green: 0.09, blue: 0.10, alpha: 1).setStroke()
    check.stroke()
    return true
}
guard let tiff = image.tiffRepresentation,
      let bitmap = NSBitmapImageRep(data: tiff),
      let png = bitmap.representation(using: .png, properties: [:]) else { fatalError("Icon generation failed") }
try png.write(to: URL(fileURLWithPath: "SwipeClean/Assets.xcassets/AppIcon.appiconset/AppIcon.png"))
