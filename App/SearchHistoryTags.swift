#if os(iOS)
import SwiftUI
import TVCore

/// Variable-width search history capsules. Search and remove are separate buttons,
/// so deleting a term never submits a query. Both have a 44 pt touch target.
struct SearchHistoryTags: View {
    let queries: [String]
    let search: (String) -> Void
    let remove: (String) -> Void

    var body: some View {
        SearchTagFlow(spacing: 8) {
            ForEach(Array(queries.enumerated()), id: \.element) { index, query in
                HStack(spacing: 0) {
                    Button { search(query) } label: {
                        Text(query)
                            .font(.subheadline)
                            .lineLimit(1)
                            .padding(.leading, 14)
                            .padding(.trailing, 4)
                            .frame(minWidth: 44, minHeight: 44)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(Text(verbatim: query))
                    .accessibilityIdentifier("search.history.query.\(index)")
                    Button { remove(query) } label: {
                        Image(systemName: "xmark")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.secondary)
                            .frame(width: 44, height: 44)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(L10n.text("Remove") + ": " + query)
                    .accessibilityIdentifier("search.history.remove.\(index)")
                }
                .glassSurface(.regular, in: Capsule())
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityIdentifier("search.history.tags")
    }
}

/// A width-aware flow layout: wraps rather than horizontally scrolling on iPad.
/// Layout uses the same measurement for sizing and placement, including long terms,
/// Dynamic Type, narrow split-screen columns and empty history.
private struct SearchTagFlow: SwiftUI.Layout {
    let spacing: CGFloat

    private func arrange(width: CGFloat, subviews: SwiftUI.LayoutSubviews)
        -> (size: CGSize, items: [(point: CGPoint, size: CGSize)]) {
        var x: CGFloat = 0, y: CGFloat = 0, rowHeight: CGFloat = 0, used: CGFloat = 0
        var items: [(point: CGPoint, size: CGSize)] = []
        let limit = max(0, width)
        for subview in subviews {
            let ideal = subview.sizeThatFits(.unspecified)
            let proposed = min(ideal.width, limit)
            let measured = subview.sizeThatFits(ProposedViewSize(width: proposed, height: nil))
            let size = CGSize(width: min(measured.width, limit), height: measured.height)

            if x > 0, x + size.width > limit {
                x = 0
                y += rowHeight + spacing
                rowHeight = 0
            }

            items.append((CGPoint(x: x, y: y), size))
            used = max(used, x + size.width)
            x += size.width + spacing
            rowHeight = max(rowHeight, size.height)
        }
        return (CGSize(width: used, height: y + rowHeight), items)
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: SwiftUI.LayoutSubviews, cache: inout ()) -> CGSize {
        let width = proposal.width ?? .infinity
        return arrange(width: width, subviews: subviews).size
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: SwiftUI.LayoutSubviews, cache: inout ()) {
        let result = arrange(width: bounds.width, subviews: subviews)
        for (subview, item) in zip(subviews, result.items) {
            subview.place(at: CGPoint(x: bounds.minX + item.point.x, y: bounds.minY + item.point.y),
                          anchor: .topLeading,
                          proposal: ProposedViewSize(width: item.size.width, height: item.size.height))
        }
    }
}
#endif
