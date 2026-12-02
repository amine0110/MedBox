import SwiftData
import UIKit

/// Fake medicines for the Simulator (`-demo`). Invented names, no real data.
enum DemoData {
    static func insert(into context: ModelContext) {
        let cal = Calendar.current
        func months(_ n: Int) -> Date {
            let d = cal.date(byAdding: .month, value: n, to: .now)!
            let c = cal.dateComponents([.year, .month], from: d)
            return Date.endOfMonth(year: c.year!, month: c.month!)!
        }
        let items: [(String, [String], String, Int?, UIColor)] = [
            ("Paralenix 500", ["fever", "headache"], "1 tablet up to 3×/day, 6 h apart", 14, .systemBlue),
            ("Tussiform syrup", ["cough"], "10 ml 3×/day, max 5 days", 1, .systemOrange),
            ("Rhinoclear spray", ["blocked nose", "cold"], "1 spray per nostril morning and evening", -2, .systemTeal),
            ("Gastrolin", ["stomach ache", "heartburn"], "1 sachet after meals if needed", 30, .systemGreen),
            ("Allergex 10", ["allergy"], "1 tablet in the evening", nil, .systemPurple),
        ]
        for (name, uses, dosage, m, color) in items {
            let med = Medicine(name: name, uses: uses, dosage: dosage,
                               expiry: m.map(months), boxesLeft: 1,
                               photo: placeholderPhoto(name, color))
            context.insert(med)
        }
        try? context.save()
    }

    /// Draws a simple medicine box (no real product) so the demo looks real.
    static func placeholderPhoto(_ text: String, _ color: UIColor) -> Data? {
        let size = CGSize(width: 1000, height: 750)
        let img = UIGraphicsImageRenderer(size: size).image { ctx in
            let g = ctx.cgContext
            UIColor(white: 0.93, alpha: 1).setFill()
            g.fill(CGRect(origin: .zero, size: size))
            let box = CGRect(x: 130, y: 120, width: 740, height: 500)
            let path = UIBezierPath(roundedRect: box, cornerRadius: 26)
            g.saveGState()
            g.setShadow(offset: CGSize(width: 0, height: 18), blur: 40, color: UIColor(white: 0, alpha: 0.22).cgColor)
            UIColor.white.setFill(); path.fill()
            g.restoreGState()
            g.saveGState(); path.addClip()
            color.setFill()
            g.fill(CGRect(x: box.minX, y: box.minY, width: box.width, height: 270))
            UIColor(white: 1, alpha: 0.18).setFill()
            g.fill(CGRect(x: box.minX, y: box.minY + 220, width: box.width, height: 14))
            g.restoreGState()
            // Name, shrunk to fit the band.
            let name = text.uppercased() as NSString
            var fontSize: CGFloat = 92
            var attrs: [NSAttributedString.Key: Any] = [:]
            repeat {
                attrs = [.font: UIFont.systemFont(ofSize: fontSize, weight: .heavy), .foregroundColor: UIColor.white]
                fontSize -= 4
            } while name.size(withAttributes: attrs).width > box.width - 80 && fontSize > 30
            let ns = name.size(withAttributes: attrs)
            name.draw(at: CGPoint(x: box.midX - ns.width / 2, y: box.minY + 110 - ns.height / 2), withAttributes: attrs)
            // Cross and text lines on the white part.
            color.setFill()
            let c = CGPoint(x: box.minX + 110, y: box.minY + 385)
            UIBezierPath(roundedRect: CGRect(x: c.x - 18, y: c.y - 55, width: 36, height: 110), cornerRadius: 8).fill()
            UIBezierPath(roundedRect: CGRect(x: c.x - 55, y: c.y - 18, width: 110, height: 36), cornerRadius: 8).fill()
            UIColor(white: 0.82, alpha: 1).setFill()
            for (i, w) in [CGFloat(420), 340, 380].enumerated() {
                UIBezierPath(roundedRect: CGRect(x: box.minX + 220, y: box.minY + 320 + CGFloat(i) * 52, width: w, height: 22),
                             cornerRadius: 11).fill()
            }
        }
        return img.jpegData(compressionQuality: 0.75)
    }
}
