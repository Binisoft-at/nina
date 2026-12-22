import Foundation
import Testing
@testable import NinaCore

@Suite("Perf wave")
struct PerfWaveTests {
    @Test func aWaveWritesOneLine() {
        var wave = PerfWave()
        #expect(wave.line == nil)
        wave.note("save")
        wave.note("remote") // the first cause counts
        wave.add("refresh", nanoseconds: 60_000_000, onMain: true)
        wave.add("todaySnapshot", nanoseconds: 21_400_000, onMain: true, outermost: false)
        wave.add("refresh", nanoseconds: 50_000_000, onMain: true)
        wave.add("refresh", nanoseconds: 52_000_000, onMain: true)
        wave.add("library", nanoseconds: 310_000_000, onMain: false)
        wave.countFetch(80)
        wave.countFetch()
        wave.countFetch(3)
        #expect(wave.fetches == 84)
        #expect(wave.line == "save → 3× refresh 162 ms, todaySnapshot 21 ms, library 310 ms · 84 fetches · 162 ms main, 310 ms background")
    }

    @Test func withoutACauseOrFetches() {
        var wave = PerfWave()
        wave.note("")
        wave.add("coachContext", nanoseconds: 4_600_000, onMain: true)
        #expect(wave.line == "wave → coachContext 5 ms · 5 ms main")
        #expect(PerfWave.ms(0) == "0 ms")
    }
}
