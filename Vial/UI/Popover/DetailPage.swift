import SwiftUI

/// What a tower grows into: its history, what the number is made of, and a long list of apps, in
/// one card the size of the overview. The list scrolls within it. `Expand` draws the card.
struct DetailPage: View {
    /// More than anyone scrolls through; the rest of the processes use next to nothing.
    private static let listed = 50

    @Environment(\.vialAccent) private var accent
    let kind: MetricKind
    let store: MetricsStore
    let back: () -> Void

    var body: some View {
        let summary = store.summary(for: kind)
        VStack(spacing: 12) {
            Group {
                header(summary)
                history(color: summary.tint ?? accent)
                Divider()
            }
            .padding(.horizontal, 14)
            // Edge to edge, so the scroller runs in the margin instead of over the figures.
            apps
        }
        .padding(.top, 14)
    }

    private func header(_ summary: MetricSummary) -> some View {
        HStack(spacing: 8) {
            Button(action: back) {
                Image(systemName: "chevron.left")
                    .font(.body.weight(.semibold))
                    .frame(width: 26, height: 26)
                    .background(.primary.opacity(0.08), in: .circle)
                    .contentShape(.circle)
            }
            .buttonStyle(.plain)
            // Esc goes back a page before it closes the popover.
            .keyboardShortcut(.cancelAction)
            .focusable(false)
            .accessibilityLabel("Back")
            Text(kind.title)
                .font(.headline)
            Spacer()
            if let subvalue = summary.subvalue {
                Text(subvalue)
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }
            Text(summary.value)
                .font(.title2.weight(.semibold))
                .monospacedDigit()
                .contentTransition(.numericText())
                .foregroundStyle(summary.tint.map(AnyShapeStyle.init) ?? AnyShapeStyle(.primary))
        }
    }

    private func history(color: Color) -> some View {
        let history = kind == .cpu ? store.cpuHistory : store.memoryHistory
        let line = Sparkline(values: history.suffix(MetricsStore.historyLength), ceiling: 1,
                             capacity: max(history.count, MetricsStore.sparkLength))
        return VStack(alignment: .leading, spacing: 8) {
            ZStack {
                SparklineArea(line: line).fill(color.opacity(0.18))
                line.stroke(color, style: StrokeStyle(lineWidth: 1.4, lineCap: .round, lineJoin: .round))
            }
            .frame(height: 48)
            .overlay(alignment: .topLeading) {
                Text(Format.span(history.span(last: history.count)))
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }
            .accessibilityHidden(true)
            HStack(spacing: 0) {
                ForEach(stats, id: \.title) { stat in
                    VStack(alignment: .leading, spacing: 0) {
                        Text(stat.title)
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                        Text(stat.value)
                            .font(.system(size: 12.5, weight: .medium))
                            .monospacedDigit()
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .accessibilityElement(children: .combine)
                }
            }
        }
    }

    private var stats: [(title: String, value: String)] {
        switch kind {
        case .memory:
            let memory = store.memory
            let format = { (bytes: UInt64?) in bytes.map(Format.bytes) ?? "–" }
            return [("App", format(memory?.app)), ("Wired", format(memory?.wired)),
                    ("Compressed", format(memory?.compressed)), ("Swap", format(memory?.swapUsed))]
        default:
            var load = 0.0
            let hasLoad = getloadavg(&load, 1) == 1
            return [("User", store.cpu.map { Format.percent($0.user) } ?? "–"),
                    ("System", store.cpu.map { Format.percent($0.system) } ?? "–"),
                    ("Load (1 min)", hasLoad ? String(format: "%.2f", load) : "–"),
                    ("Cores", "\(ProcessInfo.processInfo.activeProcessorCount)")]
        }
    }

    private var apps: some View {
        ScrollView {
            LazyVStack(spacing: 10) {
                if let processes = store.processes {
                    ForEach(ProcessReader.top(processes, by: kind, count: Self.listed)) { entry in
                        DetailRow(entry: entry, kind: kind)
                    }
                } else {
                    ProgressView()
                        .controlSize(.small)
                        .padding(.top, 20)
                }
            }
            .padding([.horizontal, .bottom], 14)
        }
        // Keeps the scroller's end clear of the card's rounded corner.
        .contentMargins(.bottom, 10, for: .scrollIndicators)
        .frame(maxHeight: .infinity)
    }
}

/// The card a tower becomes. At `progress` 0 it has the tower's frame and only its liquid, at 1
/// it fills the overview and the liquid has drained away. Going back fills it again. The page is
/// laid out at full size throughout and revealed as it grows.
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
                    // Gone once the page is open, so nothing redraws behind the list.
                    if progress < 1 {
                        Water(level: store.towerLevel(kind), color: store.summary(for: kind).tint ?? accent,
                              drained: progress)
                    }
                }
                .clipShape(shape)
                .overlay { shape.strokeBorder(.primary.opacity(0.14), lineWidth: 1) }
                .frame(width: rect.width, height: rect.height)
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
}

/// An app with the page's figure on the right, and under its name the other one.
private struct DetailRow: View {
    let entry: ProcessEntry
    let kind: MetricKind

    var body: some View {
        let cpu = Format.finePercent(entry.cpu)
        let memory = Format.bytes(entry.memory)
        let other = kind == .memory ? "\(cpu) CPU" : memory
        HStack(spacing: 8) {
            Image(nsImage: IconCache.icon(for: entry.id))
                .resizable()
                .frame(width: 22, height: 22)
            VStack(alignment: .leading, spacing: 0) {
                Text(entry.name)
                    .font(.system(size: 12.5, weight: .medium))
                    .truncationMode(.middle)
                Text(entry.processCount > 1 ? "\(other) · \(entry.processCount) processes" : other)
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
            }
            .lineLimit(1)
            Spacer(minLength: 8)
            Text(kind == .memory ? memory : cpu)
                .font(.system(size: 12.5, weight: .medium))
        }
        .monospacedDigit()
        .help(entry.id)
        .accessibilityElement(children: .combine)
    }
}
