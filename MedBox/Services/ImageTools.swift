import UIKit

enum ImageTools {
    /// Upright copy no bigger than `maxSide`, as JPEG.
    static func prepare(_ image: UIImage, maxSide: CGFloat = 1600) -> (UIImage, Data?) {
        let s = image.size
        let scale = min(1, maxSide / max(s.width, s.height))
        let size = CGSize(width: (s.width * scale).rounded(), height: (s.height * scale).rounded())
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        let out = UIGraphicsImageRenderer(size: size, format: format).image { _ in
            image.draw(in: CGRect(origin: .zero, size: size))
        }
        return (out, out.jpegData(compressionQuality: 0.72))
    }
}

/// Small thumbnails for list rows, cached per photo.
@MainActor
enum Thumbs {
    private static let cache = NSCache<NSString, UIImage>()

    static func image(for data: Data?, key: String, side: CGFloat = 160) -> UIImage? {
        guard let data else { return nil }
        let k = "\(key)-\(data.count)-\(Int(side))" as NSString
        if let hit = cache.object(forKey: k) { return hit }
        guard let full = UIImage(data: data),
              let img = full.preparingThumbnail(of: fit(full.size, side)) else { return nil }
        cache.setObject(img, forKey: k)
        return img
    }

    private static func fit(_ s: CGSize, _ side: CGFloat) -> CGSize {
        let scale = side / min(s.width, s.height)
        return CGSize(width: s.width * scale, height: s.height * scale)
    }
}
