import SwiftUI

/// The last minute of a 0–100 % reading.
struct HistoryChart: View {
    let points: [HistoryPoint]
    let tint: Color
    let label: String

    @State private var pointer: CGFloat?

    var body: some View {
        Canvas { context, size in
            let plot = TimePlot(points: points, size: size)
            for level in [0.0, 0.5, 1.0] {
                let y = plot.y(level)
                context.stroke(Path { $0.move(to: CGPoint(x: 0, y: y)); $0.addLine(to: CGPoint(x: size.width, y: y)) },
                               with: .style(.quaternary), lineWidth: 1)
            }
            plot.drawSeries(in: &context, tint: tint)
            if let pointer, let point = plot.nearest(to: pointer) {
                plot.drawCrosshair(at: point, in: &context, tint: tint)
            }
        }
        .chartPointer($pointer)
        .overlay(alignment: .topLeading) {
            ChartTooltip(pointer: pointer, points: points) { point in
                "\(Format.percent(point.value))%"
            }
        }
        .chartScale(top: "100%", middle: "50%", bottom: "0%")
        .accessibilityElement()
        .accessibilityLabel("\(label), last minute")
        .accessibilityValue(points.last.map { "\(Format.percent($0.value)) percent" } ?? "No data")
    }
}

/// Two directions of traffic in MB/s: one above the baseline, the other below it. Both halves share one scale.
struct TrafficChart: View {
    struct Direction {
        let name: String
        let symbol: String
        let points: [HistoryPoint]

        var peak: Double { points.map(\.value).max() ?? 0 }
        var latest: Double { points.last?.value ?? 0 }
    }

    let title: String
    let upper: Direction
    let lower: Direction
    let tint: Color

    @State private var pointer: CGFloat?

    var body: some View {
        let scale = Self.scale(for: max(upper.peak, lower.peak))
        Canvas { context, size in
            let half = CGSize(width: size.width, height: size.height / 2)
            let above = TimePlot(points: upper.points, size: half, maximum: scale)
            let below = TimePlot(points: lower.points, size: half, maximum: scale, isFlipped: true, top: half.height)

            for y in [above.y(scale), above.y(0), below.y(scale)] {
                context.stroke(Path { $0.move(to: CGPoint(x: 0, y: y)); $0.addLine(to: CGPoint(x: size.width, y: y)) },
                               with: .style(.quaternary), lineWidth: 1)
            }
            above.drawSeries(in: &context, tint: tint)
            below.drawSeries(in: &context, tint: tint)
            if let pointer {
                for plot in [above, below] {
                    if let point = plot.nearest(to: pointer) {
                        plot.drawCrosshair(at: point, in: &context, tint: tint)
                    }
                }
            }
        }
        .chartPointer($pointer)
        .overlay(alignment: .topLeading) {
            ChartTooltip(pointer: pointer, points: upper.points) { point in
                let other = lower.points.first { $0.time == point.time }?.value ?? 0
                return "\(upper.symbol) \(Format.megabytes(point.value))  "
                    + "\(lower.symbol) \(Format.megabytes(other)) MB/s"
            }
        }
        .chartScale(top: "\(upper.symbol) \(scale.formatted())", middle: "0",
                    bottom: "\(lower.symbol) \(scale.formatted())")
        .accessibilityElement()
        .accessibilityLabel("\(title), last minute")
        .accessibilityValue("\(upper.name) \(Format.megabytes(upper.latest)), "
                            + "\(lower.name) \(Format.megabytes(lower.latest)) megabytes per second")
    }

    /// The smallest round number that fits the busiest moment on screen.
    private static func scale(for peak: Double) -> Double {
        let steps = [0.1, 0.25, 0.5, 1, 2.5, 5, 10, 25, 50, 125, 250, 500, 1000, 2500, 5000, 10000]
        return steps.first { $0 >= peak } ?? peak
    }
}

/// Maps history onto a canvas. The newest point sits at the right edge, older ones move left.
private struct TimePlot {
    /// Room for the line's width and the end marker, so neither is cut off.
    private static let inset: CGFloat = 5

    let points: [HistoryPoint]
    let size: CGSize
    var maximum = 1.0
    var isFlipped = false
    var top: CGFloat = 0

    static func x(_ time: TimeInterval, newest: TimeInterval, width: CGFloat) -> CGFloat {
        (width - inset) * (1 - (newest - time) / Monitor.historyLength)
    }

    func x(_ point: HistoryPoint) -> CGFloat {
        Self.x(point.time, newest: points.last?.time ?? point.time, width: size.width)
    }

    func y(_ value: Double) -> CGFloat {
        let height = size.height - Self.inset
        let length = height * min(1, value / maximum)
        return isFlipped ? top + length : top + size.height - length
    }

    func nearest(to pointer: CGFloat) -> HistoryPoint? {
        points.min { abs(x($0) - pointer) < abs(x($1) - pointer) }
    }

    func drawSeries(in context: inout GraphicsContext, tint: Color) {
        guard let first = points.first, let last = points.last, points.count > 1 else { return }
        let line = Path { path in
            path.move(to: position(first))
            for point in points.dropFirst() { path.addLine(to: position(point)) }
        }
        var area = line
        area.addLine(to: CGPoint(x: x(last), y: y(0)))
        area.addLine(to: CGPoint(x: x(first), y: y(0)))
        area.closeSubpath()

        context.fill(area, with: .linearGradient(Gradient(colors: [tint.opacity(0.35), tint.opacity(0.04)]),
                                                 startPoint: CGPoint(x: 0, y: y(maximum)),
                                                 endPoint: CGPoint(x: 0, y: y(0))))
        context.stroke(line, with: .color(tint), style: StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round))
        drawMarker(at: position(last), in: &context, tint: tint)
    }

    func drawCrosshair(at point: HistoryPoint, in context: inout GraphicsContext, tint: Color) {
        let x = x(point)
        context.stroke(Path { $0.move(to: CGPoint(x: x, y: top)); $0.addLine(to: CGPoint(x: x, y: top + size.height)) },
                       with: .style(.secondary), lineWidth: 1)
        drawMarker(at: position(point), in: &context, tint: tint)
    }

    private func position(_ point: HistoryPoint) -> CGPoint {
        CGPoint(x: x(point), y: y(point.value))
    }

    private func drawMarker(at center: CGPoint, in context: inout GraphicsContext, tint: Color) {
        let dot = CGRect(x: center.x - 4, y: center.y - 4, width: 8, height: 8)
        context.fill(Path(ellipseIn: dot), with: .color(tint))
        context.stroke(Path(ellipseIn: dot), with: .color(.white), lineWidth: 1.5)
    }
}

/// The value and age of the point under the pointer.
private struct ChartTooltip: View {
    let pointer: CGFloat?
    let points: [HistoryPoint]
    let text: (HistoryPoint) -> String

    var body: some View {
        GeometryReader { proxy in
            if let pointer, let newest = points.last {
                let plot = TimePlot(points: points, size: proxy.size)
                if let point = plot.nearest(to: pointer) {
                    let age = newest.time - point.time
                    HStack(spacing: 6) {
                        Text(text(point)).fontWeight(.semibold)
                        Text(age < 1 ? "now" : "\(Int(age.rounded())) s ago").foregroundStyle(.secondary)
                    }
                    .font(.caption.monospacedDigit())
                    .fixedSize()
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .background(.regularMaterial, in: .capsule)
                    .modifier(FollowPointer(x: plot.x(point), width: proxy.size.width))
                }
            }
        }
        .allowsHitTesting(false)
    }
}

/// Centers a view on `x` but keeps it inside the chart.
private struct FollowPointer: ViewModifier {
    let x: CGFloat
    let width: CGFloat
    @State private var ownWidth: CGFloat = 0

    func body(content: Content) -> some View {
        content
            .onGeometryChange(for: CGFloat.self, of: \.size.width) { ownWidth = $0 }
            .offset(x: max(0, min(width - ownWidth, x - ownWidth / 2)), y: 4)
    }
}

private extension View {
    /// Adds the value axis in its own column, so the data never runs under the labels.
    func chartScale(top: String, middle: String, bottom: String) -> some View {
        HStack(spacing: 8) {
            VStack(alignment: .trailing) {
                Text(top)
                Spacer(minLength: 0)
                Text(middle)
                Spacer(minLength: 0)
                Text(bottom)
            }
            .font(.caption2.monospacedDigit())
            .foregroundStyle(.secondary)
            .frame(width: 42, alignment: .trailing)
            self
        }
    }

    func chartPointer(_ position: Binding<CGFloat?>) -> some View {
        onContinuousHover { phase in
            switch phase {
            case .active(let location): position.wrappedValue = location.x
            case .ended: position.wrappedValue = nil
            }
        }
    }
}
