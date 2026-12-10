import AppKit
import CoreImage
import CoreGraphics

let master = URL(fileURLWithPath: "scripts/icon-master.jpg")
guard let input = CIImage(contentsOf: master) else { fatalError("Missing icon master") }
let context = CIContext()
let fm = FileManager.default
let root = "SwipeClean/Assets.xcassets"
let scale = 1024 / input.extent.width
let resized = input.applyingFilter("CILanczosScaleTransform", parameters: [kCIInputScaleKey: scale, kCIInputAspectRatioKey: 1.0])
guard let original = context.createCGImage(resized, from: CGRect(x: 0, y: 0, width: 1024, height: 1024)) else { fatalError("Icon render failed") }
// Use the same geometry and luminance distribution in every variant. Map colored pixels
// to the exact hue of the matching SwiftUI accent; preserve near-white/neutral pixels.
let themes: [(String, Double, Double, Double)] = [
    ("Pearl", 0.00, 0.56, 0.48), ("Ocean", 0.13, 0.47, 0.88),
    ("Lavender", 0.53, 0.36, 0.88), ("Graphite", 0.43, 0.55, 0.62),
    ("Amber", 0.78, 0.37, 0.10), ("Rose", 0.79, 0.23, 0.46),
    ("Emerald", 0.13, 0.53, 0.27), ("Ruby", 0.77, 0.19, 0.24)
]
let w = 1024, h = 1024
let bitmapInfo = CGBitmapInfo.byteOrder32Big.rawValue | CGImageAlphaInfo.noneSkipLast.rawValue
let space = CGColorSpace(name: CGColorSpace.sRGB)!
func recolor(_ r: Double, _ g: Double, _ b: Double) -> CGImage {
    var bytes = [UInt8](repeating: 255, count: w*h*4)
    return bytes.withUnsafeMutableBytes { ptr in
        guard let ctx = CGContext(data: ptr.baseAddress, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w*4, space: space, bitmapInfo: bitmapInfo) else { fatalError("Bitmap failed") }
        ctx.draw(original, in: CGRect(x: 0, y: 0, width: w, height: h))
        let low = min(r,g,b), high = max(r,g,b)
        let ratios = [(r-low)/(high-low), (g-low)/(high-low), (b-low)/(high-low)]
        let pixels = ptr.bindMemory(to: UInt8.self)
        for i in stride(from: 0, to: w*h*4, by: 4) {
            let a = Double(pixels[i]), b = Double(pixels[i+1]), c = Double(pixels[i+2])
            let lo = min(a,b,c), hi = max(a,b,c)
            let span = hi-lo
            if span < 5 { continue }
            for channel in 0..<3 { pixels[i+channel] = UInt8(max(0,min(255,(lo+span*ratios[channel]).rounded()))) }
        }
        guard let image = ctx.makeImage() else { fatalError("Recolor failed") }
        return image
    }
}
for (name, r, g, b) in themes {
    let cg: CGImage
    if name == "Pearl" { cg = original }
    else if name == "Graphite" {
        let color = resized.applyingFilter("CIColorControls", parameters: [kCIInputSaturationKey: 0.12, kCIInputBrightnessKey: -0.22])
        guard let result = context.createCGImage(color, from: CGRect(x: 0, y: 0, width: w, height: h)) else { fatalError("Graphite failed") }
        cg = result
    } else { cg = recolor(r,g,b) }
    let bmp = NSBitmapImageRep(cgImage: cg)
    guard let png = bmp.representation(using: .png, properties: [:]) else { fatalError("PNG export failed") }
    let set = root + "/" + (name == "Pearl" ? "AppIcon" : "AppIcon" + name) + ".appiconset"
    let preview = root + "/Preview" + name + ".imageset"
    for path in [set, preview] { try fm.createDirectory(atPath: path, withIntermediateDirectories: true) }
    try png.write(to: URL(fileURLWithPath: set + "/AppIcon.png"))
    let previewImage = NSImage(cgImage: cg, size: NSSize(width: 160,height:160))
    let mini = NSImage(size: NSSize(width:160,height:160), flipped:false) { rect in previewImage.draw(in:rect); return true }
    guard let tiff = mini.tiffRepresentation, let miniBitmap = NSBitmapImageRep(data:tiff), let previewPNG = miniBitmap.representation(using:.png, properties:[:]) else { fatalError("Preview export failed") }
    try previewPNG.write(to: URL(fileURLWithPath: preview + "/preview.png"))
    try #"{"images":[{"filename":"AppIcon.png","idiom":"universal","platform":"ios","size":"1024x1024"}],"info":{"author":"xcode","version":1}}"#.write(toFile: set + "/Contents.json", atomically: true, encoding: .utf8)
    try #"{"images":[{"filename":"preview.png","idiom":"universal"}],"info":{"author":"xcode","version":1}}"#.write(toFile: preview + "/Contents.json", atomically: true, encoding: .utf8)
}
