import SwiftUI
import TVCore

/// Retained signatures for imported routes and source compatibility. The custom
/// player cannot open user profiles, recommendations or personal watch histories.
struct AudienceProfileView: View {
    let id: String
    let person: Audience.Person
    var body: some View { EmptyView() }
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
