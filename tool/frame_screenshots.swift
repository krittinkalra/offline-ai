// Captions raw Android screenshots for Google Play:
//   swift tool/frame_screenshots.swift <raw dir> <out dir>
// Raw shots are full-screen emulator captures (1080x2400) named <key>.png.
// The emulator's status bar icons are white on a light background, so it is
// repainted with a clean dark one; that keeps the space above the app bar.
import AppKit

let raw = CommandLine.arguments[1], out = CommandLine.arguments[2]
let shots: [(String, String, String)] = [
  ("chat", "Private AI, fully offline", "Chats never leave your phone"),
  ("devices", "Run big models on several devices", "Split one model across your phones and computers"),
  ("download", "Download models in the app", "Thousands of free models from Hugging Face"),
  ("memory", "It remembers the conversation", "Your chat history stays on the device"),
  ("cloud", "Cloud models, if you want them", "Use your own key for OpenAI, Anthropic and more"),
  ("free", "Free and open source", "No ads, no account, every feature free"),
]
let statusBar = 96  // height of the status bar in each raw shot

func canvas(_ w: Int, _ h: Int, _ path: String, _ draw: (CGContext) -> Void) {
  let sp = CGColorSpace(name: CGColorSpace.sRGB)!
  let c = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: 0, space: sp,
                    bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!
  // The app's primary blue (0xFF3B5EEA) down to a deeper navy.
  let g = CGGradient(colorsSpace: sp, colors: [
    CGColor(srgbRed: 0.23, green: 0.37, blue: 0.92, alpha: 1),
    CGColor(srgbRed: 0.06, green: 0.12, blue: 0.42, alpha: 1)] as CFArray, locations: [0, 1])!
  c.drawLinearGradient(g, start: CGPoint(x: 0, y: h), end: CGPoint(x: w, y: 0), options: [])
  NSGraphicsContext.current = NSGraphicsContext(cgContext: c, flipped: false)
  c.interpolationQuality = .high
  draw(c)
  let rep = NSBitmapImageRep(cgImage: c.makeImage()!)
  try! rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: path))
}
func text(_ s: String, _ size: Double, _ weight: NSFont.Weight, _ color: NSColor) -> NSAttributedString {
  NSAttributedString(string: s, attributes: [.font: NSFont.systemFont(ofSize: size, weight: weight),
                                             .foregroundColor: color])
}
func centred(_ t: NSAttributedString, _ w: Double, _ y: Double) {
  // Wraps to 86% of the width and centres each line on y.
  let maxW = w * 0.86
  let r = t.boundingRect(with: NSSize(width: maxW, height: 1000), options: [.usesLineFragmentOrigin])
  let p = NSMutableParagraphStyle()
  p.alignment = .center
  let m = NSMutableAttributedString(attributedString: t)
  m.addAttribute(.paragraphStyle, value: p, range: NSRange(location: 0, length: m.length))
  m.draw(with: NSRect(x: (w - maxW) / 2, y: y - r.height / 2, width: maxW, height: r.height),
         options: [.usesLineFragmentOrigin])
}
func image(_ path: String) -> CGImage {
  let rep = NSBitmapImageRep(data: try! Data(contentsOf: URL(fileURLWithPath: path)))!
  let img = rep.cgImage!, w = img.width, h = img.height
  // The app's background, just below the status bar.
  let bg = rep.colorAt(x: w / 2, y: statusBar + 8)!.usingColorSpace(.sRGB)!
  let c = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: 0,
                    space: CGColorSpace(name: CGColorSpace.sRGB)!,
                    bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!
  c.draw(img, in: CGRect(x: 0, y: 0, width: w, height: h))
  let top = Double(h - statusBar), mid = top + Double(statusBar) / 2
  c.setFillColor(bg.cgColor)
  c.fill(CGRect(x: 0, y: top, width: Double(w), height: Double(statusBar)))
  let ink = CGColor(srgbRed: 0.11, green: 0.11, blue: 0.13, alpha: 1)
  NSGraphicsContext.current = NSGraphicsContext(cgContext: c, flipped: false)
  let time = text("9:41", 38, .semibold, NSColor(cgColor: ink)!)
  time.draw(at: NSPoint(x: 64, y: mid - time.size().height / 2))
  // Signal bars and a battery on the right.
  c.setFillColor(ink)
  for i in 0..<4 {
    let bh = 10.0 + Double(i) * 7
    c.fill(CGRect(x: Double(w) - 178 + Double(i) * 11, y: mid - 15, width: 7, height: bh))
  }
  let bx = Double(w) - 116, by = mid - 13
  c.setStrokeColor(ink)
  c.setLineWidth(3)
  c.addPath(CGPath(roundedRect: CGRect(x: bx, y: by, width: 46, height: 26), cornerWidth: 6, cornerHeight: 6, transform: nil))
  c.strokePath()
  c.fill(CGRect(x: bx + 5, y: by + 5, width: 36, height: 16))
  c.fill(CGRect(x: bx + 48, y: by + 8, width: 4, height: 10))
  return c.makeImage()!
}

let (W, H) = (1080, 1920)
for (i, shot) in shots.enumerated() {
  let path = "\(raw)/\(shot.0).png"
  guard FileManager.default.fileExists(atPath: path) else { continue }
  let img = image(path), w = Double(W), h = Double(H)
  canvas(W, H, "\(out)/android_\(i + 1)_\(shot.0).png") { c in
    // Caption and subline in the top 20%, the screen below it.
    centred(text(shot.1, w * 0.066, .bold, .white), w, h * 0.905)
    centred(text(shot.2, w * 0.036, .regular, NSColor(white: 1, alpha: 0.82)), w, h * 0.835)
    let boxH = h * 0.77, sw = boxH * Double(img.width) / Double(img.height)
    let r = CGRect(x: (w - sw) / 2, y: h * 0.03, width: sw, height: boxH)
    let rad = sw * 0.06
    c.setShadow(offset: CGSize(width: 0, height: -12), blur: 40,
                color: CGColor(srgbRed: 0, green: 0, blue: 0, alpha: 0.35))
    c.addPath(CGPath(roundedRect: r, cornerWidth: rad, cornerHeight: rad, transform: nil))
    c.setFillColor(.white)
    c.fillPath()
    c.setShadow(offset: .zero, blur: 0)
    c.addPath(CGPath(roundedRect: r, cornerWidth: rad, cornerHeight: rad, transform: nil))
    c.clip()
    c.draw(img, in: r)
    c.resetClip()
  }
}
