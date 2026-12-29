import SwiftUI
import TVCore

/// Compatibility destination for old internal routes. The custom player does not load audience lists.
struct AudienceView: View {
    let item: TMDBCatalog.Item
    var body: some View { EmptyView() }
}

/// Legacy layout placeholder. Only comment-author avatars are allowed.
struct AudienceFan: View {
    let people: [Audience.Person]
    let face: CGFloat
    var body: some View { EmptyView() }
}
