import SwiftUI

/// A sun going down over the sea. Its height is the countdown: 1 = high, 0 = gone.
struct HorizonScene: View {
    var progress: Double
    var sunX: Double = 0.5
    var horizon: Double = 0.7
    var sunScale: Double = 0.09

    var body: some View {
        Canvas { ctx, size in
            let p = min(1, max(0, progress))
            let line = size.height * horizon
            let r = min(size.width, size.height) * sunScale
            let sun = CGPoint(x: size.width * sunX, y: line + r * 1.1 - p * r * 3.6)
            let sky = CGRect(x: 0, y: 0, width: size.width, height: line)
            let sea = CGRect(x: 0, y: line, width: size.width, height: size.height - line)

            ctx.fill(Path(sky), with: .linearGradient(
                Gradient(stops: [
                    .init(color: mix((9, 24, 38), (16, 44, 62), p), location: 0),
                    .init(color: mix((17, 48, 64), (38, 92, 108), p), location: 0.6),
                    .init(color: mix((66, 74, 82), (196, 142, 104), p), location: 1),
                ]),
                startPoint: .zero, endPoint: CGPoint(x: 0, y: line)))

            var above = ctx
            above.clip(to: Path(sky))
            let glow = r * 6
            above.fill(Path(ellipseIn: CGRect(x: sun.x - glow, y: sun.y - glow, width: glow * 2, height: glow * 2)),
                       with: .radialGradient(
                        Gradient(colors: [Color(red: 1, green: 0.76, blue: 0.5).opacity(0.25 + 0.25 * p), .clear]),
                        center: sun, startRadius: r * 0.6, endRadius: glow))
            above.fill(Path(ellipseIn: CGRect(x: sun.x - r, y: sun.y - r, width: r * 2, height: r * 2)),
                       with: .color(mix((240, 140, 92), (255, 214, 158), p)))

            ctx.fill(Path(sea), with: .linearGradient(
                Gradient(colors: [mix((18, 44, 58), (40, 84, 96), p), mix((6, 17, 28), (9, 30, 44), p)]),
                startPoint: CGPoint(x: 0, y: line), endPoint: CGPoint(x: 0, y: size.height)))

            // Broken reflection under the sun
            let widths = [1.5, 1.0, 1.3, 0.7, 0.95, 0.45, 0.6]
            for (i, w) in widths.enumerated() {
                let t = Double(i) / Double(widths.count)
                let h = max(1, r * 0.055)
                let rect = CGRect(x: sun.x - r * w, y: line + r * 0.18 + r * 1.9 * t, width: r * w * 2, height: h)
                ctx.fill(Path(roundedRect: rect, cornerRadius: h / 2),
                         with: .color(Color(red: 1, green: 0.8, blue: 0.58).opacity((0.12 + 0.4 * p) * (1 - t * 0.8))))
            }
        }
    }

    private typealias RGB = (Double, Double, Double)
    private func mix(_ a: RGB, _ b: RGB, _ t: Double) -> Color {
        Color(red: (a.0 + (b.0 - a.0) * t) / 255, green: (a.1 + (b.1 - a.1) * t) / 255, blue: (a.2 + (b.2 - a.2) * t) / 255)
    }
}

extension Color {
    static let sun = Color(red: 0.87, green: 0.48, blue: 0.27)
}
