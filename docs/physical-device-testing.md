# Physical device acceptance — AssetCare standalone demo

**Result: 28/28 PASS.** The user performed these tests on their Vivo Android
phone and supplied the following acceptance report. **Codex did not independently
perform, observe or repeat these physical tests.** The user confirms the complete
standalone workflow passed in airplane mode without a backend.

## Context and evidence

- Application: AssetCare Demo, version 0.3.0+3.
- Application ID independently read from APK: com.assetcare.assetcare.demo.
- Device: user's Vivo Android phone; exact model and Android version not supplied.
- Test date/time: not supplied separately; results recorded during final closure.
- Build/installation: user-performed in normal Mac Terminal and on the phone.
- User-reported build duration: 159.2 seconds; rounded APK size: 116 MB.
- Independently measured APK: 122,021,853 bytes (116.369 MiB), valid Android Debug
  signature, SHA-256 recorded below. No APK rebuild occurred during closure.
- No screenshots, device logs or screen recordings were supplied for independent
  review. This document records the user's acceptance statement accurately.

## Complete user-performed acceptance report

| # | Acceptance item (as reported) | Result |
| --- | --- | --- |
| 1 | APK downloaded | PASS |
| 2 | APK installed | PASS |
| 3 | Application opens | PASS |
| 4 | Airplane-mode startup | PASS |
| 5 | Admin login | PASS |
| 6 | Dashboard | PASS |
| 7 | Create technician | PASS |
| 8 | Generate activation code | PASS |
| 9 | Create asset | PASS |
| 10 | Edit asset | PASS |
| 11 | Generate QR code | PASS |
| 12 | First-time activation | PASS |
| 13 | Set PIN | PASS |
| 14 | PIN login | PASS |
| 15 | Biometric unlock | PASS |
| 16 | QR scanning | PASS |
| 17 | Camera capture | PASS |
| 18 | GPS capture or unavailable handling | PASS |
| 19 | Submit inspection | PASS |
| 20 | Inspection history | PASS |
| 21 | Admin views inspection | PASS |
| 22 | Admin views captured photo | PASS |
| 23 | Approve inspection | PASS |
| 24 | Reject a separate inspection | PASS |
| 25 | Technician sees updated status | PASS |
| 26 | Local notifications | PASS |
| 27 | Data persists after restart | PASS |
| 28 | Complete workflow without backend | PASS |

## Result boundaries

All 28 listed items are accepted based on the user's report. "GPS capture or
unavailable handling" is one reported item; it does not prove both paths were
separately exercised. "Reject a separate inspection" records the user's distinct
rejection test. Camera/QR/biometric successes are physical results supplied by
the user, not mocked native operations or independent Codex device verification.

No extra physical passes are inferred for PIN lockout/reset, permission-denial,
biometric cancellation, inactive-asset access, reinstall/data clearing,
multiple-phone synchronization, Firebase push or original full-stack servers.
Those are not new blockers for the agreed 28-item standalone acceptance scope.

## Accepted artifact

```text
/Users/grootan/Documents/Flutter/AssetCare/mobile/build/app/outputs/flutter-apk/app-debug.apk
```

SHA-256 independently measured during closure:

```text
965f001dd8c024567eb79d756494243571d8b4be034c2d13edc5378c1085e617
```

Codex's separate read-only verification confirmed version name 0.3.0, version code
3, minimum API 24, target API 36, ARM64 Flutter engine, debuggable mode and a valid
APK signature scheme v2 using the Android Debug certificate. The binary contains
additional non-ARM64 plugin libraries; compatibility is accepted on the user's
Vivo only, not asserted for every native ABI directory in the archive.

This is the existing user-installed/tested artifact path. The user identifies it
as their final tested APK; Codex verified the file at that path, not the installed
phone's package checksum. No unnecessary rebuild or replacement was performed.

## Closure

The standalone application and physical acceptance are complete. The remaining
GitHub connectivity/publication/status checks are tracked separately in
[final-project-report.md](final-project-report.md) and
[implementation-checkpoint.md](implementation-checkpoint.md). They do not prevent
the accepted app from working offline. Optional sanitized screenshot instructions
are in the [README](../README.md#screenshots); no images are invented as evidence.
