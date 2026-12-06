# Android release builds

MediaBrah uses application ID `com.mediabrah.mediabrah`. Flutter reads the
release version name and code from `pubspec.yaml` unless overridden with
`--build-name` and `--build-number`. Use a higher version code for each Play
upload.

Use JDK 21 for Android release builds. Check the Java version Flutter uses with
`flutter doctor -v`. If it points to an older Android Studio JDK, set
`flutter config --jdk-dir="<path to JDK 21>"`. Java 17 can build the debug APK
but crashes in the Android Gradle Plugin's release lint on this project.

## Sign and build

Use the existing upload key for an app already enrolled in Play App Signing.
For a new app, [create an upload key](https://docs.flutter.dev/deployment/android#create-an-upload-keystore)
and keep the keystore outside the repository with a backed-up copy.

Create `android/key.properties` locally:

```properties
storeFile=C:/path/to/upload-keystore.jks
storePassword=<keystore password>
keyAlias=<upload key alias>
keyPassword=<key password>
```

Use forward slashes on Windows. Relative paths resolve against `android/`.
This file and keystores are ignored by Git. For CI builds, provision both from
your secret store.

From the repository root:

```sh
flutter build appbundle --release
flutter build apk --release
```

- Upload `build/app/outputs/bundle/release/app-release.aab` to Play Console.
- For direct installation, use
  `build/app/outputs/flutter-apk/app-release.apk`. Android requires the same
  signing certificate to update an existing install. A Play-signed install
  typically cannot be updated by an APK signed with the upload key.

Without `android/key.properties`, release outputs are unsigned. Debug builds
continue to use the debug key. A present but incomplete signing configuration
fails with the names of the missing properties.

Verify the AAB with the JDK's `jarsigner -verify -verbose -certs` and the APK
with the Android SDK's `apksigner verify --print-certs`. Compare the signer's
certificate fingerprint with the expected key before distributing the build.
