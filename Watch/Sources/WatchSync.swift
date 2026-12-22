import SwiftUI
import BinisoftKit
import NinaCore

// iCloud on the wrist, said honestly (round 7): the watch syncs on its own through iCloud (the
// iPhone's link only carries the face's numbers), so it says when it can't – a small crossed-out
// cloud on Today – and when it last synced, at the bottom of the Coach page (the Log page may show
// the same line). It never forces an upload; it only reports what iCloud reported.

/// A crossed-out cloud on Today while iCloud sync isn't working here (an error, no account).
struct WatchSyncNotice: View {
    let sync: SyncMonitor?

    private var isBroken: Bool {
        guard let state = sync?.state, state.mode.isSynced else { return false }
        return state.lastError != nil || state.account == .noAccount || state.account == .restricted
    }

    var body: some View {
        if isBroken {
            Image(systemName: "icloud.slash")
                .font(.caption2.weight(.semibold))
                .foregroundStyle(ForestStyle.secondary)
                .accessibilityLabel("Not synced with iCloud – your logs are safe on this watch")
        }
    }
}

/// "Synced with iCloud 5 min ago", "Not synced with iCloud yet", or what's wrong ("Off – sign in
/// to iCloud"): one quiet line. Nothing without iCloud (demo, this watch only).
struct WatchSyncLine: View {
    @Environment(WatchModel.self) private var model

    var body: some View {
        if let sync = model.sync, sync.state.mode.isSynced {
            Text(text(sync.state))
                .font(.caption2)
                .foregroundStyle(ForestStyle.secondary)
                .multilineTextAlignment(.center)
                .lineLimit(2)
                .frame(maxWidth: .infinity)
        }
    }

    private func text(_ state: SyncState) -> String {
        if state.lastError != nil || state.account == .noAccount || state.account == .restricted {
            return state.summary { $0.formatted(.relative(presentation: .named)) }
        }
        if state.isSyncing { return "Syncing with iCloud…" }
        guard let last = state.lastSync else { return "Not synced with iCloud yet" }
        return "Synced with iCloud \(last.formatted(.relative(presentation: .named)))"
    }
}

/// The first launch with iCloud, before anything arrived: the diary is on its way.
struct WatchFirstSyncView: View {
    var body: some View {
        VStack(spacing: NinaSpace.s) {
            ProgressView()
                .tint(ForestStyle.brand)
            Text("Getting your diary from iCloud…")
                .font(.footnote)
                .foregroundStyle(ForestStyle.secondary)
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .accessibilityElement(children: .combine)
    }
}
