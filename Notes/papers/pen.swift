import CoreGraphics
import Foundation
import HandwritingEngine
import ImageIO
// pen <hands> <jobs.json: [{id,hand,text}]> <out.json: id -> svg path, height>
struct Job: Decodable { var id, hand, text: String }
struct Out: Encodable { var d: String; var height: Double }
let a = CommandLine.arguments
var out: [String: Out] = [:]
func n(_ v: CGFloat) -> String { String(format: "%.1f", v) }
for j in try JSONDecoder().decode([Job].self, from: Data(contentsOf: URL(fileURLWithPath: a[2]))) {
  let hand = try Hand(file: Data(contentsOf: URL(fileURLWithPath: "\(a[1])/\(j.hand).json")))
  let p = Composer(style: PageStyle(margin: 96, largestXHeight: 34, smallestXHeight: 23, lineHeight: 3.6, minimumHeight: 1180, emptyLine: 0.75, neatness: 0.6)).compose([.text(j.text)], in: hand, seed: 5)
  let c = CGContext(data: nil, width: 1000, height: Int(p.size.height), bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
  c.translateBy(x: 0, y: p.size.height); c.scaleBy(x: 1, y: -1)
  for s in p.strokes { c.addPath(Ink.outline(s.points, width: p.penWidth * s.weight)); c.fillPath() }
  let u = CGImageDestinationCreateWithURL(URL(fileURLWithPath: "\(a[3])/\(j.id).png") as CFURL, "public.png" as CFString, 1, nil)!
  CGImageDestinationAddImage(u, c.makeImage()!, nil); CGImageDestinationFinalize(u); print(j.id, p.size) }
