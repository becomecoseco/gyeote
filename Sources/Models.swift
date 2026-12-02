import AppKit
import SwiftUI

// MARK: - 선택지

/// 사진을 오려내는 모양
enum PhotoShape: String, Codable, CaseIterable, Identifiable {
    case rectangle, rounded, ellipse, arch, heart, star, hexagon, flower

    var id: String { rawValue }

    var label: String {
        switch self {
        case .rectangle: return "사각형"
        case .rounded: return "둥근 사각형"
        case .ellipse: return "원형"
        case .arch: return "아치"
        case .heart: return "하트"
        case .star: return "별"
        case .hexagon: return "육각형"
        case .flower: return "꽃"
        }
    }

    /// 가로세로 비율을 고를 수 있는 모양인지 (나머지는 1:1 고정)
    var usesAspect: Bool {
        switch self {
        case .rectangle, .rounded, .ellipse, .arch: return true
        case .heart, .star, .hexagon, .flower: return false
        }
    }

    /// 액자 테두리 모서리를 각지게 그릴지
    var sharpCorners: Bool {
        switch self {
        case .rectangle, .arch, .hexagon: return true
        case .rounded, .ellipse, .heart, .star, .flower: return false
        }
    }
}

/// 사진 비율 (가로 / 세로)
enum AspectChoice: String, Codable, CaseIterable, Identifiable {
    case idPhoto, passport, square, landscape, wide

    var id: String { rawValue }

    var label: String {
        switch self {
        case .idPhoto: return "증명사진 3:4"
        case .passport: return "여권사진 3.5:4.5"
        case .square: return "정사각형 1:1"
        case .landscape: return "가로 4:3"
        case .wide: return "와이드 16:9"
        }
    }

    var ratio: CGFloat {
        switch self {
        case .idPhoto: return 3.0 / 4.0
        case .passport: return 3.5 / 4.5
        case .square: return 1.0
        case .landscape: return 4.0 / 3.0
        case .wide: return 16.0 / 9.0
        }
    }
}

/// 액자 종류
enum FrameStyle: String, Codable, CaseIterable, Identifiable {
    case none, line, mat, polaroid, gold, wood, neon

    var id: String { rawValue }

    var label: String {
        switch self {
        case .none: return "없음"
        case .line: return "심플"
        case .mat: return "매트 액자"
        case .polaroid: return "폴라로이드"
        case .gold: return "골드"
        case .wood: return "원목"
        case .neon: return "네온"
        }
    }

    var usesColor: Bool {
        switch self {
        case .line, .mat, .polaroid, .neon: return true
        case .none, .gold, .wood: return false
        }
    }

    var usesWidth: Bool {
        switch self {
        case .line, .mat, .gold, .wood, .neon: return true
        case .none, .polaroid: return false
        }
    }
}

/// 사진 색감
enum PhotoFilter: String, Codable, CaseIterable, Identifiable {
    case none, mono, sepia, vivid

    var id: String { rawValue }

    var label: String {
        switch self {
        case .none: return "원본"
        case .mono: return "흑백"
        case .sepia: return "세피아"
        case .vivid: return "선명하게"
        }
    }
}

// MARK: - 색

struct RGBA: Codable, Equatable {
    var r: Double
    var g: Double
    var b: Double
    var a: Double

    init(r: Double, g: Double, b: Double, a: Double = 1) {
        self.r = r
        self.g = g
        self.b = b
        self.a = a
    }

    init(_ color: Color) {
        let ns = NSColor(color).usingColorSpace(.sRGB) ?? NSColor.white
        self.r = Double(ns.redComponent)
        self.g = Double(ns.greenComponent)
        self.b = Double(ns.blueComponent)
        self.a = Double(ns.alphaComponent)
    }

    var color: Color {
        Color(.sRGB, red: r, green: g, blue: b, opacity: a)
    }

    var luminance: Double {
        0.2126 * r + 0.7152 * g + 0.0722 * b
    }

    static let white = RGBA(r: 1, g: 1, b: 1)

    static let palette: [RGBA] = [
        RGBA(r: 1.00, g: 1.00, b: 1.00),
        RGBA(r: 0.11, g: 0.11, b: 0.12),
        RGBA(r: 1.00, g: 0.72, b: 0.80),
        RGBA(r: 0.94, g: 0.27, b: 0.33),
        RGBA(r: 1.00, g: 0.84, b: 0.36),
        RGBA(r: 0.56, g: 0.87, b: 0.76),
        RGBA(r: 0.53, g: 0.77, b: 0.98),
        RGBA(r: 0.75, g: 0.68, b: 0.96),
    ]
}

// MARK: - 액자 하나의 설정

struct FrameConfig: Codable, Identifiable, Equatable {
    var id: UUID = UUID()

    /// 앱 보관 폴더 안의 사진 파일 이름
    var imageFile: String? = nil

    var shape: PhotoShape = .rectangle
    var aspect: AspectChoice = .idPhoto
    /// 둥근 사각형 모서리 (짧은 변 대비 비율)
    var cornerRadius: Double = 0.14

    var frame: FrameStyle = .line
    var frameColor: RGBA = RGBA.white
    /// 액자 두께 (짧은 변 대비 비율)
    var frameWidth: Double = 0.045
    /// 폴라로이드 아래 문구
    var caption: String = ""

    var filter: PhotoFilter = .none
    /// 사진 확대 (1 = 꽉 채우기)
    var zoom: Double = 1
    /// 사진 위치 (-1 ... 1)
    var offsetX: Double = 0
    var offsetY: Double = 0

    /// 사진 가로 길이 (pt)
    var size: Double = 200
    var opacity: Double = 1
    /// 기울기 (도)
    var rotation: Double = 0
    var shadow: Bool = true

    var alwaysOnTop: Bool = true
    /// 잠금: 클릭이 사진을 통과
    var locked: Bool = false
    var hidden: Bool = false

    /// 화면에서의 창 중심 위치
    var centerX: Double? = nil
    var centerY: Double? = nil
}

extension FrameConfig {
    /// 나중에 항목이 늘어나도 예전 설정 파일을 그대로 읽을 수 있도록, 빠진 값은 기본값으로 채운다.
    init(from decoder: Decoder) throws {
        self.init()
        let c = try decoder.container(keyedBy: CodingKeys.self)

        func value<T: Decodable>(_ key: CodingKeys, _ fallback: T) -> T {
            let decoded = try? c.decodeIfPresent(T.self, forKey: key)
            return decoded ?? fallback
        }

        id = value(.id, id)
        imageFile = value(.imageFile, imageFile)
        shape = value(.shape, shape)
        aspect = value(.aspect, aspect)
        cornerRadius = value(.cornerRadius, cornerRadius)
        frame = value(.frame, frame)
        frameColor = value(.frameColor, frameColor)
        frameWidth = value(.frameWidth, frameWidth)
        caption = value(.caption, caption)
        filter = value(.filter, filter)
        zoom = value(.zoom, zoom)
        offsetX = value(.offsetX, offsetX)
        offsetY = value(.offsetY, offsetY)
        size = value(.size, size)
        opacity = value(.opacity, opacity)
        rotation = value(.rotation, rotation)
        shadow = value(.shadow, shadow)
        alwaysOnTop = value(.alwaysOnTop, alwaysOnTop)
        locked = value(.locked, locked)
        hidden = value(.hidden, hidden)
        centerX = value(.centerX, centerX)
        centerY = value(.centerY, centerY)
    }

    /// 주어진 상자 안에 들어가도록 크기만 맞춘 사본 (미리보기용)
    func fitted(in box: CGSize) -> FrameConfig {
        var c = self
        c.size = 100
        let base = FrameLayout(c).window
        let scale = min(box.width / base.width, box.height / base.height)
        c.size = Double(max(8, 100 * scale))
        return c
    }
}

// MARK: - 크기 계산

/// 설정으로부터 사진·액자·창 크기를 계산한다. 화면 그리기와 창 크기 조절이 같은 계산을 쓴다.
struct FrameLayout {
    /// 사진(모양) 영역
    let photo: CGSize
    /// 사진 바깥으로 나오는 액자 두께
    let thickness: CGFloat
    /// 액자를 포함한 전체 크기 (회전 전)
    let content: CGSize
    /// 그림자·회전 여백까지 포함한 창 크기
    let window: CGSize
    let shadowRadius: CGFloat
    let polaroidMargin: CGFloat
    let polaroidBottom: CGFloat

    init(_ config: FrameConfig) {
        let ratio: CGFloat = config.shape.usesAspect ? config.aspect.ratio : 1
        let w = CGFloat(max(8, config.size))
        let h = w / ratio
        let base = min(w, h)
        photo = CGSize(width: w, height: h)

        polaroidMargin = w * 0.065
        polaroidBottom = w * 0.25

        switch config.frame {
        case .none, .polaroid:
            thickness = 0
        case .line, .mat, .gold, .wood, .neon:
            thickness = max(1, base * CGFloat(config.frameWidth))
        }

        if config.frame == .polaroid {
            content = CGSize(width: w + polaroidMargin * 2, height: polaroidMargin + h + polaroidBottom)
        } else {
            content = CGSize(width: w + thickness * 2, height: h + thickness * 2)
        }

        shadowRadius = config.shadow ? min(18, max(3, base * 0.06)) : 0

        var pad: CGFloat = config.shadow ? shadowRadius * 2.4 : 2
        if config.frame == .neon {
            pad = max(pad, thickness * 2.6)
        }

        let radians = CGFloat(config.rotation) * CGFloat.pi / 180
        let cosA = abs(cos(radians))
        let sinA = abs(sin(radians))
        let rotatedW = content.width * cosA + content.height * sinA
        let rotatedH = content.width * sinA + content.height * cosA
        window = CGSize(width: ceil(rotatedW + pad * 2), height: ceil(rotatedH + pad * 2))
    }

    struct ImageDraw {
        /// 사진을 그릴 크기 (모양 영역을 항상 덮는다)
        let size: CGSize
        /// 한쪽으로 남는 여유 (이 범위 안에서 사진을 움직일 수 있다)
        let overflow: CGSize
    }

    static func imageDraw(imageSize: CGSize, photo: CGSize, zoom: CGFloat) -> ImageDraw {
        let iw = max(1, imageSize.width)
        let ih = max(1, imageSize.height)
        let scale = max(photo.width / iw, photo.height / ih) * max(1, zoom)
        let size = CGSize(width: iw * scale, height: ih * scale)
        let overflow = CGSize(width: max(0, (size.width - photo.width) / 2),
                              height: max(0, (size.height - photo.height) / 2))
        return ImageDraw(size: size, overflow: overflow)
    }
}
