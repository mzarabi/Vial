import Foundation

/// A part of the Mac with temperature sensors. The sensor names aren't documented, so only
/// well-established ones are listed.
nonisolated enum HeatPart: CaseIterable, Sendable {
    case performanceCores, efficiencyCores, graphics, storage, battery

    var title: String {
        switch self {
        case .performanceCores: "Performance cores"
        case .efficiencyCores: "Efficiency cores"
        case .graphics: "Graphics"
        case .storage: "Storage"
        case .battery: "Battery"
        }
    }

    private var prefix: String {
        switch self {
        case .performanceCores: "Tp"
        case .efficiencyCores: "Te"
        case .graphics: "Tg"
        case .storage: "TH0"
        case .battery: "TB"
        }
    }

    static func of(key: String) -> HeatPart? {
        allCases.first { key.hasPrefix($0.prefix) }
    }
}

/// Where the heat is, and what's being done about it. A part, the power figure or the fans are
/// missing when this Mac doesn't report them.
nonisolated struct Heat: Sendable, Equatable {
    struct Reading: Sendable, Equatable, Identifiable {
        var part: HeatPart
        var temperature: Temperature
        var id: HeatPart { part }
    }

    var parts: [Reading] = []
    /// What the whole Mac is drawing.
    var watts: Double?
    /// Revolutions per minute, one per fan; 0 is a stopped fan.
    var fans: [Double] = []
}

/// Reads the SMC for the Temperature page, only while it's open. See `TemperatureReader` for
/// the reading behind the menu bar and the overview.
actor HeatReader {
    static let shared = HeatReader()

    private static let powerKey = "PSTR"
    private static let fanKeys = ["F0Ac", "F1Ac"]

    private var keys: [String: SMCKeyInfo]?

    func read() -> Heat {
        let keys = keys ?? Self.discover()
        self.keys = keys
        var readings: [HeatPart: [Double]] = [:]
        for (name, info) in keys {
            guard let part = HeatPart.of(key: name), let value = Self.value(of: info) else { continue }
            readings[part, default: []].append(value)
        }
        return Heat(
            parts: HeatPart.allCases.compactMap { part in
                Temperature.summarize(readings[part] ?? []).map { Heat.Reading(part: part, temperature: $0) }
            },
            watts: keys[Self.powerKey].flatMap(Self.value),
            fans: Self.fanKeys.compactMap { keys[$0].flatMap(Self.value) }
        )
    }

    /// Walks every SMC key once and keeps the ones the page shows.
    private static func discover() -> [String: SMCKeyInfo] {
        guard smc_open() else { return [:] }
        var found: [String: SMCKeyInfo] = [:]
        for index in 0..<smc_key_count() {
            let key = smc_key_at(index)
            let name = TemperatureReader.name(of: key)
            guard HeatPart.of(key: name) != nil || name == powerKey || fanKeys.contains(name) else { continue }
            var info = SMCKeyInfo()
            guard smc_key_info(key, &info), info.type == TemperatureReader.floatType, info.size == 4 else { continue }
            found[name] = info
        }
        return found
    }

    private static func value(of info: SMCKeyInfo) -> Double? {
        TemperatureReader.value(of: info)
    }
}
