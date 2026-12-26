// Captions raw Android screenshots for Google Play:
//   swift tool/frame_screenshots.swift <raw dir> <out dir>
// Raw shots are full-screen emulator captures (1080x2400) named <key>.png;
// the status bar is cropped off before framing.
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
let statusBar = 96  // pixels cropped from the top of each raw shot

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
  let img = NSBitmapImageRep(data: try! Data(contentsOf: URL(fileURLWithPath: path)))!.cgImage!
  return img.cropping(to: CGRect(x: 0, y: statusBar, width: img.width, height: img.height - statusBar))!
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
