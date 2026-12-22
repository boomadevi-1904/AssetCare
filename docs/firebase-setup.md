# Optional Firebase setup

No Firebase project, client configuration or private service account is invented
or required for ordinary non-push development builds. In-app notifications work
without Firebase. Real delivery is pending legitimate configuration and hardware.

1. In Firebase Console create/select your authorized project. Register Android
   application ID **com.assetcare.assetcare**. Obtain the real google-services.json
   and place it at mobile/android/app/google-services.json (ignored by Git).
2. The project conditionally applies Google Services when that file exists. SDK 37
   is required by the current local-notification plugin. No fake JSON is used.
3. Build/run with both `--dart-define=FIREBASE_ENABLED=true` and the appropriate
   API_BASE_URL. Without that opt-in, Firebase initialization is skipped.
   Default native Firebase messaging auto-init and Analytics are disabled.
4. Enable FCM HTTP v1 in the legitimate project. Grant a dedicated server identity
   the least role needed for messaging. Keep its JSON private outside the repo, or
   prefer established workload credentials on a supported future environment.
5. In the backend process set FIREBASE_ENABLED=true and
   GOOGLE_APPLICATION_CREDENTIALS=/absolute/private/path/service-account.json.
   Never paste the private key into chat, source, CI logs or mobile. A path can be
   configured privately in ignored backend/.env; do not store the JSON there.
6. Start the API. Log in on Android, open Settings and privacy, then Enable push /
   check permission. Accept Android notification permission when desired.
7. The installed SDKs use FID registration, explicitly enabled by Android metadata.
   The client sends onRegistered values to POST /api/devices/push-token. Do not
   manually substitute a legacy registration token or send to the wrong project.
8. Generate a business event, verify its persistent notification/outbox first,
   then test actual phone delivery in foreground, background and cold launch.
   Test permission denial/recovery, refresh/replacement, logout and revocation.

Use Settings status for unavailable/denied feedback; never expose delivery targets
in diagnostics. iOS/APNs and browser push are deferred. Existing Chrome remains a
non-Firebase, memory-session development client. CI builds use non-Firebase mode.
A successful SDK send is not a hardware acceptance result.

Official references: [Flutter FCM setup](https://firebase.google.com/docs/cloud-messaging/flutter/get-started),
[Admin SDK messaging](https://firebase.google.com/docs/cloud-messaging/send/admin-sdk).
