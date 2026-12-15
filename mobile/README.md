# AssetCare mobile

Flutter Android application for AssetCare. This phase displays a responsive
green-and-white dashboard with live API, PostgreSQL, and MinIO status. Provider
manages request state and Dio performs health/readiness requests with timeouts.

From this directory:

```sh
flutter pub get
flutter analyze
flutter test
flutter run -d 10BD3Z0X2H000BZ --dart-define=API_BASE_URL=http://127.0.0.1:5000
```

See the [root README](../README.md), [setup guide](../docs/setup.md), and
[architecture](../docs/architecture.md) for the backend and physical phone workflow.
See [Day 1 verification](../docs/day1-report.md) for executed tests and device results.
