# AssetCare Flutter

One Material 3 Provider/Dio application with ADMIN and TECHNICIAN screens.
The current candidate adds inspection form/review/history, maintenance,
notifications and user-scoped SQLite foreground synchronization. Android uses
secure sessions/private photos; Chrome is an online development client with
memory-only sessions. Firebase is optional and requires legitimate setup.

```sh
flutter pub get
dart format lib test tool
flutter analyze
flutter test --concurrency=1
flutter run -d chrome --web-port=5173 --dart-define=API_BASE_URL=http://127.0.0.1:5000
flutter build apk --debug --target-platform android-arm64 --dart-define=API_BASE_URL=http://127.0.0.1:5000
flutter build web --no-wasm-dry-run --dart-define=API_BASE_URL=http://127.0.0.1:5000
```

See ../docs/setup.md, offline-sync.md, firebase-setup.md and android-testing.md.
Actual results and blocked acceptance checks are in final-project-report.md.
A debug build is not a production release; do not clear pending application data.
