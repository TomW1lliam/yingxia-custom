import SwiftUI
import TVCore

/// Retained signatures for imported routes and source compatibility. The custom
/// player cannot open user profiles, recommendations or personal watch histories.
struct AudienceProfileView: View {
    let id: String
    let person: Audience.Person
    var body: some View { EmptyView() }

    // Shared layout constants are still used by the retained reading/listening rows.
    // They do not make this compatibility-only profile view accessible again.
    enum Metrics {
        #if os(tvOS)
        static let gutter: CGFloat = 80, maxWidth: CGFloat = 1400, top: CGFloat = 30, gap: CGFloat = 50, heading: CGFloat = 34
        static let tile: CGFloat = 280, poster: CGFloat = 200, posterGap: CGFloat = 40, recommendation: CGFloat = 620
        #else
        static let gutter: CGFloat = 20, maxWidth: CGFloat = 720, top: CGFloat = 16, gap: CGFloat = 28, heading: CGFloat = 20
        static let tile: CGFloat = 150, poster: CGFloat = 104, posterGap: CGFloat = 14, recommendation: CGFloat = 300
        #endif
    }
}

struct AudienceHistoryView: View {
    let id: String
    let name: String
    let avatar: URL?
    var body: some View { EmptyView() }
}

struct AudienceRecommendationsView: View {
    let id: String
    let name: String
    let avatar: URL?
    let mine: Bool
    var body: some View { EmptyView() }
}

struct ProfileWatchedTile: View {
    let entry: Audience.Profile.Watched
    let width: CGFloat
    var fillsColumn = false
    var body: some View { EmptyView() }
}

struct ProfileRecommendationCard: View {
    let recommendation: Audience.Recommendation
    let mine: Bool
    var width: CGFloat?
    var onRemove: (String) -> Void = { _ in }
    var onEdited: () -> Void = {}
    var body: some View { EmptyView() }
}
