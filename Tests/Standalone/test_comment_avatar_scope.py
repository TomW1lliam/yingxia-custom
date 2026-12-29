"""Regression checks for the iPad player's read-only film comments."""
import re
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]


def source(name):
    return (ROOT / "App" / name).read_text()


class CommentAvatarScope(unittest.TestCase):
    def test_comment_authors_are_visible_and_read_only(self):
        avatars = source("AudienceViews.swift")
        self.assertIn("struct CommentAuthorAvatar: View", avatars)
        self.assertIn(".allowsHitTesting(false)", avatars)
        self.assertEqual(source("DiscoverTitleNotes.swift").count("CommentAuthorAvatar(person: note.person"), 1)
        self.assertEqual(source("DiscoverCommented.swift").count("CommentAuthorAvatar(person: note.person"), 1)
        self.assertIn("RouteLink { DiscoverDetailView(item: title.item) }", source("DiscoverCommented.swift"))

    def test_viewership_surfaces_are_empty(self):
        views = source("AudienceViews.swift")
        for name in ("AudienceAvatar", "AudienceStack", "AudienceCoverBadge", "AudienceRow", "AudiencePersonCell"):
            body = views.split(f"struct {name}: View", 1)[1].split("\n}", 1)[0]
            self.assertIn("var body: some View { EmptyView() }", body, name)
        self.assertIn("var audienceLineupsVisible: Bool { false }", views)
        self.assertIn("var audienceTitlePageVisible: Bool { false }", views)
        self.assertIn("var body: some View { EmptyView() }", source("AudienceView.swift"))
        self.assertNotRegex(source("WatchAudience.swift"), r"Audience\.(summaries|reportWatched)\(")

    def test_discover_has_no_viewership_routes_or_badges(self):
        discover = source("DiscoverView.swift")
        detail = source("DiscoverDetailView.swift")
        for token in ("AudienceStack(", "AudienceView(", "AudienceCoverBadge(", "AudienceReader(", "DoubanAudienceBadge(item:"):
            self.assertNotIn(token, discover)
        self.assertNotIn("AudienceRow(", detail)
        profile = source("AudienceProfileView.swift")
        self.assertEqual(profile.count("var body: some View { EmptyView() }"), 5)

    def test_film_community_lists_remain_read_only(self):
        self.assertIn("Audience.popular(", source("DiscoverView.swift"))
        self.assertIn("Audience.commented(", source("DiscoverView.swift"))
        notes = source("DiscoverTitleNotes.swift")
        self.assertIn("Audience.notes(", notes)
        for file in (notes, source("DiscoverCommented.swift")):
            self.assertNotIn("AudienceProfileView(", file)
            self.assertNotIn("Audience.deleteNote(", file)


if __name__ == "__main__":
    unittest.main()
