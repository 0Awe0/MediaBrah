# Android release builds

MediaBrah uses application ID `com.mediabrah.mediabrah`. Flutter reads the
release version name and code from `pubspec.yaml` unless overridden with
`--build-name` and `--build-number`. Use a higher version code for each Play
upload.

Use JDK 21 for Android release builds. Check the Java version Flutter uses with
`flutter doctor -v`. If it points to an older Android Studio JDK, set
`flutter config --jdk-dir="<path to JDK 21>"`. Java 17 can build the debug APK
but crashes in the Android Gradle Plugin's release lint on this project.

## Sign the existing APK for GitHub

To update an APK already distributed outside Google Play, use the same signing
key you used for that distribution. For a first direct-distribution release,
generate a key once with JDK 21. The command below prompts for the password and
certificate details. Keep the keystore and its backup outside Git.

```powershell
$jdk = 'C:\Program Files\Java\jdk-21' # Adjust to your JDK installation
$keyDir = Join-Path $env:USERPROFILE 'MediaBrah-keys'
New-Item -ItemType Directory -Path $keyDir -Force | Out-Null
$keystore = Join-Path $keyDir 'mediabrah-release.p12'
& "$jdk\bin\keytool.exe" -genkeypair -storetype PKCS12 -keystore $keystore `
  -alias mediabrah -keyalg RSA -keysize 2048 -validity 10000
```

From the repository root, sign the already-built APK. Use your installed Android
SDK Build Tools version and your actual keystore path and alias. `apksigner`
prompts for the password.

```powershell
$tools = Join-Path $env:ANDROID_SDK_ROOT 'build-tools\36.1.0'
$unsigned = 'dist\MediaBrah-v1.0.0-android-release-unsigned.apk'
$signed = 'dist\MediaBrah-v1.0.0-android-release.apk'

& "$tools\zipalign.exe" -c -P 16 4 $unsigned
if ($LASTEXITCODE -ne 0) { throw 'The unsigned APK is not aligned.' }
& "$tools\apksigner.bat" sign --ks $keystore --ks-key-alias mediabrah `
  --out $signed $unsigned
if ($LASTEXITCODE -ne 0) { throw 'Signing failed.' }
& "$tools\apksigner.bat" verify --print-certs $signed
if ($LASTEXITCODE -ne 0) { throw 'Signature verification failed.' }

$hash = (Get-FileHash $signed -Algorithm SHA256).Hash.ToLowerInvariant()
"$hash  $(Split-Path -Leaf $signed)" | Set-Content "$signed.sha256" -Encoding ASCII
```

Attach the signed APK and its `.sha256` file to the GitHub Release. A
production-signed APK cannot update a debug- or profile-signed install in place.
Back up your media and library data before uninstalling a testing build.

If the signing password was saved in `mediabrah-release.password.dpapi`, the
same Windows user on the same machine can recover it locally:

```powershell
$passwordFile = Join-Path $env:USERPROFILE 'MediaBrah-keys\mediabrah-release.password.dpapi'
$secret = ConvertTo-SecureString ((Get-Content -LiteralPath $passwordFile -Raw).Trim())
[System.Net.NetworkCredential]::new('', $secret).Password
```

Run this privately: it displays the password. Save the password in a password
manager and back up the keystore separately before distributing the APK. The
encrypted password file alone is not a portable backup.

## Sign future builds with Gradle

Use the existing upload key for an app already enrolled in Play App Signing.
For a new Play app, [create an upload key](https://docs.flutter.dev/deployment/android#create-an-upload-keystore).
For GitHub APKs, configure the direct-distribution signing key instead.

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
