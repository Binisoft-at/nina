import Foundation
import Testing
@testable import NinaCore

/// The AI Package's timeline (round 6): which step is current, and the header's note.
@Suite("AI package steps")
struct AIPackageStepsTests {
    static let added = Date(timeIntervalSince1970: 1_900_000_000)

    static func photo(sent: Date? = nil) -> AIPackageItem {
        AIPackageItem(kind: .label, note: "Made-up yoghurt label", added: added, hasPhoto: true, bytes: 300_000, sent: sent)
    }

    static func note(sent: Date? = nil) -> AIPackageItem {
        AIPackageItem(kind: .meal, note: "Every day: 50 g oats", added: added, hasPhoto: false, sent: sent)
    }

    @Test func emptyStartsAtStepOne() {
        #expect(AIPackage.currentStep(items: []) == 0)
        #expect(AIPackage.stepNote(items: []) == nil)
    }

    @Test func somethingInThePackageMovesOnToDownload() {
        let items = [Self.photo(), Self.photo(), Self.note()]
        #expect(AIPackage.currentStep(items: items) == 1)
        #expect(AIPackage.stepNote(items: items) == "2 photos and 1 note ready")
        #expect(AIPackage.stepNote(items: [Self.note()]) == "1 note ready")
    }

    @Test func allSentMovesOnToTheAnswer() {
        let sent = Self.added.addingTimeInterval(600)
        let items = [Self.photo(sent: sent), Self.note(sent: sent)]
        #expect(AIPackage.currentStep(items: items) == 2)
        #expect(AIPackage.stepNote(items: items) == "Sent – now the answer")
    }

    /// A photo added after sending: download again.
    @Test func aNewPhotoAfterSendingGoesBackToDownload() {
        let sent = Self.added.addingTimeInterval(600)
        #expect(AIPackage.currentStep(items: [Self.photo(sent: sent), Self.photo()]) == 1)
    }
}
