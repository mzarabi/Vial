/// A metric's recent values with the time each was taken, so a graph can say how long a
/// stretch it shows.
nonisolated struct History: Sendable {
    private var values: RingBuffer<Double>
    private var times: RingBuffer<Double>

    init(capacity: Int) {
        values = RingBuffer(capacity: capacity)
        times = RingBuffer(capacity: capacity)
    }

    var count: Int { values.count }
    var isEmpty: Bool { values.isEmpty }
    var last: Double? { values.last }

    mutating func append(_ value: Double, at time: Double) {
        values.append(value)
        times.append(time)
    }

    /// The newest `n` values, oldest first.
    func suffix(_ n: Int) -> [Double] {
        values.suffix(n)
    }

    /// The newest run of values with no pause longer than `maxGap` seconds between two of
    /// them, and how many seconds it covers.
    func unbroken(maxGap: Double = 10) -> (values: [Double], span: Double) {
        let times = times.suffix(count)
        var start = max(times.count - 1, 0)
        while start > 0, times[start] - times[start - 1] <= maxGap { start -= 1 }
        let span = times.last.map { $0 - times[start] } ?? 0
        return (values.suffix(times.count - start), span)
    }

    /// Seconds between the oldest and newest of the newest `n` values.
    func span(last n: Int) -> Double {
        let recent = times.suffix(n)
        guard let first = recent.first, let last = recent.last else { return 0 }
        return last - first
    }
}
