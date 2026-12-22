import Foundation
import NinaCore

/// The body weight the last refresh worked out from the typed and Apple Health weigh-ins, for the
/// first frame of the next launch: the g/kg targets show right away without building the whole
/// weight signal before Nina appears, and the first refresh corrects them moments later. Kept on
/// this device only (`DeviceOnlyFile`: never in iCloud, out of device backups – it may come from
/// Apple Health). Not for the demo or the tour's practice page, which work it out as before.
@MainActor
enum LaunchBodyWeight {
    private static let file = DeviceOnlyFile<Double>(name: "launch-body-weight.json")
    /// What the file holds (read once), so a refresh writes only a changed value.
    private static var stored: Double?? = nil

    /// The body weight kept by the last refresh; nil before the first one.
    static func read() -> Double? {
        if let stored { return stored }
        let value = file.read()
        stored = .some(value)
        return value
    }

    /// Keeps `kilograms` (nil removes it: no weigh-ins any more) for the next launch.
    static func keep(_ kilograms: Double?) {
        let rounded = kilograms.map { ($0 * 100).rounded() / 100 }
        guard read() != rounded else { return }
        stored = .some(rounded)
        file.write(rounded)
    }
}
