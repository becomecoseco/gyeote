import AppKit
import Foundation
import ImageIO

/// 설정과 사진을 ~/Library/Application Support/Gyeote 에 보관한다.
enum Storage {
    static let directory: URL = {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? URL(fileURLWithPath: NSHomeDirectory()).appendingPathComponent("Library/Application Support")
        let dir = base.appendingPathComponent("Gyeote", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }()

    private static var configURL: URL {
        directory.appendingPathComponent("frames.json")
    }

    // MARK: 설정

    static func loadConfigs() -> [FrameConfig] {
        guard let data = try? Data(contentsOf: configURL) else { return [] }
        return (try? JSONDecoder().decode([FrameConfig].self, from: data)) ?? []
    }

    static func save(_ configs: [FrameConfig]) {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        guard let data = try? encoder.encode(configs) else { return }
        try? data.write(to: configURL, options: .atomic)
    }

    // MARK: 사진

    /// 사진을 보관 폴더로 복사한다 (긴 변 최대 2048px로 줄여서). 성공하면 파일 이름을 돌려준다.
    static func importImage(from url: URL) -> String? {
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil),
              let cgImage = downsample(source, maxPixel: 2048) else { return nil }
        return write(cgImage)
    }

    static func importImage(_ image: NSImage) -> String? {
        guard let tiff = image.tiffRepresentation,
              let source = CGImageSourceCreateWithData(tiff as CFData, nil),
              let cgImage = downsample(source, maxPixel: 2048) else { return nil }
        return write(cgImage)
    }

    static func loadImage(named name: String) -> NSImage? {
        NSImage(contentsOf: directory.appendingPathComponent(name))
    }

    /// 목록·견본에 쓰는 작은 사진
    static func loadThumbnail(named name: String, maxPixel: Int = 240) -> NSImage? {
        let url = directory.appendingPathComponent(name)
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil),
              let cgImage = downsample(source, maxPixel: maxPixel) else { return nil }
        return NSImage(cgImage: cgImage, size: NSSize(width: cgImage.width, height: cgImage.height))
    }

    static func deleteImage(named name: String) {
        try? FileManager.default.removeItem(at: directory.appendingPathComponent(name))
    }

    // MARK: 내부

    private static func downsample(_ source: CGImageSource, maxPixel: Int) -> CGImage? {
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: maxPixel,
        ]
        return CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary)
    }

    private static func write(_ cgImage: CGImage) -> String? {
        let hasAlpha: Bool
        switch cgImage.alphaInfo {
        case .none, .noneSkipFirst, .noneSkipLast:
            hasAlpha = false
        default:
            hasAlpha = true
        }

        let rep = NSBitmapImageRep(cgImage: cgImage)
        let data: Data?
        let ext: String
        if hasAlpha {
            data = rep.representation(using: .png, properties: [:])
            ext = "png"
        } else {
            data = rep.representation(using: .jpeg, properties: [.compressionFactor: 0.92])
            ext = "jpg"
        }
        guard let bytes = data else { return nil }

        let name = UUID().uuidString + "." + ext
        do {
            try bytes.write(to: directory.appendingPathComponent(name), options: .atomic)
            return name
        } catch {
            return nil
        }
    }
}
