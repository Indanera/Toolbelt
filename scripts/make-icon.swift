import AppKit
let px = Int(CommandLine.arguments[2])!
let size = CGFloat(px)
let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: px, pixelsHigh: px, bitsPerSample: 8,
    samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
rep.size = NSSize(width: size, height: size)
NSGraphicsContext.saveGraphicsState()
NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
let rect = NSRect(x: size*0.06, y: size*0.06, width: size*0.88, height: size*0.88)
let path = NSBezierPath(roundedRect: rect, xRadius: size*0.2, yRadius: size*0.2)
NSGradient(starting: NSColor(calibratedRed: 0.13, green: 0.16, blue: 0.38, alpha: 1),
           ending: NSColor(calibratedRed: 0.25, green: 0.72, blue: 0.85, alpha: 1))!.draw(in: path, angle: -60)
let cfg = NSImage.SymbolConfiguration(pointSize: size*0.42, weight: .semibold)
    .applying(.init(paletteColors: [NSColor.white]))
if let sym = NSImage(systemSymbolName: "tray.full.fill", accessibilityDescription: nil)?.withSymbolConfiguration(cfg) {
    let s = sym.size
    sym.draw(in: NSRect(x: (size-s.width)/2, y: (size-s.height)/2, width: s.width, height: s.height))
}
NSGraphicsContext.restoreGraphicsState()
try! rep.representation(using: NSBitmapImageRep.FileType.png, properties: [:])!
    .write(to: URL(fileURLWithPath: CommandLine.arguments[1]))
