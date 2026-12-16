# AssetCare Flutter

One green-and-white Provider/Dio Flutter app for ADMIN and TECHNICIAN. ADMIN uses
email/password and manages assets/technicians. Technician uses activation, device
registration and a six-digit PIN; optional local biometrics unlock a valid session.
Home/Assets/Technicians/Profile for ADMIN, Home/Assets/Scan/Profile for technicians.
No public registration, inspection submission, upload, offline sync or FCM.

```sh
flutter pub get
flutter analyze
flutter test
flutter run -d chrome --web-port=5173 --dart-define=API_BASE_URL=http://127.0.0.1:5000
flutter build apk --debug --target-platform android-arm64 --dart-define=API_BASE_URL=http://127.0.0.1:5000
```

Android uses secure storage; web sessions are memory-only and technician activation
is Android-only. See ../docs/setup.md, authentication.md, native-features.md and
day3-report.md for setup, exact phone commands, permission behavior and actual
verification limits. Automated native fakes are not hardware verification.
