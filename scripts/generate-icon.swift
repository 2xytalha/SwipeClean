import AppKit
import CoreImage

let master = URL(fileURLWithPath: "scripts/icon-master.jpg")
guard let input = CIImage(contentsOf: master) else { fatalError("Missing icon master") }
let context = CIContext()
let fm = FileManager.default
let root = "SwipeClean/Assets.xcassets"
let themes: [(String, Double, Double, Double)] = [
    ("Pearl", 0, 1, 0), ("Ocean", -0.78, 1.15, 0), ("Lavender", -1.65, 0.95, 0), ("Graphite", 0, 0.12, -0.22)
]
for (name, angle, saturation, brightness) in themes {
    let hue = input.applyingFilter("CIHueAdjust", parameters: [kCIInputAngleKey: angle])
    let color = hue.applyingFilter("CIColorControls", parameters: [kCIInputSaturationKey: saturation, kCIInputBrightnessKey: brightness])
    let scale = 1024 / color.extent.width
    let resized = color.applyingFilter("CILanczosScaleTransform", parameters: [kCIInputScaleKey: scale, kCIInputAspectRatioKey: 1.0])
    guard let cg = context.createCGImage(resized, from: CGRect(x: 0, y: 0, width: 1024, height: 1024)) else { fatalError("Icon render failed") }
    let bmp = NSBitmapImageRep(cgImage: cg)
    guard let png = bmp.representation(using: .png, properties: [:]) else { fatalError("PNG export failed") }
    let set = root + "/" + (name == "Pearl" ? "AppIcon" : "AppIcon" + name) + ".appiconset"
    let preview = root + "/Preview" + name + ".imageset"
    for path in [set, preview] { try fm.createDirectory(atPath: path, withIntermediateDirectories: true) }
    try png.write(to: URL(fileURLWithPath: set + "/AppIcon.png"))
    try png.write(to: URL(fileURLWithPath: preview + "/preview.png"))
    try #"{"images":[{"filename":"AppIcon.png","idiom":"universal","platform":"ios","size":"1024x1024"}],"info":{"author":"xcode","version":1}}"#.write(toFile: set + "/Contents.json", atomically: true, encoding: .utf8)
    try #"{"images":[{"filename":"preview.png","idiom":"universal"}],"info":{"author":"xcode","version":1}}"#.write(toFile: preview + "/Contents.json", atomically: true, encoding: .utf8)
}
