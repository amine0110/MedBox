import UIKit
import Vision

/// Reads a photo of a medicine box on the phone: printed text (name, expiry)
/// and the square GS1 DataMatrix code (exact expiry, product code, batch).
enum BoxScanner {
    struct Result {
        var names: [String] = []
        var expiry: Date?
        var expiryFromCode = false
        var gtin: String?
        var batch: String?

        var isEmpty: Bool { names.isEmpty && expiry == nil && gtin == nil }
    }

    static func scan(_ image: UIImage) async -> Result {
        guard let cg = image.cgImage else { return Result() }
        var result = Result()

        // 1. Box code
        var codes = DetectBarcodesRequest()
        codes.symbologies = [.dataMatrix, .qr, .gs1DataBar, .code128]
        if let found = try? await codes.perform(on: cg) {
            for o in found {
                guard let payload = o.payloadString, let gs1 = BoxText.parseGS1(payload) else { continue }
                result.gtin = gs1.gtin ?? result.gtin
                result.batch = gs1.batch ?? result.batch
                if let e = gs1.expiry { result.expiry = e; result.expiryFromCode = true }
            }
        }

        // 2. Printed text
        var text = RecognizeTextRequest()
        text.recognitionLevel = .accurate
        text.usesLanguageCorrection = false
        let wanted = ["fr-FR", "en-US", "ar-SA"].map { Locale.Language(identifier: $0) }
        let supported = Set(text.supportedRecognitionLanguages.map { $0.maximalIdentifier })
        let langs = wanted.filter { supported.contains($0.maximalIdentifier) }
        if !langs.isEmpty { text.recognitionLanguages = langs }
        if let obs = try? await text.perform(on: cg) {
            let lines: [(text: String, height: Double, y: Double)] = obs.compactMap { o in
                guard let s = o.topCandidates(1).first?.string else { return nil }
                return (s, Double(o.boundingBox.height), Double(o.boundingBox.origin.y))
            }
            // Reading order: top to bottom (Vision's y goes up).
            let ordered = lines.sorted { $0.y > $1.y }.map(\.text)
            if result.expiry == nil { result.expiry = BoxText.expiry(in: ordered) }
            result.names = BoxText.nameCandidates(lines.map { ($0.text, $0.height) })
        }
        return result
    }
}
