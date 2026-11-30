import SwiftUI

/// The active mode as one hairline: smoothed CPU average → fan speed, exactly the curve the controller
/// follows. The slope is drawn in the accent color and the climb to full speed (from the mode's setpoint) in terracotta.
/// macOS Auto, as measured, is a dashed reference behind it. The dot is where the fan really is; when
/// the case or interior adds speed, a short tick from the curve up to `curve + lift` shows how much.
struct FanCurveChart: View {
    let theme: MmTheme
    let mode: FanControlMode
    /// Manual mode's level, 0...1.
    let manualRatio: Double
    /// Current smoothed CPU °C and fan ratio, if known.
    let current: (celsius: Double, ratio: Double)?
    /// Extra speed the curve mode adds for the case and interior (0 = none).
    var lift: Double = 0
    let strings: Strings
    var height: CGFloat = 64

    static let minCelsius = 40.0
    static let maxCelsius = 105.0
    private static let step = 1.0

    var body: some View {
        Canvas { context, size in
            let top: CGFloat = 6, bottom: CGFloat = 13, inset: CGFloat = 2
            let plot = CGRect(x: inset, y: top, width: size.width - inset * 2, height: size.height - top - bottom)
            func x(_ celsius: Double) -> CGFloat {
                let clamped = min(max(celsius, Self.minCelsius), Self.maxCelsius)
                return plot.minX + CGFloat((clamped - Self.minCelsius) / (Self.maxCelsius - Self.minCelsius)) * plot.width
            }
            func y(_ ratio: Double) -> CGFloat { plot.maxY - CGFloat(min(max(ratio, 0), 1)) * plot.height }
            func samples(_ curve: LinearCurve) -> [CGPoint] {
                stride(from: Self.minCelsius, through: Self.maxCelsius + 0.001, by: Self.step).map {
                    CGPoint(x: x($0), y: y(curve($0)))
                }
            }
            let label = Font.system(size: 9, design: .monospaced)
            let profile = FanModeProfile.forMode(mode)

            // Baseline and temperature labels; a curve mode also marks its setpoint.
            var baseline = Path()
            baseline.move(to: CGPoint(x: plot.minX, y: plot.maxY))
            baseline.addLine(to: CGPoint(x: plot.maxX, y: plot.maxY))
            context.stroke(baseline, with: .color(theme.border), lineWidth: 0.75)
            let labelY = size.height - 1
            context.draw(Text("\(Int(Self.minCelsius))°").font(label).foregroundColor(theme.soft),
                         at: CGPoint(x: plot.minX, y: labelY), anchor: .bottomLeading)
            context.draw(Text("\(Int(Self.maxCelsius))°").font(label).foregroundColor(theme.soft),
                         at: CGPoint(x: plot.maxX, y: labelY), anchor: .bottomTrailing)
            if let profile {
                var tick = Path()
                tick.move(to: CGPoint(x: x(profile.setpoint), y: plot.maxY - 3))
                tick.addLine(to: CGPoint(x: x(profile.setpoint), y: plot.maxY + 2))
                context.stroke(tick, with: .color(theme.terracotta), lineWidth: 1)
                context.draw(Text("\(Int(profile.setpoint))°").font(label).foregroundColor(theme.soft),
                             at: CGPoint(x: x(profile.setpoint), y: labelY), anchor: .bottom)
            }

            let stroke = StrokeStyle(lineWidth: 1.5, lineCap: .round, lineJoin: .round)
            // macOS Auto (measured): the main line in Auto, a faint dashed reference behind a curve mode.
            if mode != .manual {
                let isMain = mode == .auto
                let dashed = StrokeStyle(lineWidth: isMain ? 1.5 : 1, lineCap: .round, lineJoin: .round,
                                         dash: isMain ? [] : [3, 3])
                context.stroke(Self.smoothPath(samples(FanModeProfile.autoReference)),
                               with: .color(theme.soft.opacity(isMain ? 0.9 : 0.55)), style: dashed)
                if !isMain {
                    context.draw(Text(strings.curveMacOS).font(label).foregroundColor(theme.soft.opacity(0.8)),
                                 at: CGPoint(x: x(100) + 4, y: y(0.45)), anchor: .leading)
                }
            }

            if let profile {
                let points = samples(profile.curve)
                let split = Int(((profile.setpoint - Self.minCelsius) / Self.step).rounded())
                context.stroke(Self.smoothPath(points, from: 0, to: split), with: .color(theme.accent), style: stroke)
                context.stroke(Self.smoothPath(points, from: split, to: points.count - 1),
                               with: .color(theme.terracotta), style: stroke)

                // The case / interior lift at the current temperature.
                if let now = current, lift >= 0.02 {
                    let base = profile.curve(now.celsius)
                    var bar = Path()
                    bar.move(to: CGPoint(x: x(now.celsius), y: y(base)))
                    bar.addLine(to: CGPoint(x: x(now.celsius), y: y(base + lift)))
                    context.stroke(bar, with: .color(theme.accent.opacity(0.55)),
                                   style: StrokeStyle(lineWidth: 1, lineCap: .round))
                    context.draw(Text(strings.curveLift(Int((lift * 100).rounded()))).font(label)
                                    .foregroundColor(theme.soft),
                                 at: CGPoint(x: x(now.celsius) + 7, y: y(base + lift)), anchor: .leading)
                }
            } else if mode == .manual {
                var line = Path()
                line.move(to: CGPoint(x: plot.minX, y: y(manualRatio)))
                line.addLine(to: CGPoint(x: plot.maxX, y: y(manualRatio)))
                context.stroke(line, with: .color(theme.accent), style: stroke)
            }

            // Where the fan really is: a soft halo around a solid dot
            guard let now = current else { return }
            let center = CGPoint(x: x(now.celsius), y: y(now.ratio))
            context.fill(Path(ellipseIn: CGRect(x: center.x - 6, y: center.y - 6, width: 12, height: 12)),
                         with: .color(theme.accent.opacity(0.15)))
            context.fill(Path(ellipseIn: CGRect(x: center.x - 2.8, y: center.y - 2.8, width: 5.6, height: 5.6)),
                         with: .color(theme.accent))
        }
        .frame(height: height)
    }

    private static func smoothPath(_ points: [CGPoint]) -> Path {
        smoothPath(points, from: 0, to: points.count - 1)
    }

    /// Catmull-Rom through `points[from...to]` as cubic Béziers, using the neighbours outside the range
    /// for tangents so two adjacent spans meet without a kink.
    private static func smoothPath(_ points: [CGPoint], from: Int, to: Int) -> Path {
        var path = Path()
        guard to > from, points.indices.contains(from), points.indices.contains(to) else { return path }
        path.move(to: points[from])
        for i in from..<to {
            let p0 = points[max(i - 1, 0)], p1 = points[i], p2 = points[i + 1], p3 = points[min(i + 2, points.count - 1)]
            // Control points kept within the span's own height, so the curve never overshoots at a kink
            // (where the climb starts) and stays true to the piecewise-linear curve it draws.
            let lo = min(p1.y, p2.y), hi = max(p1.y, p2.y)
            let c1 = CGPoint(x: p1.x + (p2.x - p0.x) / 6, y: min(max(p1.y + (p2.y - p0.y) / 6, lo), hi))
            let c2 = CGPoint(x: p2.x - (p3.x - p1.x) / 6, y: min(max(p2.y - (p3.y - p1.y) / 6, lo), hi))
            path.addCurve(to: p2, control1: c1, control2: c2)
        }
        return path
    }
}
