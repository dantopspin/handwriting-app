import CoreGraphics
import Foundation

/// Turns pen positions into the shape of the ink. Slow parts of a stroke are thicker, as with
/// a real pen.
public enum Ink {
    /// - Parameters:
    ///   - width: the usual line width, in the same unit as the points.
    ///   - time: draw only what the pen has written by this moment of the stroke.
    public static func outline(_ points: [InkPoint], width: Double, until time: Double = .infinity) -> CGPath {
        let path = CGMutablePath()
        guard let first = points.first else { return path }
        let line = smooth(points, step: max(width * 0.6, 0.01))
        let speeds = zip(line, line.dropFirst()).map { a, b in
            hypot(b.x - a.x, b.y - a.y) / max(b.t - a.t, 0.0005)
        }
        let usual = speeds.isEmpty ? 1 : max(speeds.sorted()[speeds.count / 2], 0.0001)

        // A dot is pressed onto the paper, so it is a little rounder than a line.
        let isDot = points.allSatisfy { hypot($0.x - first.x, $0.y - first.y) < width }
        var radius = width / 2 * (isDot ? 1.35 : 1)
        var previous: (CGPoint, Double)?
        for (index, point) in line.enumerated() where point.t - first.t <= time {
            let speed = speeds.isEmpty ? usual : speeds[min(index, speeds.count - 1)]
            let target = isDot ? radius : width / 2 * min(1.18, max(0.8, 1.12 - 0.12 * speed / usual))
            radius += (target - radius) * 0.18
            let center = CGPoint(x: point.x, y: point.y)
            path.addEllipse(in: CGRect(x: center.x - radius, y: center.y - radius, width: 2 * radius, height: 2 * radius))
            if let (last, lastRadius) = previous { bridge(path, last, lastRadius, center, radius) }
            previous = (center, radius)
        }
        return path
    }

    private static func bridge(_ path: CGMutablePath, _ a: CGPoint, _ ra: Double, _ b: CGPoint, _ rb: Double) {
        let length = hypot(b.x - a.x, b.y - a.y)
        guard length > 0.0001 else { return }
        let nx = -(b.y - a.y) / length, ny = (b.x - a.x) / length
        // Every bridge turns the same way as the ellipses, so overlaps never cut holes in the ink.
        path.addLines(between: [
            CGPoint(x: a.x - nx * ra, y: a.y - ny * ra), CGPoint(x: b.x - nx * rb, y: b.y - ny * rb),
            CGPoint(x: b.x + nx * rb, y: b.y + ny * rb), CGPoint(x: a.x + nx * ra, y: a.y + ny * ra),
        ])
        path.closeSubpath()
    }

    /// A smooth curve through the pen positions with evenly spaced points.
    static func smooth(_ points: [InkPoint], step: Double) -> [InkPoint] {
        guard points.count > 2 else { return points }
        var result = [points[0]]
        for i in 0..<(points.count - 1) {
            let p0 = points[max(i - 1, 0)], p1 = points[i], p2 = points[i + 1], p3 = points[min(i + 2, points.count - 1)]
            let count = min(24, max(1, Int((hypot(p2.x - p1.x, p2.y - p1.y) / step).rounded(.up))))
            for j in 1...count {
                let u = Double(j) / Double(count)
                func curve(_ a: Double, _ b: Double, _ c: Double, _ d: Double) -> Double {
                    0.5 * (2 * b + (c - a) * u + (2 * a - 5 * b + 4 * c - d) * u * u + (3 * b - a - 3 * c + d) * u * u * u)
                }
                result.append(InkPoint(x: curve(p0.x, p1.x, p2.x, p3.x), y: curve(p0.y, p1.y, p2.y, p3.y),
                                       t: p1.t + (p2.t - p1.t) * u))
            }
        }
        return result
    }
}

extension Page {
    /// The usual width of the ink line on this page.
    public var penWidth: Double { xHeight * 0.125 }

    /// Dark ink on plain white, for reading the page back.
    func image(scale: Double) -> CGImage? {
        let width = Int(size.width * scale), height = Int(size.height * scale)
        guard let context = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
                                      space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.none.rawValue)
        else { return nil }
        context.setFillColor(gray: 1, alpha: 1)
        context.fill(CGRect(x: 0, y: 0, width: width, height: height))
        context.translateBy(x: 0, y: Double(height))
        context.scaleBy(x: scale, y: -scale)
        context.setFillColor(gray: 0.1, alpha: 1)
        for stroke in strokes {
            context.addPath(Ink.outline(stroke.points, width: penWidth))
            context.fillPath(using: .winding)
        }
        return context.makeImage()
    }
}
