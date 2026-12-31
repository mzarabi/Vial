import SwiftUI

/// What a card grows into: its history, what the number is made of, and mostly a list of apps,
/// in one card the size of the overview. Lists scroll within it. `Expand` draws the card.
struct DetailPage: View {
    @Environment(\.vialAccent) private var accent
    let kind: MetricKind
    let store: MetricsStore
    let back: () -> Void
    /// Only read for the Temperature page.
    @State private var heat: Heat?

    private var color: Color { store.summary(for: kind).tint ?? accent }

    var body: some View {
        VStack(spacing: 12) {
            Group {
                header
                top
                Divider()
            }
            .padding(.horizontal, 14)
            // Edge to edge, so a scroller runs in the margin instead of over the figures.
            bottom
        }
        .padding(.top, 14)
        // Clicking the open card again shrinks it back. Buttons in its list keep their own click.
        .contentShape(.rect(cornerRadius: 18))
        .pointerStyle(.link)
        .onTapGesture(perform: back)
        .task {
            guard kind == .temperature else { return }
            while !Task.isCancelled {
                heat = await HeatReader.shared.read()
                try? await Task.sleep(for: .seconds(2))
            }
        }
    }

    private var header: some View {
        let summary = store.summary(for: kind)
        // "57% High" reads well either way round; "free 219 GB" and "↑ ↓" don't.
        let trailing = kind == .disk || kind == .network
        let subvalue = summary.subvalue.map {
            Text($0).font(.callout).foregroundStyle(.secondary)
        }
        // A button for VoiceOver and Esc, which goes back a page before it closes the popover.
        return Button(action: back) {
            HStack(spacing: 8) {
                Text(kind.title)
                    .font(.headline)
                Spacer()
                if !trailing { subvalue }
                Text(summary.value)
                    .font(.title2.weight(.semibold))
                    .monospacedDigit()
                    .contentTransition(.numericText())
                    .foregroundStyle(summary.tint.map(AnyShapeStyle.init) ?? AnyShapeStyle(.primary))
                if trailing { subvalue }
            }
            .lineLimit(1)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .keyboardShortcut(.cancelAction)
        .focusable(false)
        .accessibilityHint("Back to overview")
    }

    // MARK: Above the line

    @ViewBuilder private var top: some View {
        switch kind {
        case .cpu:
            VStack(spacing: 8) {
                HistoryGraph(history: store.cpuHistory, color: color, ceiling: 1)
                    .frame(height: 48)
                StatRow(stats: cpuStats)
            }
        case .memory:
            VStack(spacing: 8) {
                HistoryGraph(history: store.memoryHistory, color: color, ceiling: 1)
                    .frame(height: 48)
                StatRow(stats: memoryStats)
            }
        case .temperature:
            VStack(spacing: 8) {
                HistoryGraph(history: store.temperatureHistory, color: color, ceiling: 100, bottom: 30)
                    .frame(height: 48)
                StatRow(stats: heatStats)
            }
        case .network:
            VStack(spacing: 8) {
                rateGraph("Download", store.downHistory, rate: store.network?.down)
                    .frame(height: 48)
                rateGraph("Upload", store.upHistory, rate: store.network?.up)
                    .frame(height: 48)
            }
        case .disk:
            VStack(spacing: 8) {
                LevelBar(fraction: store.disk?.fraction ?? 0, color: color)
                StatRow(stats: [("Used", diskSize(store.disk?.used)), ("Free", diskSize(store.disk?.free)),
                                ("Total", diskSize(store.disk?.total))])
                StatRow(stats: [("Reading", speed(store.diskActivity?.read)), ("Writing", speed(store.diskActivity?.write)),
                                ("", "")])
            }
        }
    }

    // MARK: Below the line

    @ViewBuilder private var bottom: some View {
        switch kind {
        case .cpu, .memory:
            ProcessList(kind: kind, processes: store.processes)
        case .temperature:
            // The CPU page lists the busiest apps; this one says which part is warm.
            HeatList(heat: heat)
        case .network:
            TrafficList(apps: store.traffic, unit: store.networkUnit)
        case .disk:
            VStack(alignment: .leading, spacing: 8) {
                Text("Biggest apps")
                    .font(.caption.weight(.medium))
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 14)
                AppSizeList()
            }
        }
    }

    // MARK: Figures

    private func rateGraph(_ title: String, _ history: History, rate: Double?) -> some View {
        let unit = store.networkUnit
        return HistoryGraph(history: history, color: color, floor: 10_000, title: title) { peak in
            "\(rate.map { Format.rate($0, unit: unit) } ?? "–") · peak \(Format.rate(peak, unit: unit))"
        }
    }

    private func speed(_ rate: Double?) -> String { rate.map { Format.rate($0) } ?? "–" }

    private func degrees(_ value: Double?) -> String { value.map(Format.degrees) ?? "–" }

    private func diskSize(_ bytes: UInt64?) -> String { bytes.map(Format.diskBytes) ?? "–" }

    private var heatStats: [(String, String)] {
        var stats = [("Average", degrees(store.temperature?.average)), ("Hottest", degrees(store.temperature?.hottest))]
        if let watts = heat?.watts { stats.append(("Power", String(format: "%.1f W", watts))) }
        if let fans = heat?.fans, !fans.isEmpty {
            let speed = fans.reduce(0, +) / Double(fans.count)
            stats.append((fans.count == 1 ? "Fan" : "Fans", speed < 1 ? "Off" : "\(Int(speed.rounded())) rpm"))
        }
        return stats
    }

    private var memoryStats: [(String, String)] {
        let memory = store.memory
        let format = { (bytes: UInt64?) in bytes.map(Format.bytes) ?? "–" }
        return [("App", format(memory?.app)), ("Wired", format(memory?.wired)),
                ("Compressed", format(memory?.compressed)), ("Swap", format(memory?.swapUsed))]
    }

    private var cpuStats: [(String, String)] {
        var load = 0.0
        let hasLoad = getloadavg(&load, 1) == 1
        return [("User", store.cpu.map { Format.percent($0.user) } ?? "–"),
                ("System", store.cpu.map { Format.percent($0.system) } ?? "–"),
                ("Load (1 min)", hasLoad ? String(format: "%.2f", load) : "–"),
                ("Cores", "\(ProcessInfo.processInfo.activeProcessorCount)")]
    }
}
