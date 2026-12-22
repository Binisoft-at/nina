import WatchKit

/// The watch's small haptic language (round 7): a log or a tick feels like success, water rises,
/// Undo steps back, a goal reached gets a double success – and nothing for going over budget (the
/// ring's over lap says enough).
enum WatchHaptics {
    enum Kind {
        /// Logged food, a check ticked, a weigh-in saved.
        case success
        /// A small change: a check opened again, deleted, back to the schedule.
        case click
        /// A glass of water.
        case water
        /// Undo.
        case undo
        /// A goal reached (protein, fiber, water) or the last check of the day: success twice.
        case goal
    }

    static func play(_ kind: Kind) {
        let device = WKInterfaceDevice.current()
        switch kind {
        case .success: device.play(.success)
        case .click: device.play(.click)
        case .water: device.play(.directionUp)
        case .undo: device.play(.retry)
        case .goal:
            device.play(.success)
            Task { @MainActor in
                try? await Task.sleep(for: .milliseconds(150))
                WKInterfaceDevice.current().play(.success)
            }
        }
    }
}
