import AppKit
import CoreGraphics
let size = 1024
let ctx = CGContext(data: nil, width: size, height: size, bitsPerComponent: 8, bytesPerRow: size * 4, space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!
ctx.translateBy(x: 0, y: CGFloat(size))
ctx.scaleBy(x: CGFloat(size)/120, y: -CGFloat(size)/120)
ctx.setFillColor(red: 72.0/255, green: 86.0/255, blue: 217.0/255, alpha: 1)
ctx.fill(CGRect(x: 0, y: 0, width: 120, height: 120))
ctx.setFillColor(red: 1, green: 1, blue: 1, alpha: 1)
let p = CGMutablePath()
p.move(to: CGPoint(x: 31, y: 37)); p.addLine(to: CGPoint(x: 55, y: 37))
p.addCurve(to: CGPoint(x: 89, y: 66), control1: CGPoint(x: 77, y: 37), control2: CGPoint(x: 89, y: 49))
p.addCurve(to: CGPoint(x: 55, y: 95), control1: CGPoint(x: 89, y: 84), control2: CGPoint(x: 77, y: 95))
p.addLine(to: CGPoint(x: 31, y: 95)); p.closeSubpath()
p.move(to: CGPoint(x: 46, y: 51)); p.addLine(to: CGPoint(x: 55, y: 51))
p.addCurve(to: CGPoint(x: 73, y: 66), control1: CGPoint(x: 66, y: 51), control2: CGPoint(x: 73, y: 57))
p.addCurve(to: CGPoint(x: 55, y: 81), control1: CGPoint(x: 73, y: 75), control2: CGPoint(x: 66, y: 81))
p.addLine(to: CGPoint(x: 46, y: 81)); p.closeSubpath()
ctx.addPath(p); ctx.fillPath(using: .evenOdd)
ctx.setFillColor(red: 184.0/255, green: 192.0/255, blue: 1, alpha: 1)
for (x,y,r) in [(83.0,30.0,6.0),(97.0,19.0,3.5),(95.0,41.0,4.0)] {
    ctx.fillEllipse(in: CGRect(x:x-r,y:y-r,width:r*2,height:r*2))
}
let png = NSBitmapImageRep(cgImage: ctx.makeImage()!).representation(using: .png, properties: [:])!
let root = "SwipeClean/Assets.xcassets"
for set in ["AppIcon.appiconset", "DustletMark.imageset"] {
    let folder = root + "/" + set
    try FileManager.default.createDirectory(atPath: folder, withIntermediateDirectories: true)
    try png.write(to: URL(fileURLWithPath: folder + "/mark.png"))
    let json = set.hasSuffix("appiconset") ? #"{"images":[{"filename":"mark.png","idiom":"universal","platform":"ios","size":"1024x1024"}],"info":{"author":"xcode","version":1}}"# : #"{"images":[{"filename":"mark.png","idiom":"universal"}],"info":{"author":"xcode","version":1}}"#
    try json.write(toFile: folder + "/Contents.json", atomically: true, encoding: .utf8)
}
