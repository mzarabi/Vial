import Testing
@testable import Vial

struct TrafficReaderTests {
    @Test func readsThePidAfterTheLastDot() {
        let output = ",bytes_in,bytes_out,\ncom.apple.Web.812,1024,2048,\nT3 Code (Beta) .33591,5,6,\ngarbage\n"
        let counters = TrafficReader.parse(output)
        #expect(counters == [812: NetworkCounters(received: 1024, sent: 2048), 33591: NetworkCounters(received: 5, sent: 6)])
    }

    @Test func sumsHelpersAndIgnoresDroppedTotals() {
        let processes = [
            ProcessReader.Line(pid: 1, cpu: 0, rss: 0, path: "/Applications/A.app/Contents/MacOS/A"),
            ProcessReader.Line(pid: 2, cpu: 0, rss: 0, path: "/Applications/A.app/Contents/MacOS/Helper"),
            ProcessReader.Line(pid: 3, cpu: 0, rss: 0, path: "/usr/sbin/b"),
        ]
        let old = [Int32(1): NetworkCounters(received: 100, sent: 100), 2: NetworkCounters(received: 0, sent: 0),
                   3: NetworkCounters(received: 500, sent: 500)]
        let new = [Int32(1): NetworkCounters(received: 300, sent: 100), 2: NetworkCounters(received: 200, sent: 40),
                   3: NetworkCounters(received: 10, sent: 10)]
        let apps = TrafficReader.group(from: old, to: new, seconds: 2, processes: processes)
        #expect(apps.map(\.name) == ["A", "b"])
        #expect(apps[0].rate == NetworkRate(down: 200, up: 20))
        #expect(apps[1].rate == NetworkRate(down: 0, up: 0))
    }

    @Test func liveReadFindsTraffic() async throws {
        let output = await TrafficReader.run()
        let lines = await ProcessReader.lines()
        var reader = TrafficReader()
        let first = reader.update(try #require(output), processes: try #require(lines))
        #expect(!first.isEmpty)
        #expect(first.allSatisfy { $0.rate == nil })
    }

    @Test func historyStopsAtAPause() {
        var history = History(capacity: 10)
        #expect(history.unbroken().values.isEmpty)
        for (value, time) in [(1.0, 0.0), (2, 1), (3, 100), (4, 102)] { history.append(value, at: time) }
        #expect(history.unbroken().values == [3, 4])
        #expect(history.unbroken().span == 2)
    }
}
