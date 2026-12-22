# Android acceptance checklist

Phone: V2225, Android 15/API 35, device ID 10BD3Z0X2H000BZ. It was disconnected at
the continuation audit. Automated native fakes and APK compilation are not phone
acceptance. Do not uninstall the existing app or clear its data unnecessarily.

```sh
flutter devices
"$HOME/Library/Android/sdk/platform-tools/adb" -s 10BD3Z0X2H000BZ reverse tcp:5000 tcp:5000
"$HOME/Library/Android/sdk/platform-tools/adb" -s 10BD3Z0X2H000BZ reverse --list
cd mobile
flutter run -d 10BD3Z0X2H000BZ --dart-define=API_BASE_URL=http://127.0.0.1:5000
```

Detach with `d` after verification. Backend must remain running for the installed
app. Debug-only HTTP remains confined to Android debug resources. Release requires
HTTPS and authorized signing. Never disable certificate verification.

- [ ] Existing ADMIN login; asset CRUD/search/filter/QR and technician actions.
- [ ] New ADMIN-issued activation, PIN setup/login, attempts/lockout/reset.
- [ ] Biometric enroll, cancel, failure, pause/resume and lock; expiry requires PIN.
- [ ] QR malformed/unknown/valid/duplicate handling; cached QR while offline.
- [ ] Camera denial, Settings recovery, capture, preview, retake, remove, cancellation.
- [ ] Real GPS, approximate fix, denial, disabled services, retry and timestamps.
- [ ] Complete form validation; incomplete draft; review and repeated-submit protection.
- [ ] Real MinIO online submission, authorized photo viewing and SQL persistence.
- [ ] ADMIN approve/reject race and meaningful rejection; immutable evidence/history.
- [ ] Maintenance create/assign/reassign/start/complete/cancel and notifications.
- [ ] Cache assets; disconnect; capture; save; force-stop/restart; verify SQLite/photos.
- [ ] Offline biometric access within policy; expired/foreign snapshots fail closed.
- [ ] Reconnect; reauthorize; sync; verify exactly one server record/object.
- [ ] Interrupt upload/kill app/lose response; reconcile before retry; retain evidence.
- [ ] Backend/MinIO unavailable, inactive asset, missing local file and conflict states.
- [ ] Logout with pending work; another user sees none; same user recovers work.
- [ ] Revoke/deactivate while offline; reconnection prevents invalid synchronization.
- [ ] Deregister, reactivate the same user UUID and recover retained pending work.
- [ ] Notification permission denial/recovery, foreground/background/cold-start taps.
- [ ] Actual FCM delivery only after legitimate setup; no sensitive lock-screen content.
- [ ] Install an APK update without uninstalling; confirm existing pending data remains.
- [ ] Large text, screen reader, keyboard, back navigation, rotation and touch targets.

Use unique synthetic test accounts/evidence. Never include real credentials or
precise personal locations in screenshots or reports. Record each actual result,
device/OS/build, API readiness and Firebase project configuration privately.


CI creates an ephemeral debug signing certificate. Its artifact may not update
an app installed using this Mac's original debug key. Do not uninstall/clear the
installed app to bypass a signature mismatch. For a data-preserving phone update,
free sufficient local disk and build with the original local debug keystore, then
verify actual update behavior. CI signing metadata is included with the artifact.
