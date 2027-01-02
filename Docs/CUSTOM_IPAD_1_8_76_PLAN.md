# 1.8.76 — independent development / 定制版下一阶段开发

Base: formal 1.8.75 (114), review/ipad-1.8.70 at 526b5de8ab9ff1fb5ead5905e9b5521d939890b5.
The formal candidate is 1.8.76 (115). Run the focused UIKit and full iOS SDK semantic gates before IPA packaging.

## Implemented / 本次开发

- #11595/#11578: Continue Watching only hides the row; history, last position, downloaded content and skip preferences remain. Clear uses the visible Continue Watching shelf, including folded same-title source copies. Actual history removal keeps its independent destructive action. Chinese confirmation matches the behavior.
- #11724: Ignore stale refresh results after a subscription is removed or the profile changes. A failed AList save does not consume the subscription. Distinguish server accounts and server kinds; strip URL credentials from import/sync/backup metadata; reject spoofed reserved cloud-file keys and keep account cookies scoped to the selected service subscription. Restrict WebDAV backup challenges and redirects to the intended host and prevent HTTPS-to-HTTP downgrade.
- #11181/#11182: Use throwing reads on account mutation and AList edit/backup restore/sign-in transfer; an unreadable store is not empty. Avoid clearing the plugin sign-in unless the account change saves. Retain damaged credentials in the original store rather than overwriting them.
- #11223: Preserve damaged subscription list/file bytes in the current profile's application data before replacing them; failed preservation prevents replacement. Avoid falling back to a legacy address over a damaged list; verify migration copy before retiring legacy data.
- #11730: Full-screen player left-edge swipe begins at the touch-down position, requires an actual rightward swipe, reuses Back, leaves inline/locked/PiP controls alone and does not trigger a seek or live-channel switch when recognized as Back.
- #11684: Single enabled, visible live-only subscriptions open the channel list directly; failed, disabled or mixed sources use their usual page. Emby library artwork uses primary/thumb/backdrop and a bounded first-title fallback. Add accessible toolbar labels while preserving the custom layout.
- #11185: Prepare XMLTV schedules off the UI thread, cache hits and misses, avoid applying cancelled results; group/filter the channel list once per redraw instead of rewalking the channels for every component.

## Validation / 验证

New structural regression tests and portable Swift behavioral checks are connected to the existing preflight. The Linux development snapshot has no Swift compiler or iOS SDK; Swift execution and full semantic build are required on CI before IPA packaging; real iPad runtime regression remains outstanding. No removed features have been restored.

## Build failure fix / 编译失败修复

- Run 53257260358, job 164928143390: the real iOS semantic compiler rejected the missing override on UIView.gestureRecognizerShouldBegin in App/RootView.swift.
- Override the UIKit method explicitly, defer unrelated recognizers to super, and clear stale swipe state. Add a source regression check plus a focused typecheck of the actual gesture implementation against UIKit at the earliest iOS SDK gate, before heavy dependencies. Keep the full app semantic gate before runtime builds and packaging.
- Version the formal candidate as 1.8.76 (115); do not reuse a failed build.

## Deferred / 保留后续任务

- The Xunlei token-refresh implementation was excluded from this commit because remote upload of that existing file was blocked by a credential-handling security review. The higher-level account save and sign-in UI protection remain; the Xunlei-specific refresh mutation needs a separate authorized, credential-safe review.
- #11202: move subscription startup decoding off the main actor. Requires a lifecycle/profile-switch audit and native startup regression; do not combine an unverified asynchronous constructor migration with the storage-safety changes.
- Full SQLite subscription/data migration, cross-source auto failover, and unrelated removed features stay out of scope.
- Validate real cloud-account recovery, WebDAV redirects, full-screen gestures in both player control styles, single-playlist routing, and large live playlists on the iPad before release.
