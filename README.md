# TERRITORY

Android prototype of a Strava-style running app where the places you run become territory.
Built with Flutter.

## What works today
- Map of your position (OpenStreetMap tiles via `flutter_map`)
- Activity recording with GPS smoothing, accuracy filter (<= 30 m) and speed-outlier rejection
- Foreground service so recording continues with the screen locked
- Auto-pause when standing still, manual pause/resume
- Hex-grid territory: cells you run through are claimed and stored on the phone
- Activity history, activity detail screen, simple profile

## Known limitations
- Grid is a custom hex grid on a Mercator plane (`lib/hex_grid.dart`), not Uber H3.
- XP shown on the map screen is a placeholder (always 0); coins/XP are only computed when an activity is saved.
- Everything is stored locally (`shared_preferences`); no accounts, cloud sync or social features yet.
- Foreground-service tracking is untested on many phones; Xiaomi/Oppo etc. may need battery optimisation turned off.
- Follow the OpenStreetMap tile usage policy before any public launch.

## Layout
```
lib/            app code (main.dart, home_screen.dart, activity_model.dart, gps_smoother.dart, hex_grid.dart)
test/           unit tests
android/app/src/main/AndroidManifest.xml   permissions (location, foreground service, notifications)
.github/workflows/build.yml                CI: analyze, test, build release APK
```
Only the manifest lives in `android/`; CI generates the rest of the Android project with `flutter create`.

## Build the APK without a computer
GitHub -> Actions -> **Build APK** -> *Run workflow*. When it finishes, download the
`territory-apk-<n>` artifact, unzip it and install `app-release.apk`. If a build fails, download
the `build-log` artifact.

## Run on a computer
```bash
cp android/app/src/main/AndroidManifest.xml /tmp/AndroidManifest.xml
flutter create . --platforms=android --project-name territory_app --org com.territory
cp /tmp/AndroidManifest.xml android/app/src/main/AndroidManifest.xml
flutter pub get
flutter run
```
