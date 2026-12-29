# iPad multi-share feature slice

This branch is an independently reviewable feature slice, not a signed or installable iPad release. It is based on the original iPad build branch, which must still pass its baseline build.

## Implemented

- Preserve the complete catalog detail response through `CatalogClient.detailEntries`, without changing the existing `detail` method's first-item contract.
- Opt into a grouped result on iPad when a *fresh* detail answer contains at least two distinct share URLs, every item is recognizable, and opaque IDs are unambiguous. An explicit share URL may be the video's ID or its only play entry. Ordinary episode lists, mixed or ambiguous answers, and single shares keep the existing detail behavior.
- Group by known provider, deduplicate exact share URLs (preserving access parameters), sort dates newest first and unknown last with stable ties. Do not guess timestamps from titles or expose share URLs on screen.
- Display provider marks and counts in an adaptive iPad grid, then a full-width resource title/update-time list. Selecting a resource reuses the existing source's folder or video route; no automatic play on the provider page.
- Metadata update date comes from explicitly named update fields. Older saved videos decode because the new field is optional.

## Scope, testing and follow-up

The standalone Swift 6 test runs on Ubuntu without the packaged Apple media libraries. The workflow also parses edited integration files; that does not type-check SwiftUI or prove device playback. The TVCore adapter tests must run after the macOS dependency build is available. The code uses distinct textual provider marks rather than third-party logo assets.

The source may encode a share list in a different way (opaque IDs only, nested category results, several shares inside a single play group, or non-standard response shapes). The conservative classifier does not guess these formats. A sanitized actual search/detail/category response is needed before broadening routing. If a source cannot actually resolve a selected share with its existing plugin, this change doesn't add a new provider API or bypass sign-in. A cached ordinary detail can retain the legacy route until it is refreshed. No live media was fetched; all fixtures are synthetic. No official account or non-core modules were removed in this branch yet.

Before merging into `custom-ios`: check the existing baseline build, run core and macOS adapter tests, verify the iPad project build, then test the provider grid, dates, folder/detail navigation, sign-in, manual selection, invalid links and ordinary title playback on iPad in both orientations.
