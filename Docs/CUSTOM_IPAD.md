# Yingxia Custom · iPad development baseline

## Scope

- One shared iOS target and one device IPA; iPad is the primary device and UI acceptance target. There is no separate iPhone development track. Keep existing iPhone compatibility where it follows naturally from shared code.
- Preserve video catalogs, multi-source search, CatPawOpen, TVBox, local Java/JavaScript/Python runtimes, cloud drive authorization and browsing, playback, subtitles, danmaku, downloads, favorites, history and local diagnostics.
- Remove official account and operational dependencies: membership, points, upgrade prompts, official announcements/activities, seasonal effects, feedback upload, telemetry and official update messages. Do not remove a video source's own authentication or a cloud provider's login.
- Remove independent Music, Manga, Novels, novel AI read-aloud, manga AI coloring, chat assistant, year-in-review, widgets, Trakt account integration and Bangumi account integration. Audit their shared dependencies first so removal does not break the media player, video metadata, backups or source runtimes.
- Multi-drive search result design: first group by provider name/mark and count distinct share resources; then list the selected provider's resource title and source-reported update time, newest first (unknown times last); only request a selected share's details or directories on demand. Preserve source identity and opaque IDs. Unknown metadata must not be synthesized. Respect provider authorization and ordinary API limits.

## Phase 0: reproduce a build

The custom branch initially preserves upstream application code. Use Scripts/build-custom-ipad.sh on an arm64 macOS/Xcode 27 runner to build a **Debug, unsigned device** baseline. The build uses a separate bundle ID, expects CatPawOpen's NodeMobile, Java and Python inside the .app, and checks those before packaging. The resulting IPA needs an independent code signature before installation. A successful archive is not a real-device playback test.

AETHER=0 is intentional for the first smoke build on a small standard runner, while retaining AVPlayer and MPV. AETHER=1 opts in to the additional Aether engine. This is not a claim of full upstream release parity. Production/private encrypted scripts and official service credentials are not supplied by this public-source build; use sources and media that the user is authorized to access. Do not emulate an official Pro identity.

## Next work after the baseline

1. Inventory and isolate removed app sections, launch tasks, account and network paths.
2. Remove unused modules and their resources/links/build dependencies incrementally (including widgets and non-video ML and recap code), run regression checks between commits.
3. Implement a typed drive-result model and adapter, using sanitized real responses and synthetic fixtures; provide an iPad landscape/portrait-friendly provider and resource list.
4. Test single-resource and multi-share sources, unknown/update timestamps, folder recursion, return navigation, expired/unauthorized links, normal video playback, source switching, downloads, and both iPad orientations.
5. Introduce a separate custom-release build configuration and re-verify real device installation before declaring a usable release.

The upstream main branch is left untouched; custom-ios is the development branch.
