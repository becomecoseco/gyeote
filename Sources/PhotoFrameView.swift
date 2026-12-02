import AppKit
import SwiftUI

/// 액자 하나를 그린다. 떠 있는 창, 설정 창 미리보기, 작은 견본이 모두 이 뷰를 쓴다.
struct PhotoFrameView: View {
    let config: FrameConfig
    let image: NSImage?
    var showsHint: Bool = true

    var body: some View {
        let layout = FrameLayout(config)
        framed(layout)
            .frame(width: layout.content.width, height: layout.content.height)
            .compositingGroup()
            .shadow(color: Color.black.opacity(config.shadow ? 0.38 : 0),
                    radius: layout.shadowRadius,
                    x: 0,
                    y: layout.shadowRadius * 0.35)
            .rotationEffect(.degrees(config.rotation))
            .opacity(config.opacity)
            .frame(width: layout.window.width, height: layout.window.height)
    }

    private var shape: FrameShape {
        FrameShape(kind: config.shape, cornerFraction: CGFloat(config.cornerRadius))
    }

    @ViewBuilder
    private func framed(_ layout: FrameLayout) -> some View {
        if config.frame == .polaroid {
            polaroid(layout)
        } else {
            ZStack {
                frameLayers(layout)
                    .frame(width: layout.photo.width, height: layout.photo.height)
                photo(layout)
                if config.frame != .none {
                    shape
                        .stroke(Color.black.opacity(0.2), lineWidth: 1)
                        .frame(width: layout.photo.width, height: layout.photo.height)
                }
            }
        }
    }

    // MARK: 사진

    private func photo(_ layout: FrameLayout) -> some View {
        ZStack {
            if let image = image, image.size.width > 0, image.size.height > 0 {
                let draw = FrameLayout.imageDraw(imageSize: image.size,
                                                 photo: layout.photo,
                                                 zoom: CGFloat(config.zoom))
                Image(nsImage: image)
                    .resizable()
                    .interpolation(.high)
                    .frame(width: draw.size.width, height: draw.size.height)
                    .offset(x: draw.overflow.width * CGFloat(config.offsetX),
                            y: draw.overflow.height * CGFloat(config.offsetY))
                    .modifier(FilterModifier(filter: config.filter))
            } else {
                placeholder(layout)
            }
        }
        .frame(width: layout.photo.width, height: layout.photo.height)
        .clipShape(shape)
    }

    private func placeholder(_ layout: FrameLayout) -> some View {
        let w = layout.photo.width
        return ZStack {
            LinearGradient(colors: [Color(red: 1.00, green: 0.71, blue: 0.76),
                                    Color(red: 0.78, green: 0.70, blue: 0.96)],
                           startPoint: .topLeading,
                           endPoint: .bottomTrailing)
            if showsHint {
                VStack(spacing: w * 0.04) {
                    Image(systemName: "heart.fill")
                        .font(.system(size: max(8, w * 0.18)))
                    Text("사진을 여기로\n끌어다 놓으세요")
                        .font(.system(size: max(8, w * 0.07), weight: .semibold))
                        .multilineTextAlignment(.center)
                }
                .foregroundColor(.white)
            }
        }
        .frame(width: layout.photo.width, height: layout.photo.height)
    }

    // MARK: 액자

    /// 모양 테두리를 따라 바깥으로 `outset`만큼 나오는 띠. 안쪽 절반은 사진이 덮는다.
    private func band<S: ShapeStyle>(_ style: S, _ outset: CGFloat) -> some View {
        shape.stroke(style, style: StrokeStyle(lineWidth: max(0, outset) * 2,
                                               lineCap: .round,
                                               lineJoin: config.shape.sharpCorners ? .miter : .round))
    }

    @ViewBuilder
    private func frameLayers(_ layout: FrameLayout) -> some View {
        let t = layout.thickness
        let tint = config.frameColor.color
        switch config.frame {
        case .none, .polaroid:
            EmptyView()

        case .line:
            band(tint, t)

        case .mat:
            ZStack {
                band(tint, t)
                band(Color.black.opacity(0.28), t * 0.76)
                band(Color(red: 0.98, green: 0.97, blue: 0.94), t * 0.72)
                band(Color.black.opacity(0.14), t * 0.06)
            }

        case .gold:
            ZStack {
                band(LinearGradient(colors: PhotoFrameView.gold, startPoint: .topLeading, endPoint: .bottomTrailing), t)
                band(Color(red: 0.42, green: 0.28, blue: 0.05).opacity(0.75), t * 0.64)
                band(LinearGradient(colors: PhotoFrameView.gold, startPoint: .bottomTrailing, endPoint: .topLeading), t * 0.54)
                band(Color(red: 0.36, green: 0.23, blue: 0.04).opacity(0.8), t * 0.14)
            }

        case .wood:
            ZStack {
                band(LinearGradient(colors: PhotoFrameView.wood, startPoint: .topLeading, endPoint: .bottomTrailing), t)
                band(Color(red: 0.20, green: 0.11, blue: 0.05).opacity(0.7), t * 0.5)
                band(LinearGradient(colors: PhotoFrameView.wood, startPoint: .bottomTrailing, endPoint: .topLeading), t * 0.42)
                band(Color(red: 0.16, green: 0.09, blue: 0.04).opacity(0.75), t * 0.1)
            }

        case .neon:
            ZStack {
                band(tint, t * 1.1)
                    .blur(radius: t * 0.7)
                    .opacity(0.85)
                band(tint, t * 0.8)
                band(Color.white.opacity(0.85), t * 0.55)
                band(tint, t * 0.25)
            }
        }
    }

    private static let gold: [Color] = [
        Color(red: 0.99, green: 0.91, blue: 0.56),
        Color(red: 0.80, green: 0.60, blue: 0.20),
        Color(red: 0.98, green: 0.86, blue: 0.47),
        Color(red: 0.66, green: 0.46, blue: 0.12),
        Color(red: 0.95, green: 0.81, blue: 0.42),
    ]

    private static let wood: [Color] = [
        Color(red: 0.62, green: 0.40, blue: 0.22),
        Color(red: 0.42, green: 0.25, blue: 0.12),
        Color(red: 0.58, green: 0.36, blue: 0.19),
        Color(red: 0.36, green: 0.21, blue: 0.10),
        Color(red: 0.55, green: 0.34, blue: 0.18),
    ]

    // MARK: 폴라로이드

    private func polaroid(_ layout: FrameLayout) -> some View {
        let ink: Color = config.frameColor.luminance > 0.6 ? Color(white: 0.2) : Color.white
        return VStack(spacing: 0) {
            photo(layout)
                .overlay(shape.stroke(Color.black.opacity(0.16), lineWidth: 1))
                .padding(.top, layout.polaroidMargin)
            Text(config.caption)
                .font(.custom("Nanum Pen Script", size: max(6, layout.polaroidBottom * 0.6)))
                .foregroundColor(ink)
                .lineLimit(1)
                .minimumScaleFactor(0.4)
                .frame(width: layout.photo.width, height: layout.polaroidBottom)
        }
        .frame(width: layout.content.width, height: layout.content.height, alignment: .top)
        .background(
            RoundedRectangle(cornerRadius: max(1.5, layout.photo.width * 0.012), style: .continuous)
                .fill(config.frameColor.color)
        )
    }
}

/// 사진 색감 필터
struct FilterModifier: ViewModifier {
    let filter: PhotoFilter

    @ViewBuilder
    func body(content: Content) -> some View {
        switch filter {
        case .none:
            content
        case .mono:
            content.grayscale(1)
        case .sepia:
            content
                .grayscale(1)
                .colorMultiply(Color(red: 1.0, green: 0.88, blue: 0.70))
        case .vivid:
            content
                .saturation(1.35)
                .contrast(1.06)
        }
    }
}
