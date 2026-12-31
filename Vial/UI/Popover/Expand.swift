import SwiftUI

/// The card another card becomes. At `progress` 0 it has that card's frame and its liquid, bar
/// or graph; at 1 it fills the overview and that has drained away. Going back fills it again. The
/// page is laid out at full size throughout and revealed as it grows.
struct Expand: ViewModifier, Animatable {
    static let duration = 0.45

    let kind: MetricKind
    let store: MetricsStore
    let source: CGRect
    var progress: Double

    @Environment(\.vialAccent) private var accent

    var animatableData: Double {
        get { progress }
        set { progress = newValue }
    }

    func body(content: Content) -> some View {
        GeometryReader { proxy in
            let rect = CGRect(x: source.minX * (1 - progress), y: source.minY * (1 - progress),
                              width: source.width + (proxy.size.width - source.width) * progress,
                              height: source.height + (proxy.size.height - source.height) * progress)
            let shape = RoundedRectangle(cornerRadius: 18)
            ZStack(alignment: .topLeading) {
                ZStack {
                    Color.primary.opacity(0.05)
                    // Gone once the page is open, so nothing redraws behind it.
                    if progress < 1 { gauge }
                }
                .frame(width: rect.width, height: rect.height)
                .clipShape(shape)
                .overlay { shape.strokeBorder(.primary.opacity(0.14), lineWidth: 1) }
                .offset(x: rect.minX, y: rect.minY)
                content
                    .frame(width: proxy.size.width, height: proxy.size.height, alignment: .top)
                    .opacity(min(max((progress - 0.4) / 0.6, 0), 1))
                    .mask(alignment: .topLeading) {
                        shape.frame(width: rect.width, height: rect.height).offset(x: rect.minX, y: rect.minY)
                    }
            }
        }
    }

    /// What the clicked card shows its level with, running out.
    @ViewBuilder private var gauge: some View {
        let summary = store.summary(for: kind)
        let color = summary.tint ?? accent
        switch kind {
        case .cpu, .memory:
            Water(level: store.towerLevel(kind), color: color, drained: progress)
        case .temperature, .disk:
            let fraction = kind == .temperature ? store.temperatureFraction : store.disk?.fraction ?? 0
            LevelBar(fraction: fraction * (1 - progress), color: color)
                .padding(.horizontal, 14)
                .padding(.bottom, 12)
                .opacity(1 - progress)
                .frame(maxHeight: .infinity, alignment: .bottom)
        case .network:
            NetworkGraph(store: store)
                .frame(height: NetworkGraph.height * (1 - progress))
                .opacity(1 - progress)
                .frame(maxHeight: .infinity, alignment: .bottom)
        }
    }
}

/// A bar showing how full something is.
struct LevelBar: View {
    let fraction: Double
    let color: Color

    var body: some View {
        Capsule()
            .fill(.primary.opacity(0.12))
            .overlay(alignment: .leading) {
                GeometryReader { proxy in
                    Capsule().fill(color)
                        .frame(width: proxy.size.width * min(max(fraction, 0), 1))
                }
            }
            .frame(height: 4)
    }
}

/// The last minute of download, as the soft graph along the bottom of the network card.
struct NetworkGraph: View {
    static let height: CGFloat = 34

    @Environment(\.vialAccent) private var accent
    let store: MetricsStore

    var body: some View {
        let line = Sparkline(values: store.downHistory.suffix(MetricsStore.sparkLength), floor: 10_000,
                             capacity: MetricsStore.sparkLength)
        ZStack {
            SparklineArea(line: line).fill(accent.opacity(0.18))
            line.stroke(accent, style: StrokeStyle(lineWidth: 1.4, lineCap: .round, lineJoin: .round))
        }
        .accessibilityHidden(true)
    }
}
