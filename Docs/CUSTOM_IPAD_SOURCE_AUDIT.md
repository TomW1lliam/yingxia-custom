# iPad customization — source audit and implementation checkpoints

This is a pre-implementation audit of the public upstream code retained on `custom-ios`. The first build must establish a working baseline; these findings do not claim a validated fix for any particular third-party source.

## Multi-drive result routing

| File | Existing behavior | Required follow-up |
| --- | --- | --- |
| `Sources/TVCore/Catalog.swift` (`Video`, `Episode`, `CatalogClient.detail`) | The detail API decodes a list then returns `result.videos.first`. `Video` decodes `vod_play_from` / `vod_play_url` into episode groups; only numeric ordering and direct-media priority are applied. `vod_tag: folder` and CatPaw's `cate` object are recognized. | Preserve all legitimate share entries without globally changing the one-video contract used by normal detail, history and resume. Add a typed result for grouped shares, with explicit discrimination between an ordinary episode, nested folder, and share-resource list. Read only actual metadata; keep missing update times nil. |
| `App/SitesView.swift` (`CatalogDestination`, `SiteView`, `VideoDetailView.loadDetail`, `watchEpisodesContent`, `padPage`) | Existing action/folder/video routes and iPad adaptive watch layout. A detail result with no episodes can trigger the failure callback; an empty episode list otherwise shows an empty state. | Route recognized grouped share results before the no-episodes fallback; use existing folder and playback flows where appropriate. Don't auto-play a share before explicit choice. |
| `Sources/TVCore/DriveAccess.swift`, `CloudDriveAccounts.swift`, `App/CloudDriveView.swift` | Provider identity and source-specific credential grants already exist. The Yingxia account is modeled alongside drives but is not a drive. | Keep cloud authorization, preserve existing user consent, exclude Yingxia account from provider grouping; never embed account credentials. |
| `App/SitesView.swift` (`CloudDrive`), `Sources/TVCore/TelegramSource.swift` | Existing playback preflight and some provider-specific share support. | Do not replace valid plugin IDs or infer support for every provider just because a logo is recognized. Reuse a source's own folder/detail/play route, and report unsupported or expired links individually. |

The observed first-detail behavior and empty-episode fallback are plausible loss points, not proof of why a specific source fails. Need a sanitized search and detail/category response from a multi-share example to distinguish (a) folders, (b) multi-item detail, (c) multiple shares encoded as play entries, and (d) other source-specific structures. No subscription tokens, cookies, passwords, or actual copyrighted media required in fixtures.

### Acceptance

- Provider page: visible provider name and icon with count of distinct resources; unknown provider represented honestly.
- Resource list: full source title, update time if supplied, newest known dates first, unknown dates last. Stable order for ties; no fake timestamps. Preserve opaque resource identity and original source.
- On selection, resolve that resource only; browse folders if returned; hand playable episodes to existing player.
- iPad landscape/portrait, error and retry, empty response, duplicates, missing metadata, multiple folders and resource counts, one ordinary video/episode, and no regression in playback/history/favorites/source login.
- Test source-provided synthetic or sanitized metadata, not protected content.

## Removals: dependency-sensitive points

- `App/RootView.swift`: AppSection, launch choices, route destinations, restored tab order. `App/MoreView.swift`, `App/SettingsView.swift` and `Sources/TVCore/TabLayout.swift`: settings, tab editing, search and navigation. Clear removed destinations from restored preferences rather than orphaning them.
- `App/TVBoxApp.swift`: disable official daily-point and session tasks, reading/music reporters, annual log seeding, podcast checks that depend on removed Music, and widget link handling; preserve legitimate video follow notifications and credential refresh.
- `App/AccountStore.swift`, `AccountView.swift`, `PointsGuideView.swift`, `PointsLeaderboardView.swift`, `MemberCard.swift`, `ProTestFlightView.swift`, announcements/activities/festivals/feedback/update paths: remove official account/operations only. Separate source accounts and drive logins.
- Music, manga, novels and AI assistant: remove references, app startup work and settings before removing their implementations and dedicated assets/dependencies. Some video features rely on shared helpers (e.g. `DetailScript` and text language conversion; subtitle generation and speech), so retain reusable non-module utilities until verified.
- `App/TraktAccountView.swift`, `BangumiViews.swift` and TVCore account integrations: remove account bindings without deleting standalone video metadata if still in use.
- `Widgets/`, widget publication, links, project target/embed settings and entitlements: remove together; ensure app build and self-sign requirements remain valid.
- `App/RecapViews.swift`, `RecapFilm.swift`, `RecapWebView.swift`, `YearLog.swift`: remove recap/reporting paths, leaving ordinary playback history unaffected.

Initially keep upstream device family compatibility while testing only iPad. No separate iPhone feature or layout development track. Each actual removal must be accounted for by changed code plus regression checks, not just by hiding a tab.
