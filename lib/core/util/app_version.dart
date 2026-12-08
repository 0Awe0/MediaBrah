/// Flutter supplies the version from pubspec.yaml or the build-name override.
const appVersionLabel =
    'v${String.fromEnvironment('FLUTTER_BUILD_NAME', defaultValue: '1.0.0')}';
