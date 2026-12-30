# iOS semantic preflight verification

- App version: 1.8.70 (109).
- Verified source commit: `ea1bcf7352cd20cf9cd0a2a4901434b76909b47b`.
- GitHub Actions run [52700898206, attempt 8](https://github.com/TomW1lliam/yingxia-custom/actions/runs/52700898206/attempts/8): Linux checks and full Swift compilation of App and TVCore with the real iOS SDK passed on 2026-12-30.
- The exact successful semantic fingerprint was saved to the native runner cache. A formal IPA build can reuse that stamp when the inputs and Xcode version are unchanged.
- This verification does not certify runtime embedding, final application linking, IPA packaging or device installation. Those are checked by the formal build.
