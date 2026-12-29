import SwiftUI
import TVCore

/// Only comment authors have avatars in the custom player. This view is never used for audience line-ups.
struct CommentAuthorAvatar: View {
    let person: Audience.Person
    let size: CGFloat

    var body: some View {
        AccountAvatar(name: person.shownName, url: person.avatar, size: size,
                      initialFont: .system(size: size * 0.42, weight: .semibold, design: .rounded),
                      foreground: .white, background: AudienceAvatar.gradient(person.shownName))
            .allowsHitTesting(false)
    }
}

/// Compatibility helper: legacy audience screens never render photos or membership rings.
struct AudienceAvatar: View {
    let person: Audience.Person
    let size: CGFloat
    var body: some View { EmptyView() }
    static func tierStyle(_ person: Audience.Person) -> AnyShapeStyle? { nil }
    static func gradient(_ name: String) -> LinearGradient {
        LinearGradient(colors: gradientColors(name), startPoint: .topLeading, endPoint: .bottomTrailing)
    }
    static func gradientColors(_ name: String) -> [Color] {
        let seed = name.unicodeScalars.reduce(UInt32(7)) { $0 &* 31 &+ $1.value }
        let hue = Double(seed % 360) / 360
        return [Color(hue: hue, saturation: 0.5, brightness: 0.95),
                Color(hue: (hue + 0.08).truncatingRemainder(dividingBy: 1), saturation: 0.75, brightness: 0.62)]
    }
}

/// Old saved preferences are ignored and cannot enable the audience UI.
enum AudienceFaces {
    static let key = "audience.showFaces"
    static let titlePageKey = "audience.showOnTitlePages"
}
@MainActor var audienceLineupsVisible: Bool { false }
@MainActor var audienceTitlePageVisible: Bool { false }

/// Keep source-compatible empty placeholders so every catalog/card layout continues to compile.
struct AudienceStack: View {
    let summary: Audience.Summary
    var size: CGFloat = 22
    var ring: Color = .white
    var shadow = false
    var body: some View { EmptyView() }
    static func moreText(_ count: Int) -> String { "" }
}
struct AudienceCoverBadge: View {
    let work: String
    var size: CGFloat = 22
    var body: some View { EmptyView() }
}
struct AudienceReader: View {
    let work: String
    let changed: (Audience.Summary?) -> Void
    var body: some View { Color.clear.onAppear { changed(nil) }.accessibilityHidden(true) }
}
struct AudienceRow: View {
    let item: TMDBCatalog.Item
    var body: some View { EmptyView() }
    static let size: CGFloat = 26, font: CGFloat = 13
    static func caption(_ summary: Audience.Summary) -> String { "" }
}
struct AudiencePersonCell: View {
    let person: Audience.Person
    let isShow: Bool
    var body: some View { EmptyView() }
}

#if os(tvOS)
/// Apple TV focus for a person on the Audience page and a recommendation card on a profile: a light glass plate
/// with a white rim behind the label, lifted. `.cardButton()`'s borderless style only lifts a label's poster, and a
/// person cell has none (its face and ring are drawn), so focus did not show at all. The plate sits `inset` outside
/// the label, so focusing it moves nothing around it.
struct AudienceTVFocusStyle: ButtonStyle {
    var corner: CGFloat = 30
    var inset: CGFloat = 16
    var scale: CGFloat = 1.08
    func makeBody(configuration: Configuration) -> some View { Plate(configuration: configuration, style: self) }
    private struct Plate: View {
        let configuration: ButtonStyleConfiguration
        let style: AudienceTVFocusStyle
        @Environment(\.isFocused) private var focused
        var body: some View {
            let shape = RoundedRectangle(cornerRadius: style.corner, style: .continuous)
            configuration.label
                .background {
                    ZStack {
                        if focused {
                            Color.clear.glassSurface(.regular.tint(.white.opacity(0.22)), in: shape)
                            shape.strokeBorder(.white.opacity(0.6), lineWidth: 2.5)
                        }
                    }
                    .padding(-style.inset)
                }
                .scaleEffect(configuration.isPressed ? 0.97 : focused ? style.scale : 1)
                .shadow(color: .black.opacity(focused ? 0.45 : 0), radius: 22, y: 12)
                .animation(.easeOut(duration: 0.18), value: focused)
        }
    }
}

/// The top of an Audience page or profile on the TV: the first thing on the page to take focus, lifting while it has it,
/// so the page opens at its top and Up from the rows below always scrolls back to it.
struct AudienceTopFocus: ViewModifier {
    var scale: CGFloat = 1.04
    @FocusState private var focused: Bool

    func body(content: Content) -> some View {
        content
            .focusable()
            .focused($focused)
            .scaleEffect(focused ? scale : 1)
            .shadow(color: .black.opacity(focused ? 0.45 : 0), radius: 24, y: 14)
            .animation(.easeOut(duration: 0.18), value: focused)
    }
}
#endif

/// The title's art, blurred and darkened, behind the whole Audience page. The darkening is strongest at the very
/// top, where the navigation bar's white title and back button sit: at the old 0.25 a light avatar washed them
/// out (#10461), so the top band now starts at 0.6 and eases back to the page's usual falloff.
struct AudienceBackdrop: View {
    let url: URL?
    var body: some View {
        ZStack {
            Color.black
            // No placeholder symbol: blurred over the whole page it was a grey square in the middle of the screen, over
            // the profile's points on Apple TV, until the picture came, and for good when there is none.
            PosterImage(url: url, symbol: nil)
                .scaleEffect(1.3)
                .blur(radius: 60, opaque: true)
                .opacity(0.85)
            LinearGradient(stops: [.init(color: .black.opacity(0.6), location: 0),
                                   .init(color: .black.opacity(0.35), location: 0.18),
                                   .init(color: .black.opacity(0.55), location: 0.55),
                                   .init(color: .black.opacity(0.85), location: 1)],
                           startPoint: .top, endPoint: .bottom)
        }
        .ignoresSafeArea()
        .accessibilityHidden(true)
    }
}
