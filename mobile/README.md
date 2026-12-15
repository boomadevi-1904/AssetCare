# AssetCare mobile

Android-first Flutter client using Provider and Dio. Day 2 starts at Login, then
shows role-specific Home/Assets/Profile tabs. ADMIN manages assets; TECHNICIAN
browses active assets. Detail screens render dynamic versioned QR codes. The
original Day 1 system status screen remains under Profile > Development diagnostics.

From this directory:

```sh
flutter pub get
flutter analyze
flutter test
flutter run -d 10BD3Z0X2H000BZ --dart-define=API_BASE_URL=http://127.0.0.1:5000
```

Native tokens use secure storage; Chrome tokens use memory only. Passwords are
never persisted by the app. Native startup validates stored tokens with the API;
network errors offer retry without erasing a valid saved session. Logout clears
protected routes and caches. Android backup is disabled; HTTP exceptions are
limited to debug/local hosts. No biometrics or camera scanning was implemented.

For Chrome use `flutter run -d chrome --web-port=5173` with the same dart-define.
Keep the backend running and obtain local login details privately from ignored
backend/.env. See the [setup guide](../docs/setup.md),
[authentication flow](../docs/authentication.md), [QR contract](../docs/qr-payload.md),
and [Day 2 report](../docs/day2-report.md).
