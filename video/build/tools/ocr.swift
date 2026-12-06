import Foundation
import AVFoundation
import Vision
// usage: ocr <video> <fps> -> JSON lines {t, boxes:[[x,y,w,h,text]]} (normalized, origin top-left) for digit-heavy strings
let args = CommandLine.arguments
let url = URL(fileURLWithPath: args[1]); let fps = Double(args[2]) ?? 4
let asset = AVURLAsset(url: url)
let gen = AVAssetImageGenerator(asset: asset)
gen.appliesPreferredTrackTransform = true
gen.requestedTimeToleranceBefore = .zero; gen.requestedTimeToleranceAfter = .zero
let dur = CMTimeGetSeconds(asset.duration)
var t = 0.0
let digitRe = try! NSRegularExpression(pattern: "[0-9][0-9 ()\\-.]{5,}[0-9]")
while t < dur {
    if let cg = try? gen.copyCGImage(at: CMTime(seconds: t, preferredTimescale: 600), actualTime: nil) {
        let req = VNRecognizeTextRequest(); req.recognitionLevel = .accurate; req.usesLanguageCorrection = false
        try? VNImageRequestHandler(cgImage: cg).perform([req])
        var out: [String] = []
        for o in req.results ?? [] {
            guard let s = o.topCandidates(1).first?.string else { continue }
            let digits = s.filter { $0.isNumber }.count
            if digits >= 7, digitRe.firstMatch(in: s, range: NSRange(s.startIndex..., in: s)) != nil {
                let b = o.boundingBox
                out.append(String(format: "[%.4f,%.4f,%.4f,%.4f,\"%@\"]", b.minX, 1 - b.maxY, b.width, b.height, s.replacingOccurrences(of: "\"", with: "")))
            }
        }
        print("{\"t\":\(String(format: "%.2f", t)),\"boxes\":[\(out.joined(separator: ","))]}")
    }
    t += 1.0 / fps
}
