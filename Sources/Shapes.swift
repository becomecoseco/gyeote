import SwiftUI

/// 사진을 오려내고 액자 테두리를 그리는 데 쓰는 모양
struct FrameShape: Shape {
    var kind: PhotoShape
    var cornerFraction: CGFloat = 0.14

    func path(in rect: CGRect) -> Path {
        switch kind {
        case .rectangle:
            return Path(rect)

        case .rounded:
            let radius = min(rect.width, rect.height) * min(0.5, max(0, cornerFraction))
            return Path(roundedRect: rect, cornerRadius: radius, style: .continuous)

        case .ellipse:
            return Path(ellipseIn: rect)

        case .arch:
            let radius = min(rect.width / 2, rect.height)
            var p = Path()
            p.move(to: CGPoint(x: rect.minX, y: rect.maxY))
            p.addLine(to: CGPoint(x: rect.minX, y: rect.minY + radius))
            p.addArc(center: CGPoint(x: rect.midX, y: rect.minY + radius),
                     radius: radius,
                     startAngle: .degrees(180),
                     endAngle: .degrees(360),
                     clockwise: false)
            p.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY))
            p.closeSubpath()
            return p

        case .heart:
            return FrameShape.heart(in: rect)

        case .star:
            return FrameShape.polygon(FrameShape.starPoints(points: 5, innerRatio: 0.5), in: rect)

        case .hexagon:
            return FrameShape.polygon(FrameShape.regularPoints(sides: 6), in: rect)

        case .flower:
            return FrameShape.polygon(FrameShape.flowerPoints(petals: 8, depth: 0.13), in: rect)
        }
    }

    // MARK: 모양 만들기

    private static func heart(in rect: CGRect) -> Path {
        func pt(_ x: CGFloat, _ y: CGFloat) -> CGPoint {
            CGPoint(x: rect.minX + x * rect.width, y: rect.minY + y * rect.height)
        }
        var p = Path()
        p.move(to: pt(0.50, 0.95))
        p.addCurve(to: pt(0.02, 0.36), control1: pt(0.20, 0.74), control2: pt(0.02, 0.56))
        p.addCurve(to: pt(0.27, 0.07), control1: pt(0.02, 0.19), control2: pt(0.13, 0.07))
        p.addCurve(to: pt(0.50, 0.22), control1: pt(0.38, 0.07), control2: pt(0.46, 0.14))
        p.addCurve(to: pt(0.73, 0.07), control1: pt(0.54, 0.14), control2: pt(0.62, 0.07))
        p.addCurve(to: pt(0.98, 0.36), control1: pt(0.87, 0.07), control2: pt(0.98, 0.19))
        p.addCurve(to: pt(0.50, 0.95), control1: pt(0.98, 0.56), control2: pt(0.80, 0.74))
        p.closeSubpath()
        return p
    }

    /// 단위 좌표의 점들을 주어진 사각형에 꽉 차게 맞춰 다각형으로 만든다.
    private static func polygon(_ points: [CGPoint], in rect: CGRect) -> Path {
        var p = Path()
        guard let first = points.first else { return p }

        var minX = first.x
        var maxX = first.x
        var minY = first.y
        var maxY = first.y
        for point in points {
            minX = min(minX, point.x)
            maxX = max(maxX, point.x)
            minY = min(minY, point.y)
            maxY = max(maxY, point.y)
        }
        let spanX = max(0.0001, maxX - minX)
        let spanY = max(0.0001, maxY - minY)

        func map(_ point: CGPoint) -> CGPoint {
            CGPoint(x: rect.minX + (point.x - minX) / spanX * rect.width,
                    y: rect.minY + (point.y - minY) / spanY * rect.height)
        }

        p.move(to: map(first))
        for point in points.dropFirst() {
            p.addLine(to: map(point))
        }
        p.closeSubpath()
        return p
    }

    private static func regularPoints(sides: Int) -> [CGPoint] {
        var result: [CGPoint] = []
        for i in 0..<sides {
            let angle = -CGFloat.pi / 2 + CGFloat(i) * 2 * CGFloat.pi / CGFloat(sides)
            result.append(CGPoint(x: cos(angle), y: sin(angle)))
        }
        return result
    }

    private static func starPoints(points: Int, innerRatio: CGFloat) -> [CGPoint] {
        var result: [CGPoint] = []
        let count = points * 2
        for i in 0..<count {
            let angle = -CGFloat.pi / 2 + CGFloat(i) * CGFloat.pi / CGFloat(points)
            let radius: CGFloat = (i % 2 == 0) ? 1 : innerRatio
            result.append(CGPoint(x: cos(angle) * radius, y: sin(angle) * radius))
        }
        return result
    }

    private static func flowerPoints(petals: Int, depth: CGFloat) -> [CGPoint] {
        var result: [CGPoint] = []
        let steps = 192
        for i in 0..<steps {
            let angle = CGFloat(i) * 2 * CGFloat.pi / CGFloat(steps)
            let radius = 1 - depth + depth * cos(angle * CGFloat(petals))
            result.append(CGPoint(x: cos(angle - CGFloat.pi / 2) * radius,
                                  y: sin(angle - CGFloat.pi / 2) * radius))
        }
        return result
    }
}
