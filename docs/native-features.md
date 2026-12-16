# Native features and inspection preparation

WHAT: Android can scan a versioned asset QR, capture a photo and explicitly
capture a foreground position. WHY: this prepares evidence for a later inspection
without prematurely creating database records or uploading private files.
HOW: Provider owns the current user's draft; injected services wrap native plugins.

| Package | Purpose |
| --- | --- |
| mobile_scanner 7.5.1 | QR camera preview, torch/camera controls and lifecycle disposal |
| image_picker 1.2.4 | Native camera capture at 1600px maximum and quality 80 |
| geolocator 14.2.0 | Explicit foreground GPS capture with bounded deadline |
| permission_handler 12.0.3 | Just-in-time camera/location permissions and Settings |
| local_auth 3.0.4 | Local OS biometric session gate |
| path_provider 2.1.6 | Private application-support photo directory |

Android minSdk is at least 24. MainActivity extends FlutterFragmentActivity;
light/dark launch themes derive from Theme.AppCompat.DayNight.NoActionBar.
Manifest adds CAMERA, ACCESS_COARSE_LOCATION, ACCESS_FINE_LOCATION, USE_BIOMETRIC
and an optional camera feature. No SMS, phone identifier, microphone, background
location or broad storage permission is requested. INTERNET and debug-only
localhost HTTP remain unchanged; release cleartext stays disabled.

Scanner starts only after an explicit action. It validates exactly
`ASSETCARE:V1:<assetCode>` with the backend's bounded uppercase code grammar.
It never follows URLs. Authenticated lookup reuses `/api/assets/code/:assetCode`
with URI component encoding. Scanning pauses during lookup/navigation and a busy
flag prevents simultaneous lookup. Invalid/unknown/inactive assets show errors.
Manual code lookup is available when the camera is unavailable. Resources stop
on pause and dispose when leaving the Scan tab.

Preparation can start from Scan or active asset details. Provider retains it
through normal Navigator routes. Switching to another asset asks before discarding.
Explicit discard asks for confirmation. Leaving the preparation screen preserves
the draft. Ending the protected scope (logout, lock, expiry, user change) clears
state and requests deletion of that user's directory.

Photos are copied from picker output to application-support/preparation/user-id
under random safe filenames. Signature checks allow JPEG/PNG, with an 8 MiB limit;
metadata includes original filename, MIME, bytes and capture time. Replace/remove
only delete owned draft paths. Files are not public-gallery saves and never
uploaded. The preview reads the private file. Draft state does not survive restart.
A secure pending-camera owner marker allows image-picker lost-data recovery only
for the original authenticated user. Recovery copies the image into a new private
scope; asset selection and location still do not survive restart. Crash-orphan reconciliation now runs before the same user's next preparation
scope opens. It removes only recognizable unleased scopes and generated image/
partial filenames for that exact UUID owner. Live scope leases are process-wide;
file operations serialize with capture saves. Other users, symlinks, unknown
files and active scopes are preserved. Valid drafts are memory-only and remain
leased during normal navigation. Process-death behavior has not been verified
on hardware.

Location is a one-shot request on Capture Location, after checking services and
foreground permission. It displays real latitude, longitude, accuracy and capture
time, including low-accuracy/approximate fixes. Acquisition has a 15-second native
limit and 18-second outer deadline. No tracking, paid map or geocoding is used.
Denied/restricted/permanent permission paths show an explanation with retry and
Settings. Fine-grained location-settings versus app-settings routing and recovery
on physical Android still require validation.

## Manual Android checklist

1. Attach/authorize V2225; run the exact ADB/run commands in setup.md.
2. ADMIN signs in; create a unique test technician with an actual controlled phone.
3. Generate a code; verify the issuance-only display, expiry and regeneration.
4. Activate on Android, set a nontrivial six-digit PIN and confirm device details.
5. Logout, restart and sign in with PIN. Try wrong PIN five times; ADMIN unlocks.
6. Enable biometrics from Profile. Lock, cancel a prompt, use PIN fallback; verify
   no protected screen appears before unlock and expired/logged-out JWTs need PIN.
7. Scan a generated asset QR, unrelated QR, unknown code and inactive asset.
8. Deny camera/location once, permanently deny, retry from Settings, disable GPS.
9. Capture, preview, replace and remove a photo. Capture location with approximate
   and precise permission. Check real accuracy/time without committing coordinates.
10. Navigate away/back; replace asset; confirm discard. Try native camera cancel,
    rotation, app switching and process death. Verify the new owner-bound recovery and orphan-cleanup behavior.
11. ADMIN resets PIN, revokes device, changes phone and deactivates account; verify
    old sessions/credentials fail. Reactivation must require fresh activation.
12. Deregister online. Try offline deregistration: it must not claim server success.
13. Check cross-account photos/state are inaccessible after logout or locking.

Phone was disconnected during implementation. Automated fakes and APK builds do
not verify any of these hardware cases.

## Additional acceptance checklist: cleanup and revocation

Use test accounts and test photos only. Keep the Mac API terminal open; never
paste account credentials into shell arguments or logs.

```sh
cd ~/Documents/Flutter/AssetCare
# Start only existing AssetCare services (no rebuild/reset/volume removal).
docker compose up -d --no-build --pull never --wait postgres minio
cd backend
npm run dev
```

In a second terminal:

```sh
cd ~/Documents/Flutter/AssetCare/mobile
flutter devices
"$HOME/Library/Android/sdk/platform-tools/adb" -s 10BD3Z0X2H000BZ reverse tcp:5000 tcp:5000
flutter run -d 10BD3Z0X2H000BZ --dart-define=API_BASE_URL=http://127.0.0.1:5000
```

1. Activate technician A with a fresh ADMIN code. Capture a test photo and navigate
   away/back: the live draft must remain. Capture/retake/remove and ensure no old
   preview returns. Open a second route while capture is pending; no cleanup should
   delete the active capture. Cancel the camera and retry permission denial.
2. Simulate abrupt process death with this command, without clearing application
   data or uninstalling it:

   ```sh
   "$HOME/Library/Android/sdk/platform-tools/adb" -s 10BD3Z0X2H000BZ shell am force-stop com.assetcare.assetcare
   ```

   Relaunch, PIN-unlock A, then open preparation. The old memory-only draft must
   be gone; recognized abandoned copies/partial writes for A must be cleaned.
   Native lost camera data may recover only for its recorded owner. Use Android
   Studio's Device Explorer to inspect private app files; do not export photos.
3. Repeat with technician B. B must not see, read, or clean A's scopes. Reenter A
   and confirm only A's stale scopes are eligible. Do not use gallery/shared paths
   to infer private-file deletion; files are application-private.
4. Enable biometrics for A, lock the app and use ADMIN in Chrome to revoke A's
   device or reset PIN. On the next protected check or PIN attempt, the app must
   show reactivation, have no stored device credential/biometric preference, and
   require a newly issued ADMIN code. Old PIN/biometrics must not reopen protected
   content. Ordinary session expiry should retain registration and require PIN.
5. Disconnect the network before PIN/biometric validation: it must report failure
   without treating the device as revoked. Restore connectivity and retry.
6. From the registered PIN screen, choose Remove local registration. Cancel once,
   then confirm; verify the warning says server revocation is not confirmed and
   the next technician flow requires a new code. ADMIN must separately revoke it.
7. Try offline Profile deregistration; it must report unconfirmed server revocation
   and retain the registration for retry. Retry online and verify local cleanup.
8. Check camera/GPS/biometric permission dialogs, rotation, Android Back and app
   switching. Native activities must not trigger an authentication loop. Closing
   the protected scope clears draft state; ordinary route navigation preserves it.

Detach Flutter with `d` after verification. Stop only the API/static servers you
started. Record real hardware results separately from the automated fakes.
