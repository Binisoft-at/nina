import SwiftUI
import NinaCore
#if os(iOS)
import UIKit
#endif

// Build 85: Ask Nina's voice mode on screen (iPhone and iPad; `AskNinaVoice` does the work) – the
// strip above the field (what Nina does now, the microphone's level, Stop) and the chat's hooks:
// the screen appearing starts a waiting Talk to Nina, leaving it, the background or typing stops
// voice mode. On the Mac these are no-ops: Ask Nina there has no voice mode.

/// The chat screen's voice hooks (both platforms; the Mac does nothing).
struct AIChatVoiceHooks: ViewModifier {
    let ask: AskNina
    let fieldFocused: Bool

    @Environment(AppModel.self) private var app
    @Environment(\.scenePhase) private var scenePhase

    func body(content: Content) -> some View {
        #if os(iOS)
        content
            .onAppear { AskNinaVoice.current(app).appeared(ask: ask, app: app) }
            .onDisappear { AskNinaVoice.current(app).disappeared() }
            .onChange(of: fieldFocused) { _, focused in
                if focused { AskNinaVoice.current(app).typing() }
            }
            .onChange(of: scenePhase) { _, phase in
                if phase == .background { AskNinaVoice.current(app).leftApp() }
            }
        #else
        content
        #endif
    }

    /// Voice mode runs or is about to start (the field doesn't take the focus then).
    static func isTalking(_ app: AppModel) -> Bool {
        #if os(iOS)
        let voice = AskNinaVoice.current(app)
        return voice.isShown || voice.startsSoon
        #else
        return false
        #endif
    }

    /// A check-in's opening, shown as Nina's first message of `chat`.
    static func lead(_ app: AppModel, chat: AIChat) -> CallLine? {
        #if os(iOS)
        return AskNinaVoice.current(app).leadLine(for: chat)
        #else
        return nil
        #endif
    }
}

#if os(iOS)
/// Above the field while voice mode runs: what Nina does now ("Listening…", "Nina is
/// answering…"), her short lines ("Shall I add these?"), the microphone's level and Stop; a
/// microphone problem stays until ✕, with the Settings app where it helps.
struct AIVoiceStrip: View {
    @Environment(AppModel.self) private var app
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let voice = AskNinaVoice.current(app)
        if voice.isShown {
            HStack(spacing: NinaSpace.m) {
                indicator(voice)
                VStack(alignment: .leading, spacing: NinaSpace.xs) {
                    Text(voice.problem?.title ?? voice.status)
                        .font(NinaFont.rowDetail.weight(.semibold))
                    if let caption = voice.caption {
                        Text(caption)
                            .font(NinaFont.note)
                            .foregroundStyle(.secondary)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .accessibilityElement(children: .combine)
                if let problem = voice.problem {
                    if problem == .noMicrophone || problem == .noSpeechRecognition {
                        Button("Settings") {
                            if let url = URL(string: UIApplication.openSettingsURLString) { UIApplication.shared.open(url) }
                        }
                        .ninaLink()
                    }
                    Button {
                        voice.dismissProblem()
                    } label: {
                        Image(systemName: "xmark")
                            .frame(width: NinaSpace.hitTarget, height: NinaSpace.hitTarget)
                            .contentShape(.rect)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Dismiss")
                } else {
                    Button("Stop") { voice.stopTapped() }
                        .ninaLink()
                        .accessibilityLabel("Stop talking")
                }
            }
            .padding(.horizontal, NinaSpace.l)
            .padding(.vertical, NinaSpace.s)
            .ninaGlass(in: .rect(cornerRadius: NinaRadius.card, style: .continuous))
            .transition(.opacity)
        }
    }

    @ViewBuilder
    private func indicator(_ voice: AskNinaVoice) -> some View {
        if voice.flow.isListening {
            CallLevel(level: voice.level, reduceMotion: reduceMotion)
        } else {
            Image(systemName: voice.problem != nil ? "mic.slash" : (voice.flow.speaking != nil ? "waveform" : "ellipsis"))
                .font(NinaFont.row.weight(.semibold))
                .foregroundStyle(voice.problem != nil ? Color.secondary : NinaColor.accent)
                .symbolEffect(.variableColor.iterative, isActive: voice.flow.speaking != nil && !reduceMotion)
                .frame(width: 46, height: 32)
                .accessibilityHidden(true)
        }
    }
}
#endif
