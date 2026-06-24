import Foundation
import Vision
import AppKit

struct OCRLine: Codable {
    let text: String
    let confidence: Float
    let x: Double
    let y: Double
    let w: Double
    let h: Double
    let chars: [OCRChar]
}

struct OCRChar: Codable {
    let text: String
    let x: Double
    let y: Double
    let w: Double
    let h: Double
}

struct OCRPage: Codable {
    let image: String
    let width: Int
    let height: Int
    let lines: [OCRLine]
}

let args = CommandLine.arguments.dropFirst()
guard !args.isEmpty else {
    fputs("usage: vision_ocr image.png [image2.png ...]\n", stderr)
    exit(2)
}

var pages: [OCRPage] = []

for arg in args {
    let url = URL(fileURLWithPath: arg)
    guard let nsImage = NSImage(contentsOf: url),
          let tiff = nsImage.tiffRepresentation,
          let bitmap = NSBitmapImageRep(data: tiff),
          let cgImage = bitmap.cgImage else {
        fputs("failed to load image: \(arg)\n", stderr)
        continue
    }

    let request = VNRecognizeTextRequest()
    request.recognitionLevel = .accurate
    request.usesLanguageCorrection = true
    request.recognitionLanguages = ["zh-Hans", "zh-Hant", "en-US"]
    if #available(macOS 13.0, *) {
        request.revision = VNRecognizeTextRequestRevision3
    }

    let handler = VNImageRequestHandler(cgImage: cgImage, options: [:])
    do {
        try handler.perform([request])
    } catch {
        fputs("ocr failed for \(arg): \(error)\n", stderr)
        continue
    }

    let observations = (request.results ?? [])
    let lines = observations.compactMap { obs -> OCRLine? in
        guard let candidate = obs.topCandidates(1).first else { return nil }
        let bb = obs.boundingBox
        var chars: [OCRChar] = []
        var idx = candidate.string.startIndex
        while idx < candidate.string.endIndex {
            let next = candidate.string.index(after: idx)
            let ch = String(candidate.string[idx..<next])
            if !ch.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                if let charBox = try? candidate.boundingBox(for: idx..<next) {
                    let cbb = charBox.boundingBox
                    chars.append(OCRChar(
                        text: ch,
                        x: Double(cbb.origin.x),
                        y: Double(cbb.origin.y),
                        w: Double(cbb.width),
                        h: Double(cbb.height)
                    ))
                }
            }
            idx = next
        }
        return OCRLine(
            text: candidate.string,
            confidence: candidate.confidence,
            x: Double(bb.origin.x),
            y: Double(bb.origin.y),
            w: Double(bb.width),
            h: Double(bb.height),
            chars: chars
        )
    }

    pages.append(OCRPage(image: arg, width: cgImage.width, height: cgImage.height, lines: lines))
}

let encoder = JSONEncoder()
encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
let data = try encoder.encode(pages)
FileHandle.standardOutput.write(data)
