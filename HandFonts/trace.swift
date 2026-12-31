import CoreGraphics
import CoreText
import Foundation
import ImageIO
// trace <font.ttf> <out.json> [map.png] : letter outlines -> pen strokes. Run it through make.py.
let a = CommandLine.arguments
let desc = (CTFontManagerCreateFontDescriptorsFromURL(URL(filePath: a[1]) as CFURL) as! [CTFontDescriptor])[0]
let U = 100.0  // pixels per x-height
func path(_ f: CTFont, _ c: Character) -> CGPath? {
  let u = Array(String(c).utf16); var g = [CGGlyph](repeating: 0, count: u.count)
  guard CTFontGetGlyphsForCharacters(f, u, &g, u.count), g[0] != 0 else { return nil }
  return CTFontCreatePathForGlyph(f, g[0], nil) }
let probe = CTFontCreateWithFontDescriptor(desc, 1000, nil)
let xh = path(probe, "x")!.boundingBoxOfPath.maxY
let font = CTFontCreateWithFontDescriptor(desc, 1000 * U / xh, nil)
struct P: Hashable { var x, y: Int }
struct V { var x, y: Double
  static func - (l: V, r: V) -> V { V(x: l.x - r.x, y: l.y - r.y) }
  var len: Double { hypot(x, y) } }
struct Edge { var a, b: Int; var pts: [V]; var length: Double }

func trace(_ outline: CGPath) -> [[V]] {
  let b = outline.boundingBoxOfPath; let pad = 20.0
  let w = Int(b.width + 2 * pad), h = Int(b.height + 2 * pad); var px = [UInt8](repeating: 0, count: w * h)
  let c = CGContext(data: &px, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w, space: CGColorSpaceCreateDeviceGray(), bitmapInfo: 0)!
  c.translateBy(x: pad - b.minX, y: pad - b.minY); c.setFillColor(gray: 1, alpha: 1); c.addPath(outline); c.fillPath(using: .winding); c.flush()
  // soften rough edges
  func blur(_ s: [Double]) -> [Double] { var s = s; for _ in 0..<2 { for (dx, dy) in [(1, 0), (0, 1)] { var o = s
      for y in 2..<h-2 { for x in 2..<w-2 { var t = 0.0; for k in -2...2 { t += s[(y + k * dy) * w + x + k * dx] }; o[y * w + x] = t / 5 } }; s = o } }; return s }
  let whole = px
  var on = blur(px.map { Double($0) / 255 }).map { $0 > 0.45 }
  // fill pinholes
  var seen = [Bool](repeating: false, count: w * h)
  for s in 0..<w*h where !on[s] && !seen[s] { var q = [s], i = 0; seen[s] = true
    while i < q.count { let p = q[i]; i += 1; let x = p % w, y = p / w
      for (dx, dy) in [(1,0),(-1,0),(0,1),(0,-1)] { let nx = x + dx, ny = y + dy; if nx >= 0, ny >= 0, nx < w, ny < h, !on[ny*w+nx], !seen[ny*w+nx] { seen[ny*w+nx] = true; q.append(ny*w+nx) } } }
    if q.count < 40 { q.forEach { on[$0] = true } } }
  // distance to the edge (chamfer)
  var d = on.map { $0 ? 1e6 : 0.0 }
  for y in 1..<h-1 { for x in 1..<w-1 { let i = y*w+x; d[i] = min(d[i], d[i-1]+1, d[i-w]+1, d[i-w-1]+1.414, d[i-w+1]+1.414) } }
  for y in (1..<h-1).reversed() { for x in (1..<w-1).reversed() { let i = y*w+x; d[i] = min(d[i], d[i+1]+1, d[i+w]+1, d[i+w+1]+1.414, d[i+w-1]+1.414) } }
  // thin (Zhang-Suen)
  let ring = [-w, -w+1, 1, w+1, w, w-1, -1, -w-1]; var changed = true
  while changed { changed = false
    for step in 0..<2 { var kill: [Int] = []
      for y in 1..<h-1 { for x in 1..<w-1 { let i = y*w+x; guard on[i] else { continue }
        let n = ring.map { on[i+$0] }; let cnt = n.count { $0 }; guard cnt >= 2, cnt <= 6 else { continue }
        var t = 0; for k in 0..<8 where !n[k] && n[(k+1)%8] { t += 1 }; guard t == 1 else { continue }
        if step == 0 ? (n[0] && n[2] && n[4]) || (n[2] && n[4] && n[6]) : (n[0] && n[2] && n[6]) || (n[0] && n[4] && n[6]) { continue }
        kill.append(i) } }
      if !kill.isEmpty { changed = true; kill.forEach { on[$0] = false } } } }
  // drop corner pixels so that every line is one pixel wide
  for i in w..<w*(h-1) where on[i] { let u = on[i-w], r = on[i+1], dn = on[i+w], l = on[i-1]
    if (u && r && !on[i+w-1] && !dn && !l) || (r && dn && !on[i-w-1] && !u && !l) || (dn && l && !on[i-w+1] && !u && !r) || (l && u && !on[i+w+1] && !dn && !r) { on[i] = false } }
  func nb(_ i: Int) -> [Int] { ring.map { i + $0 }.filter { on[$0] } }
  let pix = (0..<w*h).filter { on[$0] }
  // nodes: ends and crossings (touching crossing pixels are one)
  var node = [Int: Int](); var pos: [V] = []; var rad: [Double] = []
  func pt(_ i: Int) -> V { V(x: Double(i % w), y: Double(i / w)) }
  for s in pix where nb(s).count >= 3 && node[s] == nil { var q = [s], k = 0; node[s] = pos.count
    while k < q.count { for n in nb(q[k]) where nb(n).count >= 3 && node[n] == nil { node[n] = pos.count; q.append(n) }; k += 1 }
    pos.append(V(x: q.map { pt($0).x }.reduce(0, +) / Double(q.count), y: q.map { pt($0).y }.reduce(0, +) / Double(q.count))); rad.append(q.map { d[$0] }.max()!) }
  for s in pix where nb(s).count <= 1 { node[s] = pos.count; pos.append(pt(s)); rad.append(d[s]) }
  var edges: [Edge] = []; var used = Set<Int>()
  func length(_ p: [V]) -> Double { zip(p, p.dropFirst()).reduce(0) { $0 + ($1.1 - $1.0).len } }
  for (s, n) in node.sorted(by: { $0.key < $1.key }) { for f in nb(s) where node[f] == nil && !used.contains(f) {
    var line = [f], last = s, now = f; used.insert(f); var end = -1
    while true { let next = nb(now).filter { $0 != last && !(line.count > 1 && $0 == line[line.count - 2]) }
      if let e = next.first(where: { node[$0] != nil && !(line.count == 1 && node[$0] == n) }) { end = node[e]!; break }
      guard let m = next.first(where: { node[$0] == nil && !used.contains($0) }) else { end = next.compactMap { node[$0] }.first ?? n; break }
      last = now; now = m; used.insert(m); line.append(m) }
    let p = [pos[n]] + line.map(pt) + [pos[end]]; edges.append(Edge(a: n, b: end, pts: p, length: length(p))) } }
  // rings without a crossing
  for s in pix where node[s] == nil && !used.contains(s) {
    var line = [s], now = s; used.insert(s)
    while let m = nb(now).first(where: { !used.contains($0) }) { used.insert(m); line.append(m); now = m }
    guard line.count > 12 else { continue }
    let top = line.indices.max { pt(line[$0]).y + pt(line[$0]).x * 0.4 < pt(line[$1]).y + pt(line[$1]).x * 0.4 }!
    var p = (line[top...] + line[..<top]).map(pt); p.append(p[0])
    let area = zip(p, p.dropFirst()).reduce(0) { $0 + $1.0.x * $1.1.y - $1.1.x * $1.0.y }; if area < 0 { p.reverse() }
    pos.append(p[0]); rad.append(d[line[top]]); edges.append(Edge(a: pos.count - 1, b: pos.count - 1, pts: p, length: length(p))) }
  func degree(_ n: Int) -> Int { edges.reduce(0) { $0 + ($1.a == n ? 1 : 0) + ($1.b == n ? 1 : 0) } }
  // joins two edges at a point where nothing else meets
  func tidy() { var again = true
    while again { again = false
      for n in pos.indices { let m = edges.indices.filter { edges[$0].a == n || edges[$0].b == n }
        guard m.count == 2, degree(n) == 2 else { continue }
        var one = edges[m[0]], two = edges[m[1]]
        if one.a == n { one = Edge(a: one.b, b: one.a, pts: one.pts.reversed(), length: one.length) }
        if two.b == n { two = Edge(a: two.b, b: two.a, pts: two.pts.reversed(), length: two.length) }
        edges.remove(at: m[1]); edges[m[0]] = Edge(a: one.a, b: two.b, pts: one.pts + two.pts.dropFirst(), length: one.length + two.length); again = true; break } } }
  // cut whiskers: a pointed one is only a corner, a blunt one is where the pen stopped
  let usual = pix.isEmpty ? 1 : pix.map { d[$0] }.sorted()[pix.count / 2]
  func cut(_ tip: Int, _ fork: Int) -> Double { rad[tip] > usual * 0.6 ? rad[fork] * 0.7 : rad[fork] * 1.6 + 2 }
  var again = true
  while again { again = false
    if let i = edges.indices.filter({ let e = edges[$0]; let da = degree(e.a), db = degree(e.b); return e.a != e.b && ((da == 1 && db >= 3 && e.length < cut(e.a, e.b)) || (db == 1 && da >= 3 && e.length < cut(e.b, e.a))) }).min(by: { edges[$0].length < edges[$1].length }) { edges.remove(at: i); tidy(); again = true } }
  // a crossing often comes out as two forks close together
  again = true
  while again { again = false
    for (i, e) in edges.enumerated() where e.a != e.b && degree(e.a) >= 3 && degree(e.b) >= 3 && e.length < (rad[e.a] + rad[e.b]) * 0.9 {
      let m = V(x: (pos[e.a].x + pos[e.b].x) / 2, y: (pos[e.a].y + pos[e.b].y) / 2); edges.remove(at: i); pos[e.a] = m
      for k in edges.indices { if edges[k].b == e.b { edges[k].b = e.a }; if edges[k].a == e.b { edges[k].a = e.a }
        if edges[k].a == e.a { edges[k].pts = [m] + edges[k].pts.drop { ($0 - m).len < rad[e.a] * 0.8 } }
        if edges[k].b == e.a { while let l = edges[k].pts.last, (l - m).len < rad[e.a] * 0.8 { edges[k].pts.removeLast() }; edges[k].pts.append(m) } }
      edges.removeAll { $0.pts.count < 3 }
      again = true; break } }
  tidy()
  // blots without a line in them are dots
  var dots: [[V]] = []; var blot = [Bool](repeating: false, count: w * h)
  for s in 0..<w*h where d[s] > 0 && !blot[s] { var q = [s], i = 0; blot[s] = true
    while i < q.count { for n in ring.map({ q[i] + $0 }) where n >= 0 && n < w * h && d[n] > 0 && !blot[n] { blot[n] = true; q.append(n) }; i += 1 }
    let inside = Set(q); guard q.count > 60, !edges.contains(where: { inside.contains(Int($0.pts[$0.pts.count / 2].y) * w + Int($0.pts[$0.pts.count / 2].x)) }) else { continue }
    let p = pt(q.max { d[$0] < d[$1] }!); dots.append([p, V(x: p.x + 2, y: p.y + 3)]) }
  edges.removeAll { $0.pts.count < 2 }
  // pieces that hang together
  var group = Array(pos.indices); func root(_ n: Int) -> Int { group[n] == n ? n : root(group[n]) }
  for e in edges { group[root(e.a)] = root(e.b) }
  var result: [(size: Double, left: Double, strokes: [[V]])] = []
  for g in Set(edges.map { root($0.a) }) { let part = edges.filter { root($0.a) == g }; result.append((part.reduce(0) { $0 + $1.length }, part.flatMap(\.pts).map(\.x).min()!, route(part))) }
  for p in dots { result.append((0, p[0].x, [p])) }
  let big = result.map(\.size).max() ?? 0
  result.sort { l, r in let sl = l.size < big * 0.3, sr = r.size < big * 0.3; return sl != sr ? !sl : l.left < r.left }
  // very small dots disappear when the edges are softened: put them back
  var strokes = result.flatMap(\.strokes); var known = [Bool](repeating: false, count: w * h)
  for s in 0..<w*h where whole[s] > 100 && !known[s] { var q = [s], i = 0; known[s] = true
    while i < q.count { for n in ring.map({ q[i] + $0 }) where n >= 0 && n < w * h && whole[n] > 100 && !known[n] { known[n] = true; q.append(n) }; i += 1 }
    let inside = Set(q); guard q.count > 8, !strokes.contains(where: { $0.contains { inside.contains(Int($0.y) * w + Int($0.x)) } }) else { continue }
    let m = V(x: q.reduce(0.0) { $0 + Double($1 % w) } / Double(q.count), y: q.reduce(0.0) { $0 + Double($1 / w) } / Double(q.count)); strokes.append([m, V(x: m.x + 2, y: m.y + 3)]) }
  return strokes.map { s in s.map { V(x: $0.x + b.minX - pad, y: Double(h) - $0.y + b.minY - pad) } }
}
/// The way a pen would go over all lines: few lifts, smooth turns, going back over a line when that is shorter than lifting.
func route(_ e: [Edge]) -> [[V]] {
  let all = e.flatMap(\.pts); let minX = all.map(\.x).min()!, top = all.map(\.y).min()!  // image rows go down
  func dir(_ k: Int, leaving: Bool, forward: Bool) -> Double { var p = e[k].pts; if !forward { p.reverse() }; if !leaving { p.reverse() }
    var i = 0; while i < p.count - 1, (p[i] - p[0]).len < 14 { i += 1 }; let v = p[i] - p[0]; return atan2(leaving ? v.y : -v.y, leaving ? v.x : -v.x) }
  func turn(_ x: Double, _ y: Double) -> Double { abs(atan2(sin(y - x), cos(y - x))) }
  struct State: Hashable { var at: Int; var forward: Bool; var counts: [UInt8] }
  func start(_ k: Int, _ f: Bool) -> Double { let p = f ? e[k].pts.first! : e[k].pts.last!; let q = f ? e[k].pts.last! : e[k].pts.first!
    return (p.x - minX) / U * 0.6 + (p.y - top) / U * 0.45 + max(0, (p.y - q.y)) / U * 0.25 }
  func deg(_ n: Int) -> Int { e.reduce(0) { $0 + ($1.a == n ? 1 : 0) + ($1.b == n ? 1 : 0) } }
  var cost: [State: Double] = [:], from: [State: (State, Bool)] = [:], open: [Int: [(Double, State)]] = [:]; var low = 0
  func push(_ s: State, _ c: Double, _ p: State?, _ lift: Bool) { guard c < cost[s] ?? .infinity else { return }; cost[s] = c; if let p { from[s] = (p, lift) }; open[Int(c * 50), default: []].append((c, s)) }
  let none = [UInt8](repeating: 0, count: e.count)
  for k in e.indices { for f in [true, false] { var c = none; c[k] = 1; push(State(at: k, forward: f, counts: c), start(k, f), nil, true) } }
  var goal: State?, n = 0
  while n < 400_000 { while open[low]?.isEmpty ?? true { open[low] = nil; low += 1; if open.isEmpty { break } }
    guard let (c, s) = open[low]?.popLast() else { break }; if c > cost[s]! { continue }; n += 1
    if !s.counts.contains(0) { goal = s; break }
    let node = s.forward ? e[s.at].b : e[s.at].a, coming = dir(s.at, leaving: false, forward: s.forward), end = deg(node) == 1
    for k in e.indices { for f in [true, false] {
      var next = s; next.at = k; next.forward = f; next.counts[k] += 1
      let again = s.counts[k] > 0
      if (f ? e[k].a : e[k].b) == node, next.counts[k] <= 2 {
        let back = k == s.at && f != s.forward
        let t = turn(coming, dir(k, leaving: true, forward: f))
        if !back || end { push(next, c + (end ? 0.45 : t * 0.55 + (t > 2.2 ? 0.8 : 0)) + (again ? 0.25 + e[k].length / U * 0.55 : 0), s, false) } }
      if !again { push(next, c + 1.35 + start(k, f) * 0.35, s, true) } } } }
  guard var s = goal else { return e.map(\.pts) }
  var way: [(State, Bool)] = []; while let (p, lift) = from[s] { way.append((s, lift)); s = p }; way.append((s, true)); way.reverse()
  var out: [[V]] = []
  for (s, lift) in way { let p = s.forward ? e[s.at].pts : e[s.at].pts.reversed(); if lift { out.append(p) } else { out[out.count - 1] += p.dropFirst() } }
  return out
}
/// Pixel steps become a smooth line; sharp turns stay sharp.
func smooth(_ p: [V]) -> [V] {
  guard p.count > 4 else { return p }
  guard zip(p, p.dropFirst()).reduce(0.0, { $0 + ($1.1 - $1.0).len }) > 20 else { return [p[0], p[p.count - 1]] }
  var q = [p[0]]; for (s, t) in zip(p, p.dropFirst()) { let n = max(1, Int((t - s).len.rounded())); for k in 1...n { let f = Double(k) / Double(n); q.append(V(x: s.x + (t.x - s.x) * f, y: s.y + (t.y - s.y) * f)) } }
  var cuts = [0]; let r = 9
  var i = r; while i < q.count - r { let u = q[i] - q[i - r], v = q[i + r] - q[i]; let t = abs(atan2(u.x * v.y - u.y * v.x, u.x * v.x + u.y * v.y)); if t > 2.3 { cuts.append(i); i += r * 2 } else { i += 1 } }
  cuts.append(q.count - 1); var out: [V] = []
  for (s, t) in zip(cuts, cuts.dropFirst()) { let part = Array(q[s...t]); var o: [V] = []
    for i in part.indices { let m = min(10, i, part.count - 1 - i); var x = 0.0, y = 0.0, n = 0.0; for k in -m...m { let g = exp(-Double(k * k) / 32); x += part[i + k].x * g; y += part[i + k].y * g; n += g }; o.append(V(x: x / n, y: y / n)) }
    out += out.isEmpty ? o : Array(o.dropFirst()) }
  var thin = [out[0]]; for v in out.dropFirst() where (v - thin.last!).len >= 5 { thin.append(v) }; if (out.last! - thin.last!).len > 0.5 { thin.append(out.last!) }
  return thin }
let set = Array(##"!"#$%&'()*+,-./0123456789:;<=>?@ABCDEFGHIJKLMNOPQRSTUVWXYZ[\]^_`abcdefghijklmnopqrstuvwxyz{|}~áéíóúàèìòùâêîôûäëïöüñçãõåÁÉÍÓÚÄÖÜÑÇß€£¿¡"##)
// compact: strokes are x,y,x,y… in thousandths of an x-height, y down
struct Out: Encodable { var advances: [String: Int]; var strokes: [String: [[Int]]] }
var out = Out(advances: [:], strokes: [:]); var raw: [Character: [[V]]] = [:]; var missing = ""; var flagged: [(Character, Double, Double)] = []
func advance(_ c: Character) -> Double { var g = [CGGlyph](repeating: 0, count: 2); let u = Array(String(c).utf16); CTFontGetGlyphsForCharacters(font, u, &g, u.count); return CTFontGetAdvancesForGlyphs(font, .horizontal, g, nil, 1) }
/// How much of the letter the pen line misses, and how much of the pen line lies outside the letter.
func compare(_ p: CGPath, _ s: [[V]]) -> (Double, Double) {
  let b = p.boundingBoxOfPath.insetBy(dx: -30, dy: -30), w = Int(b.width), h = Int(b.height)
  func draw(_ f: (CGContext) -> Void) -> [UInt8] { var px = [UInt8](repeating: 0, count: w * h); let c = CGContext(data: &px, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w, space: CGColorSpaceCreateDeviceGray(), bitmapInfo: 0)!
    c.translateBy(x: -b.minX, y: -b.minY); c.setFillColor(gray: 1, alpha: 1); c.setStrokeColor(gray: 1, alpha: 1); c.setLineCap(.round); c.setLineJoin(.round); f(c); c.flush(); return px }
  func lines(_ width: Double) -> [UInt8] { draw { c in c.setLineWidth(width); for q in s { c.addLines(between: q.map { CGPoint(x: $0.x, y: $0.y) }); c.strokePath() } } }
  let ink = draw { c in c.addPath(p); c.fillPath(using: .winding) }; let area = Double(ink.count { $0 > 127 })
  let len = s.reduce(0.0) { $0 + zip($1, $1.dropFirst()).reduce(0.0) { $0 + ($1.1 - $1.0).len } }; let nib = max(6, min(40, area / max(len, 20)))
  let wide = lines(nib * 1.7), thin = lines(3); var miss = 0.0, off = 0.0, n = 0.0
  for i in ink.indices { if ink[i] > 127, wide[i] < 127 { miss += 1 }; if thin[i] > 127 { n += 1; if ink[i] < 127 { off += 1 } } }
  return (miss / max(area, 1), off / max(n, 1)) }
for c in set { guard let p = path(font, c), !p.isEmpty else { missing.append(c); continue }
  var s = trace(p).map(smooth)
  func box(_ q: [V]) -> (Double, Double) { (q.map(\.x).max()! - q.map(\.x).min()!, q.map(\.y).max()! - q.map(\.y).min()!) }
  if "tf".contains(c), let i = s.firstIndex(where: { let b = box($0); return b.0 > b.1 * 1.6 && b.0 > 20 }) { s.append(s.remove(at: i)) }
  raw[c] = s; let (m, o) = compare(p, s); if m > 0.10 || o > 0.06 { flagged.append((c, m, o)) }
  out.advances[String(c)] = Int((advance(c) / U * 1000).rounded())
  out.strokes[String(c)] = s.map { $0.flatMap { [Int(($0.x / U * 1000).rounded()), Int((-$0.y / U * 1000).rounded())] } } }
let e = JSONEncoder(); e.outputFormatting = .sortedKeys; try e.encode(out).write(to: URL(filePath: a[2]))
let name = a[1].split(separator: "/").last!.dropLast(4)
print(name, "missing:", missing.isEmpty ? "-" : missing, "check:", flagged.map { "\($0.0)\(Int($0.1 * 100))/\(Int($0.2 * 100))" }.joined(separator: " "))
if a.count > 3 { let n = 27, cw = 84.0, ch = 104.0, rows = (set.count + n - 1) / n, k = 0.27
  let c = CGContext(data: nil, width: Int(cw) * n, height: Int(ch) * rows + 24, bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
  c.setFillColor(gray: 1, alpha: 1); c.fill(CGRect(x: 0, y: 0, width: c.width, height: c.height)); c.setLineCap(.round); c.setLineJoin(.round)
  c.textPosition = CGPoint(x: 6, y: Double(c.height) - 18); CTLineDraw(CTLineCreateWithAttributedString(NSAttributedString(string: String(name), attributes: [kCTFontAttributeName as NSAttributedString.Key: CTFontCreateWithName("Helvetica-Bold" as CFString, 18, nil)])), c)
  let bad = Set(flagged.map(\.0))
  for (i, l) in set.enumerated() { let ox = Double(i % n) * cw, oy = Double(rows - 1 - i / n) * ch
    if bad.contains(l) { c.setFillColor(red: 1, green: 0.93, blue: 0.7, alpha: 1); c.fill(CGRect(x: ox, y: oy, width: cw, height: ch)) }
    guard let p = path(font, l), let s = raw[l] else { continue }; let b = p.boundingBoxOfPath
    c.saveGState(); c.translateBy(x: ox + cw / 2, y: oy + 34); let z = min(k, (cw - 8) / b.width, (ch - 6) / max(b.height, 1)); c.scaleBy(x: z, y: z); c.translateBy(x: -b.midX, y: b.maxY * z > 66 ? 66 / z - b.maxY : b.minY * z < -32 ? -32 / z - b.minY : 0)
    c.setFillColor(gray: 0.78, alpha: 1); c.addPath(p); c.fillPath()
    let q: [(Double, Double, Double)] = [(0.1,0.2,0.8),(0.85,0.1,0.1),(0,0.5,0.2),(0.8,0.45,0),(0.6,0,0.7)]
    for (j, st) in s.enumerated() where !st.isEmpty { let r = q[j % 5]; c.setStrokeColor(red: r.0, green: r.1, blue: r.2, alpha: 1); c.setLineWidth(1.7 / z); c.addLines(between: st.map { CGPoint(x: $0.x, y: $0.y) }); c.strokePath() }
    c.restoreGState() }
  let d = CGImageDestinationCreateWithURL(URL(filePath: a[3]) as CFURL, "public.png" as CFString, 1, nil)!; CGImageDestinationAddImage(d, c.makeImage()!, nil); CGImageDestinationFinalize(d) }
