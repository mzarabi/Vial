import Foundation

/// What one app is sending and receiving, in bytes per second.
nonisolated struct AppTraffic: Sendable, Equatable, Identifiable {
    var id: String
    var name: String
    /// Nil until there's a second reading to compare with.
    var rate: NetworkRate?
}

/// Per-app network use, from `nettop`, which needs no admin rights. It's only run while the
/// popover is open. It reports byte totals per process, so rates come from two readings.
nonisolated struct TrafficReader {
    private var previous: (counters: [Int32: NetworkCounters], time: ContinuousClock.Instant)?

    /// The apps in `nettop`'s output, with their rates since the last call.
    mutating func update(_ output: String, processes: [ProcessReader.Line]) -> [AppTraffic] {
        let counters = Self.parse(output)
        let now = ContinuousClock.now
        defer { previous = (counters, now) }
        let elapsed = previous.map { now - $0.time }
        let seconds = elapsed.map { Double($0.components.seconds) + Double($0.components.attoseconds) / 1e18 }
        return Self.group(from: previous?.counters, to: counters, seconds: seconds ?? 0, processes: processes)
    }

    /// Lines look like "Safari.812,1024,2048,". The name can hold dots and is cut short, so
    /// only the pid after the last dot is kept.
    static func parse(_ output: String) -> [Int32: NetworkCounters] {
        var counters: [Int32: NetworkCounters] = [:]
        for line in output.split(separator: "\n") {
            let fields = line.split(separator: ",")
            guard fields.count == 3, let dot = fields[0].lastIndex(of: "."), let pid = Int32(fields[0][fields[0].index(after: dot)...]),
                  let received = UInt64(fields[1]), let sent = UInt64(fields[2]) else { continue }
            counters[pid] = NetworkCounters(received: received, sent: sent)
        }
        return counters
    }

    /// Sums processes into their app. A total drops when a connection closes, which counts as
    /// no traffic.
    static func group(from old: [Int32: NetworkCounters]?, to new: [Int32: NetworkCounters], seconds: Double,
                      processes: [ProcessReader.Line]) -> [AppTraffic] {
        let measured = old != nil && seconds > 0
        let paths = Dictionary(processes.map { ($0.pid, $0.path) }) { first, _ in first }
        var apps: [String: AppTraffic] = [:]
        for (pid, counters) in new {
            guard let path = paths[pid] else { continue }
            let (id, name, _) = ProcessReader.identity(of: path)
            var app = apps[id] ?? AppTraffic(id: id, name: name, rate: measured ? NetworkRate(down: 0, up: 0) : nil)
            if measured, let last = old?[pid] {
                app.rate?.down += Double(counters.received - min(last.received, counters.received)) / seconds
                app.rate?.up += Double(counters.sent - min(last.sent, counters.sent)) / seconds
            }
            apps[id] = app
        }
        // Busiest first; the idle ones keep a steady order.
        return apps.values.sorted {
            let (a, b) = ($0.rate.map { $0.down + $0.up } ?? 0, $1.rate.map { $0.down + $0.up } ?? 0)
            return a == b ? ($0.name, $0.id) < ($1.name, $1.id) : a > b
        }
    }

    static func run() async -> String? {
        // -n skips name lookups, which otherwise take seconds. Loopback is left out.
        await ProcessReader.output(of: "/usr/bin/nettop", ["-P", "-x", "-n", "-L", "1", "-t", "external", "-J", "bytes_in,bytes_out"])
    }
}
