/// The existing full-stack composition remains the default.
abstract final class AppMode {
  static const name = String.fromEnvironment(
    'APP_MODE',
    defaultValue: 'fullstack',
  );
  static const demo = name == 'demo';
}
