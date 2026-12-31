import SwiftUI

/// The popover's content: CPU and memory as two towers whose liquid rises to the current level,
/// each listing the apps using the most, then network, then temperature and free disk space.
struct Overview: View {
    let model: AppModel
    /// The card that has grown into its page. That page draws its surface meanwhile.
    var expanded: MetricKind?
    /// The card clicked, and where it is within the overview.
    var onSelect: (MetricKind, CGRect) -> Void = { _, _ in }

    nonisolated static let space = "overview"

    private var store: MetricsStore { model.store }

    var body: some View {
        VStack(spacing: 12) {
            HStack(alignment: .top, spacing: 12) {
                Tower(kind: .cpu, store: store, shown: expanded != .cpu) { onSelect(.cpu, $0) }
                Tower(kind: .memory, store: store, shown: expanded != .memory) { onSelect(.memory, $0) }
            }
            .fixedSize(horizontal: false, vertical: true)
            NetworkCard(store: store, shown: expanded != .network) { onSelect(.network, $0) }
            HStack(spacing: 12) {
                Chip(kind: .temperature, symbol: "thermometer.medium", summary: store.summary(for: .temperature),
                     fraction: store.temperatureFraction, shown: expanded != .temperature) { onSelect(.temperature, $0) }
                Chip(kind: .disk, symbol: "internaldrive", summary: store.summary(for: .disk),
                     fraction: store.disk?.fraction ?? 0, shown: expanded != .disk) { onSelect(.disk, $0) }
            }
        }
        .coordinateSpace(.named(Self.space))
    }
}

extension MetricsStore {
    /// Where the liquid stands in a tower, and in the page it grows into.
    func towerLevel(_ kind: MetricKind) -> Double {
        max((kind == .cpu ? cpu?.total : memory?.fraction) ?? 0, TubeLevel.sliver)
    }

    /// How full a temperature bar is: 30 °C is a cold Mac and 100 °C is the limit. Without
    /// sensors, the thermal state.
    var temperatureFraction: Double {
        let fraction: Double = if let temperature {
            (temperature.average - 30) / 70
        } else {
            switch thermalState {
            case .nominal: 0.25
            case .fair: 0.5
            case .serious: 0.75
            default: 1
            }
        }
        return min(max(fraction, 0), 1)
    }
}

// MARK: - Towers

/// A tall card that is a tube: its liquid rises to the load behind a big number and the apps
/// using the most.
private struct Tower: View {
    @Environment(\.vialAccent) private var accent
    let kind: MetricKind
    let store: MetricsStore
    let shown: Bool
    let open: (CGRect) -> Void

    var body: some View {
        let summary = store.summary(for: kind)
        let color = summary.tint ?? accent
        VStack(alignment: .leading, spacing: 8) {
            VStack(alignment: .leading, spacing: 0) {
                CardTitle(title: kind.title)
                Text(summary.value)
                    .font(.system(size: 34, weight: .semibold))
                    .monospacedDigit()
                    .contentTransition(.numericText())
                    .foregroundStyle(summary.tint.map(AnyShapeStyle.init) ?? AnyShapeStyle(.primary))
                // Memory says when the system is under pressure, and keeps the line otherwise so
                // both towers stay the same height.
                Text(summary.subvalue ?? " ")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            AppList(kind: kind, entries: store.processes, count: store.appCount)
            Spacer(minLength: 0)
        }
        .padding(14)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background {
            Water(level: store.towerLevel(kind), color: color)
                .opacity(shown ? 1 : 0)
                .animation(Openable.surfaceReturn(shown), value: shown)
        }
        .modifier(Openable(shown: shown, open: open))
        .accessibilityElement(children: .contain)
        .accessibilityLabel(kind.title)
        .accessibilityValue(summary.spoken)
        .accessibilityAddTraits(.isButton)
    }
}

// MARK: - Cards

/// Download and upload, with the last minute of download as a soft graph along the bottom.
private struct NetworkCard: View {
    let store: MetricsStore
    let shown: Bool
    let open: (CGRect) -> Void

    var body: some View {
        let unit = store.networkUnit
        let down = store.network.map { "↓ " + Format.rate($0.down, unit: unit) } ?? "–"
        let up = store.network.map { "↑ " + Format.rate($0.up, unit: unit) }
        let summary = store.summary(for: .network)
        VStack(alignment: .leading, spacing: 4) {
            CardTitle(title: "Network", symbol: "arrow.up.arrow.down")
            HStack(alignment: .firstTextBaseline, spacing: 10) {
                Text(down)
                    .font(.title3.weight(.semibold))
                if let up {
                    Text(up)
                        .font(.callout)
                        .foregroundStyle(.secondary)
                }
            }
            .monospacedDigit()
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 12)
        .frame(maxWidth: .infinity, minHeight: 92, maxHeight: 92, alignment: .topLeading)
        .background(alignment: .bottom) {
            NetworkGraph(store: store)
                .frame(height: NetworkGraph.height)
                .opacity(shown ? 1 : 0)
                .animation(Openable.surfaceReturn(shown), value: shown)
        }
        .modifier(Openable(shown: shown, open: open))
        .accessibilityElement(children: .combine)
        .accessibilityLabel("Network")
        .accessibilityValue(summary.spoken)
        .accessibilityAddTraits(.isButton)
    }
}

/// A small card: a title, a value and a bar showing how full it is.
private struct Chip: View {
    @Environment(\.vialAccent) private var accent
    let kind: MetricKind
    let symbol: String
    let summary: MetricSummary
    let fraction: Double
    let shown: Bool
    let open: (CGRect) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            CardTitle(title: kind.title, symbol: symbol)
            SummaryText(summary: summary, size: .body)
            LevelBar(fraction: fraction, color: summary.tint ?? accent)
                .padding(.top, 2)
                .opacity(shown ? 1 : 0)
                .animation(Openable.surfaceReturn(shown), value: shown)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .modifier(Openable(shown: shown, open: open))
        .accessibilityElement(children: .combine)
        .accessibilityLabel(kind.title)
        .accessibilityValue(summary.spoken)
        .accessibilityAddTraits(.isButton)
    }
}

/// A card's name.
private struct CardTitle: View {
    let title: String
    var symbol: String?

    var body: some View {
        Group {
            if let symbol {
                Label(title, systemImage: symbol)
            } else {
                Text(title)
            }
        }
        .font(.caption.weight(.medium))
        .foregroundStyle(.secondary)
    }
}

/// Makes a card open its page: a little bigger on hover, and reporting where it is for the page to
/// grow out of.
private struct Openable: ViewModifier {
    let shown: Bool
    let open: (CGRect) -> Void
    @State private var hovering = false
    @State private var frame = CGRect.zero
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// A card's surface goes at once when the page takes it over, and comes back when the page lands.
    static func surfaceReturn(_ shown: Bool) -> Animation? {
        shown ? .linear(duration: 0.01).delay(Expand.duration) : nil
    }

    func body(content: Content) -> some View {
        content
            .card(shown: shown, animation: Self.surfaceReturn(shown))
            .contentShape(.rect(cornerRadius: 18))
            .onGeometryChange(for: CGRect.self) { $0.frame(in: .named(Overview.space)) } action: { frame = $0 }
            .scaleEffect(shown && hovering ? 1.015 : 1)
            .animation(reduceMotion ? nil : .easeOut(duration: 0.15), value: hovering)
            .onHover { hovering = $0 }
            .pointerStyle(.link)
            .onTapGesture { open(frame) }
            .accessibilityAction { open(frame) }
    }
}

private extension View {
    /// The look every card shares: a faint fill and a hairline edge, drawn on the popover's glass
    /// rather than as more glass. Whatever is drawn behind the content is clipped to the shape.
    func card(shown: Bool = true, animation: Animation? = nil) -> some View {
        background(Color.primary.opacity(shown ? 0.05 : 0).animation(animation, value: shown))
            .clipShape(.rect(cornerRadius: 18))
            .overlay {
                RoundedRectangle(cornerRadius: 18)
                    .strokeBorder(.primary.opacity(shown ? 0.14 : 0), lineWidth: 1)
                    .animation(animation, value: shown)
            }
    }
}
