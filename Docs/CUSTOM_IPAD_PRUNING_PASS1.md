# Custom iPad integration · first pruning pass

The original unsigned public-source baseline completed on 2026-12-29, Actions run 52432172631, build artifact 18117156643, commit c7030bb4b23641c00d54888d87ee464f4bd7a368. It contains the original app without Aether. This pass incorporates the independent multi-share feature branch and begins video-only pruning. It is not a release or a real-device verdict.

## First pass implemented

- Keep the universal iOS device family and iPad primary layout, preserving the original app's video player, source/drive authentication, subscription handling, downloads, viewing history, favorites, danmaku, subtitle settings, live TV and backup.
- Permanently omit music, podcast/audiobook, comic, novel, messages, festival and activity section routes from the normal navigation; sanitize restored tab orders and launch choices; omit their Sources library filters and source management listings. Dormant compatibility enum cases are retained to read old preferences without crashing.
- Disconnect music/reading synchronization registrations and music/podcast history sync, while retaining video/source/live plugin sync, ordinary profile and backup logic. Legacy library types are still compiled and profile data is not intentionally deleted.
- Drop annual recap recording and seeding calls at launch, points day-marking and official Telegram account recovery, music/reading report flushes, podcast and reading shelf follow checks, automatic official update/announcement/festival requests. Keep normal video follow checks and local diagnostic logs; disable automatic crash-report uploads in the custom iOS build.
- Stop official Yingxia identity restoration in iOS, declare official Pro unavailable (does not grant Pro benefits or impersonate a member), remove account/points/store, feedback, Trakt/Bangumi account shortcuts, assistant shortcuts and relevant Settings search results. Keep cloud drive/source logins and ordinary metadata and subtitle providers.
- Remove the embedded iOS widget target and its startup/flush/deep-link hooks. Widget shared code and other platform targets have not yet been physically deleted; the IPA packaging script checks no app extension remains.
- Add the explicit multi-share result route, core tests and original catalog fallback from the earlier feature branch. No real source payload or media was used.
- Split dependency compilation from app compilation; cache only completed native FFmpeg, LibASS, MPV and SherpaOnnx xcframeworks keyed by Xcode and relevant recipe inputs. Cache saving is nonfatal. First integration build still needs to populate the cache. Java, JS and Python runtimes remain checked as in the baseline.
- Aether remains off for this integration smoke build; this isolates the feature/pruning changes from an additional engine build.

## Not yet removed or verified

This is a staged change, not a claim of complete binary pruning. Music/novel/manga rendering, AI models, assistant/recap/official-account implementations, legacy imports/backups, indirect routes, shared utilities and dependencies still exist in the repository and some are in the app binary. More account integrations and telemetry entry points must be audited. In particular, ONNX and speech-related dependencies overlap with other functionality, and deleting them requires a dependency audit and verification. The new resource route only activates for a fresh, fully recognized list with distinct share URLs. More source-specific response shapes need sanitized samples.

Run the standalone Swift core/syntax tests, full iPad device build and real-device tests before considering the integrated IPA usable; then continue physical code and dependency pruning and restore Aether in a separate build. Preserve copyright and open source licenses.
