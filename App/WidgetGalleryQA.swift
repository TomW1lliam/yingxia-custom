#if DEBUG && (os(iOS) || os(macOS))
import TVCore

/// The custom player has no widget gallery or widget deep-link QA.
@MainActor enum WidgetGalleryQA {
    static func runIfAsked() async -> Bool { false }
    static func openLinkIfAsked(_ store: Store) async {}
}
#endif
