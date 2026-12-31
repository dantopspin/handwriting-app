import CoreGraphics
import Foundation
import ImageIO
import Vision
let dir = CommandLine.arguments[1], count = Int(CommandLine.arguments[2])!
struct Job: Decodable { var id, hand, text: String }
let jobs = try JSONDecoder().decode([Job].self, from: Data(contentsOf: URL(fileURLWithPath: dir + "/../jobs.json")))
func words(_ s: String) -> [String] { s.lowercased().split { !$0.isLetter }.map(String.init) }
func load(_ n: String) -> CGImage { CGImageSourceCreateImageAtIndex(CGImageSourceCreateWithURL(URL(fileURLWithPath: "\(dir)/\(n).png") as CFURL, nil)!, 0, nil)! }
func misses(_ image: CGImage, _ text: String) -> [String] {
  let r = VNRecognizeTextRequest(); r.recognitionLanguages = ["en-US"]; r.usesLanguageCorrection = true
  try? VNImageRequestHandler(cgImage: image).perform([r])
  var got: [String: Int] = [:]; for o in r.results ?? [] { for w in words(o.topCandidates(1).first?.string ?? "") { got[w, default: 0] += 1 } }
  return words(text).filter { if let n = got[$0], n > 0 { got[$0] = n - 1; return false }; return true } }
let only = CommandLine.arguments[3]; let base = load("base")
for (k, j) in jobs.enumerated() { print("plain", j.id, misses(base.cropping(to: CGRect(x: (k * 340 + 10) * 3, y: 12, width: 960, height: 1132))!, j.text)) }
nonisolated(unsafe) var found: [Int: [String]] = [:]; let lock = NSLock()
let work = jobs.filter { $0.id == only }.flatMap { j in (0..<4).map { (j, $0) } }
DispatchQueue.concurrentPerform(iterations: work.count) { w in let (j, part) = work[w]; let im = load("t\(j.id)\(part)")
  for i in 0..<32 where part * 32 + i < count { let c = im.cropping(to: CGRect(x: ((i % 8) * 340 + 10) * 3, y: ((i / 8) * 410 + 4) * 3, width: 960, height: 1132))!
    let m = misses(c, j.text); lock.lock(); found[part * 32 + i + 1, default: []] += m.map { "\(j.id):\($0)" }; lock.unlock() } }
let all = jobs.map { words($0.text).count }.reduce(0, +)
print("words per paper", all, "misread in all", found.values.map(\.count).reduce(0, +), "of", all * count)
for (n, m) in found.sorted(by: { $0.value.count > $1.value.count }) where m.count > 0 { print(n, m.count, m.sorted().joined(separator: " ")) }
