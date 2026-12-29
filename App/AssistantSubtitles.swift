import Foundation
import SwiftUI
import TVCore

/// Device-only subtitle translation; the type name is retained for call-site compatibility.
@MainActor enum AssistantSubtitles {
    static var isAvailable: Bool { SubtitleTranslationEngine.current != nil }

    /// Only Apple's local translator is used. The legacy closure argument is never called.
    static func translator(title: String?, cues: @escaping (Int64, Int64) -> [SubtitleDocument.Cue],
                           connect: (() async throws -> LiveSubtitleTranslator.Connection)? = nil) -> LiveSubtitleTranslator? {
        guard let device = SubtitleTranslation.translator else { return nil }
        SubtitleTranslationSetup.askAgain()
        return LiveSubtitleTranslator(target: target, title: title, cues: cues, device: device)
    }

    /// The viewer's choice for a slot, kept for the next video: a series watched translated stays translated.
    static func isOn(_ slot: SubtitleStyle.Slot) -> Bool { UserDefaults.standard.bool(forKey: key(slot)) }
    static func set(_ on: Bool, for slot: SubtitleStyle.Slot) { UserDefaults.standard.set(on, forKey: key(slot)) }
    private static func key(_ slot: SubtitleStyle.Slot) -> String { slot == .secondary ? "player.aiTranslatesSecondary" : "player.aiTranslates" }

    /// Into the language the app is shown in.
    static var target: String { L10n.resolvedLanguage() }
    /// That language's own name: “한국어”, “中文（简体）”.
    static var languageName: String { Locale(identifier: target).localizedString(forIdentifier: target) ?? target }

    /// Compatibility stub for unused legacy callers; never creates a remote connection.
    nonisolated static func connect() async throws -> LiveSubtitleTranslator.Connection {
        throw AgentFailure(.notSignedIn, L10n.text("Only on-device translation is available."))
    }

    /// The line under the menu's toggle: what the translation is doing, when there is something to say.
    static func status(_ state: LiveSubtitleTranslator.State?) -> String? {
        switch state {
        case .translating: L10n.text("Translating…")
        case .sameLanguage: L10n.text("These subtitles are already in %@.", languageName)
        case .failed(let message): message
        case .ready, nil: nil
        }
    }
}

extension SubtitleTranslationEngine: Identifiable {
    public var id: String { rawValue }
    var title: String { L10n.text("On-Device") }

    static let key = "subtitles.translationEngine"
    /// Apple's Translation runs here (`SubtitleTranslationSetup`).
    static var onDeviceAvailable: Bool { SubtitleTranslation.translator != nil }
    @MainActor static var assistantAvailable: Bool { false }

    /// The viewer's choice, if any.
    static var chosen: Self? { .onDevice }

    /// The engine that translates now; nil when neither runs here.
    @MainActor static var current: Self? {
        onDeviceAvailable ? .onDevice : nil
    }

    @MainActor static func choose(_ engine: Self) { UserDefaults.standard.set(Self.onDevice.rawValue, forKey: key) }

    /// The player menu's toggle for this engine.
    var toggleTitle: String { L10n.text("Translate on Device") }

    static var note: String {
        L10n.text("How subtitles are translated from the player's Subtitles menu. On-Device uses Apple's translation on this device: free, nothing is sent anywhere, and each language downloads once, the first time it's needed.")
    }
}

#if !os(tvOS)
/// Settings › Playback › Translation Engine (local only).
struct SubtitleTranslationEnginePicker: View {
    /// The note under the title, as on the Mac; iPhone and iPad show `footer` under the group instead.
    var showsNote = true
    @StoredSetting(SubtitleTranslationEngine.key) private var chosen = ""

    var body: some View {
        if SubtitleTranslationEngine.onDeviceAvailable {
            Picker(selection: Binding(get: { selection }, set: { chosen = $0.rawValue })) {
                Text(SubtitleTranslationEngine.onDevice.title).tag(SubtitleTranslationEngine.onDevice)
            } label: {
                FormLabel(symbol: "translate", tint: .orange, title: L10n.text("Translation Engine"), subtitle: showsNote ? note : nil)
            }
            .accessibilityIdentifier("settings.translationEngine")
        }
    }

    private var selection: SubtitleTranslationEngine {
        .onDevice
    }

    private var note: String { Self.footer(chosen: chosen) }

    /// Explains the local translation option.
    @MainActor static func footer(chosen: String) -> String {
        SubtitleTranslationEngine.note
    }
}

/// Local translation settings group.
struct SubtitleTranslationEngineGroup<Content: View>: View {
    @StoredSetting(SubtitleTranslationEngine.key) private var chosen = ""
    @ViewBuilder var content: Content
    var body: some View {
        SettingsGroup(footer: SubtitleTranslationEnginePicker.footer(chosen: chosen)) { content }
    }
}
#endif
