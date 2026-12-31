import SwiftUI

/// A metric's recent history, labeled with what it is and how far back it goes. It fills the
/// height it's given.
struct HistoryGraph: View {
    let history: History
    let color: Color
    var ceiling: Double?
    var floor: Double = 0
    var bottom: Double = 0
    var title: String?
    /// Words for the right side, given the highest value on the graph.
    var detail: ((Double) -> String)?

    var body: some View {
        // Readings stop while the popover is closed; older stretches would distort the time.
        let recent = history.unbroken()
        let line = Sparkline(values: recent.values, ceiling: ceiling, floor: floor, bottom: bottom,
                             capacity: max(recent.values.count, MetricsStore.sparkLength))
        VStack(alignment: .leading, spacing: 2) {
            HStack {
                Text([title, Format.span(recent.span)].compactMap(\.self).joined(separator: " · "))
                Spacer()
                if let detail {
                    Text(detail(recent.values.max() ?? 0))
                        .monospacedDigit()
                }
            }
            .font(.caption2)
            .foregroundStyle(.secondary)
            .lineLimit(1)
            ZStack {
                SparklineArea(line: line).fill(color.opacity(0.18))
                line.stroke(color, style: StrokeStyle(lineWidth: 1.4, lineCap: .round, lineJoin: .round))
            }
            .accessibilityHidden(true)
        }
        .accessibilityElement(children: .combine)
    }
}

/// Small titled figures in equal columns.
struct StatRow: View {
    let stats: [(String, String)]

    var body: some View {
        HStack(spacing: 0) {
            ForEach(stats, id: \.0) { title, value in
                VStack(alignment: .leading, spacing: 0) {
                    Text(title)
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                    Text(value)
                        .font(.system(size: 12.5, weight: .medium))
                        .monospacedDigit()
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .accessibilityElement(children: .combine)
            }
        }
    }
}

/// The apps using the most CPU or memory, each with the other figure under its name.
struct ProcessList: View {
    /// More than anyone scrolls through; the rest of the processes use next to nothing.
    private static let listed = 50

    let kind: MetricKind
    let processes: [ProcessEntry]?

    var body: some View {
        ScrollingRows(loading: processes == nil) {
            ForEach(ProcessReader.top(processes ?? [], by: kind, count: Self.listed)) { entry in
                let cpu = Format.finePercent(entry.cpu)
                let memory = Format.bytes(entry.memory)
                let other = kind == .memory ? "\(cpu) CPU" : memory
                DetailRow(path: entry.id, name: entry.name,
                          subtitle: entry.processCount > 1 ? "\(other) · \(entry.processCount) processes" : other,
                          value: kind == .memory ? memory : cpu)
            }
        }
    }
}

/// The apps using the network, read every 2 s while this is on screen.
struct TrafficList: View {
    let unit: NetworkUnit
    @State private var apps: [AppTraffic]?

    var body: some View {
        ScrollingRows(loading: apps == nil) {
            ForEach((apps ?? []).prefix(50)) { app in
                DetailRow(path: app.id, name: app.name, subtitle: "↑ " + Format.rate(app.rate.up, unit: unit),
                          value: "↓ " + Format.rate(app.rate.down, unit: unit))
            }
        }
        .task {
            var reader = TrafficReader()
            _ = await reader.read()
            // A short first wait, so the list isn't empty for long.
            var wait = Duration.seconds(1)
            while !Task.isCancelled {
                try? await Task.sleep(for: wait)
                if let read = await reader.read(), !Task.isCancelled { apps = read }
                wait = .seconds(2)
            }
        }
    }
}

/// The biggest installed apps. Clicking one shows it in Finder.
struct AppSizeList: View {
    @State private var apps: [AppSize]?

    var body: some View {
        ScrollingRows(loading: apps == nil) {
            ForEach((apps ?? []).prefix(50)) { app in
                Button {
                    NSWorkspace.shared.activateFileViewerSelecting([URL(fileURLWithPath: app.id)])
                } label: {
                    DetailRow(path: app.id, name: app.name,
                              subtitle: (app.id as NSString).deletingLastPathComponent,
                              value: Format.diskBytes(app.bytes))
                        .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .focusable(false)
            }
        }
        .task { apps = await AppSizeReader.read() }
    }
}

/// The temperature of each part of the Mac.
struct HeatList: View {
    @Environment(\.vialAccent) private var accent
    let heat: Heat?

    var body: some View {
        ScrollingRows(loading: heat == nil) {
            ForEach(heat?.parts ?? []) { reading in
                let temperature = reading.temperature
                VStack(spacing: 4) {
                    HStack(alignment: .firstTextBaseline) {
                        Text(reading.part.title)
                            .font(.system(size: 12.5, weight: .medium))
                        Spacer()
                        if temperature.hottest - temperature.average >= 1 {
                            Text("hottest \(Format.degrees(temperature.hottest))")
                                .font(.system(size: 11))
                                .foregroundStyle(.secondary)
                        }
                        Text(Format.degrees(temperature.average))
                            .font(.system(size: 12.5, weight: .medium))
                    }
                    .monospacedDigit()
                    // The same scale as the Temperature card's bar.
                    LevelBar(fraction: (temperature.average - 30) / 70, color: accent)
                }
                .padding(.vertical, 4)
                .accessibilityElement(children: .combine)
            }
        }
    }
}

private struct ScrollingRows<Rows: View>: View {
    let loading: Bool
    @ViewBuilder let rows: Rows

    var body: some View {
        ScrollView {
            LazyVStack(spacing: 10) {
                if loading {
                    ProgressView()
                        .controlSize(.small)
                        .padding(.top, 20)
                } else {
                    rows
                }
            }
            .padding([.horizontal, .bottom], 14)
        }
        // Keeps the scroller's end clear of the card's rounded corner.
        .contentMargins(.bottom, 10, for: .scrollIndicators)
        .frame(maxHeight: .infinity)
    }
}

/// An app with a figure on the right and another under its name.
private struct DetailRow: View {
    let path: String
    let name: String
    let subtitle: String
    let value: String

    var body: some View {
        HStack(spacing: 8) {
            Image(nsImage: IconCache.icon(for: path))
                .resizable()
                .frame(width: 22, height: 22)
            VStack(alignment: .leading, spacing: 0) {
                Text(name)
                    .font(.system(size: 12.5, weight: .medium))
                    .truncationMode(.middle)
                Text(subtitle)
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
            }
            .lineLimit(1)
            Spacer(minLength: 8)
            Text(value)
                .font(.system(size: 12.5, weight: .medium))
        }
        .monospacedDigit()
        .help(path)
        .accessibilityElement(children: .combine)
    }
}
