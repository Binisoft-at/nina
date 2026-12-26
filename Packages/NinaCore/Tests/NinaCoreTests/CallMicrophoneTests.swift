import Foundation
import Testing
@testable import NinaCore

/// When the check-in may switch the microphone on: a tap only with a real format at the hardware's
/// own rate (0 Hz, no channels or a stale rate would stop the app), and the engine only while Nina
/// is the active app – a moment's wait after a notification or a system question, then the keyboard.
@Suite("Check-in microphone")
struct CallMicrophoneTests {
    typealias Format = CallMicrophone.Format

    @Test("A real format at the hardware's rate can take the tap")
    func realFormat() {
        #expect(CallMicrophone.canTap(Format(sampleRate: 48_000, channels: 1), hardware: Format(sampleRate: 48_000, channels: 1)))
        // The input node may give fewer channels than the hardware has: only the rate must match.
        #expect(CallMicrophone.canTap(Format(sampleRate: 24_000, channels: 1), hardware: Format(sampleRate: 24_000, channels: 2)))
    }

    @Test("No microphone, or the background: 0 Hz or no channels is never tapped")
    func noFormat() {
        let hardware = Format(sampleRate: 48_000, channels: 1)
        #expect(!CallMicrophone.canTap(Format(sampleRate: 0, channels: 0), hardware: hardware))
        #expect(!CallMicrophone.canTap(Format(sampleRate: 0, channels: 1), hardware: hardware))
        #expect(!CallMicrophone.canTap(Format(sampleRate: 48_000, channels: 0), hardware: hardware))
        #expect(!CallMicrophone.canTap(Format(sampleRate: 48_000, channels: 1), hardware: Format(sampleRate: 0, channels: 0)))
        #expect(!CallMicrophone.canTap(Format(sampleRate: .nan, channels: 1), hardware: hardware))
        #expect(!CallMicrophone.canTap(Format(sampleRate: .infinity, channels: 1), hardware: hardware))
    }

    @Test("A rate the hardware no longer has (AirPods in or out) is never tapped")
    func staleRate() {
        #expect(!CallMicrophone.canTap(Format(sampleRate: 48_000, channels: 1), hardware: Format(sampleRate: 16_000, channels: 1)))
        #expect(!CallMicrophone.canTap(Format(sampleRate: 16_000, channels: 1), hardware: Format(sampleRate: 48_000, channels: 1)))
    }

    @Test("Active: listen at once")
    func active() {
        #expect(CallMicrophone.step(.active, waited: 0) == .listen)
        #expect(CallMicrophone.step(.active, waited: 60) == .listen)
    }

    @Test("Not active yet: wait a moment, then the keyboard")
    func notActive() {
        for state in [CallMicrophone.AppState.inactive, .background] {
            #expect(CallMicrophone.step(state, waited: 0) == .wait)
            #expect(CallMicrophone.step(state, waited: CallMicrophone.activeWait - CallMicrophone.checkEvery) == .wait)
            #expect(CallMicrophone.step(state, waited: CallMicrophone.activeWait) == .keyboard)
            #expect(CallMicrophone.step(state, waited: 30) == .keyboard)
        }
    }

    @Test("The wait is short and looks often")
    func waitTimes() {
        #expect(CallMicrophone.activeWait > 0 && CallMicrophone.activeWait <= 5)
        #expect(CallMicrophone.checkEvery > 0 && CallMicrophone.checkEvery < CallMicrophone.activeWait)
    }
}
