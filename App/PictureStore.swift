import ImageIO
import SwiftUI
import UniformTypeIdentifiers
import DashCore

/// Images du thème Perso, copiées dans l'app et réduites. Elles ne quittent pas l'iPhone.
@MainActor @Observable
final class PictureStore {
    struct Failure: Error { let text: String }

    private(set) var images: [UUID: CGImage] = [:]

    init() {
        for url in (try? FileManager.default.contentsOfDirectory(at: Self.folder, includingPropertiesForKeys: nil)) ?? [] {
            guard let id = UUID(uuidString: url.deletingPathExtension().lastPathComponent),
                  let source = CGImageSourceCreateWithURL(url as CFURL, nil),
                  let image = CGImageSourceCreateImageAtIndex(source, 0, [kCGImageSourceShouldCacheImmediately: true] as CFDictionary) else { continue }
            images[id] = image
        }
    }

    /// Range une image et donne son identifiant.
    func add(_ data: Data) async throws -> UUID {
        let id = UUID(), url = Self.file(id)
        let image = try await Task.detached(priority: .userInitiated) {
            let image = try Self.prepare(data)
            try FileManager.default.createDirectory(at: Self.folder, withIntermediateDirectories: true)
            let out = NSMutableData()
            guard let file = CGImageDestinationCreateWithData(out, UTType.png.identifier as CFString, 1, nil) else { throw Failure(text: "Image impossible à enregistrer.") }
            CGImageDestinationAddImage(file, image, nil)
            guard CGImageDestinationFinalize(file) else { throw Failure(text: "Image impossible à enregistrer.") }
            try (out as Data).write(to: url, options: .atomic)
            return image
        }.value
        images[id] = image
        return id
    }

    /// Efface la copie de l'app, jamais l'original.
    func remove(_ id: UUID) {
        images[id] = nil
        try? FileManager.default.removeItem(at: Self.file(id))
    }

    nonisolated private static var folder: URL { URL.applicationSupportDirectory.appendingPathComponent("Perso", isDirectory: true) }
    nonisolated private static func file(_ id: UUID) -> URL { folder.appendingPathComponent("\(id.uuidString).png") }

    /// Retire les bords transparents, pour que l'image touche le bloc d'où elle sort, puis la réduit.
    nonisolated private static func prepare(_ data: Data) throws -> CGImage {
        let options: [CFString: Any] = [kCGImageSourceCreateThumbnailFromImageAlways: true, kCGImageSourceCreateThumbnailWithTransform: true,
                                        kCGImageSourceThumbnailMaxPixelSize: 1200]
        guard let source = CGImageSourceCreateWithData(data as CFData, nil),
              let full = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary) else { throw Failure(text: "Ce fichier n'est pas une image lisible.") }
        let w = full.width, h = full.height
        guard let context = canvas(w, h) else { throw Failure(text: "Image trop grande.") }
        context.draw(full, in: CGRect(x: 0, y: 0, width: w, height: h))
        guard let pixels = context.data?.assumingMemoryBound(to: UInt8.self), let drawn = context.makeImage() else { throw Failure(text: "Image illisible.") }
        var left = w, right = -1, top = h, bottom = -1
        let row = context.bytesPerRow
        for y in 0..<h {
            for x in 0..<w where pixels[y * row + x * 4 + 3] > 12 {
                left = min(left, x); right = max(right, x); top = min(top, y); bottom = max(bottom, y)
            }
        }
        guard right >= left, let cut = drawn.cropping(to: CGRect(x: left, y: top, width: right - left + 1, height: bottom - top + 1)) else {
            throw Failure(text: "Cette image est entièrement transparente.")
        }
        // Largement assez pour la plus grande taille affichée.
        let scale = min(1, 480 / Double(max(cut.width, cut.height)))
        let small = (max(1, Int(Double(cut.width) * scale)), max(1, Int(Double(cut.height) * scale)))
        guard let final = canvas(small.0, small.1) else { throw Failure(text: "Image illisible.") }
        final.interpolationQuality = .high
        final.draw(cut, in: CGRect(x: 0, y: 0, width: small.0, height: small.1))
        guard let image = final.makeImage() else { throw Failure(text: "Image illisible.") }
        return image
    }

    nonisolated private static func canvas(_ w: Int, _ h: Int) -> CGContext? {
        CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB)!,
                  bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
    }
}

/// Ce qui surgit : un personnage dessiné, ou une image de l'utilisateur.
enum Figure {
    case drawn(ThemeCharacter)
    case picture(ThemePicture, CGImage)

    /// Demi-largeur et demi-hauteur, dans un carré de 100 × 100.
    var half: CGSize {
        guard case .picture(let picture, let image) = self else { return CGSize(width: 40, height: 40) }
        let w = CGFloat(image.width), h = CGFloat(image.height), k = 40 * picture.scale / max(w, h)
        return CGSize(width: w * k, height: h * k)
    }

    func draw(in c: GraphicsContext, time: Double, act: Double?) {
        switch self {
        case .drawn(let one): Actor(c: c, t: time, act: act).draw(one)
        case .picture(let picture, let image):
            var part = c
            let size = half, wave = act.map { sin($0 * .pi * 4) } ?? 0
            // Tout tourne autour du bas de l'image, comme des pieds posés.
            part.translateBy(x: 0, y: size.height)
            part.rotate(by: .radians(0.025 * sin(time * 2)))
            switch picture.gesture {
            case .none: break
            case .hop: part.translateBy(x: 0, y: -9 * abs(wave))
            case .sway: part.rotate(by: .radians(0.2 * wave))
            case .spin:
                let turn = cos((act ?? 0) * 2 * .pi)
                part.scaleBy(x: abs(turn) < 0.05 ? 0.05 : turn, y: 1)
            case .pulse:
                let k = 1 + 0.12 * abs(wave)
                part.scaleBy(x: k, y: k)
            }
            if picture.isMirrored { part.scaleBy(x: -1, y: 1) }
            part.draw(Image(decorative: image, scale: 1), in: CGRect(x: -size.width, y: -2 * size.height, width: 2 * size.width, height: 2 * size.height))
        }
    }
}
