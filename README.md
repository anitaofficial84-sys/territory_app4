# TERRITORY

Android fitness app built with Flutter. You record runs and walks with GPS, sync daily steps and calories from Health Connect, and get insights on your progress. Current version: **0.7.0+17**.

The original idea was a Strava-style game where the places you run become territory. Since v0.5.0 the app is **fitness-first** and the territory game layer (hex capture, XP, coins) is switched off with the flag `gameConceptEnabled`. The territory code is still in the repo.

## What works today
- Map of your position (OpenStreetMap tiles via `flutter_map`)
- Activity recording with GPS smoothing, accuracy filter (<= 30 m), speed-outlier rejection and jitter filtering
- Foreground service so recording continues with the screen locked
- Auto-pause when standing still (resumes on movement), manual pause/resume
- Activity history, activity detail screen and profile
- Sign in with email or Google (Firebase Auth), logout, and in-app **Delete account**
- Health Connect sync for steps, active calories and resting heart rate
- Insights tab: daily totals, 7-day performance, path suggestion and challenges (free)
- Insights tools, all free: advanced stats (best 1/5/10 km, weekly pace trend, longest run), custom 7-day goal, CSV/GPX export, shareable weekly summary, 30- and 90-day performance windows, and a daily plan (push / maintain / recover, with a soreness check-in)
- Strength Tracker for recording strength workouts and sets
- Exercise Library with a searchable built-in catalogue
- Custom exercises: create, edit and delete from the Strength Tracker picker

## Known limitations
- The hex grid is a custom grid on a Mercator plane (`lib/hex_grid.dart`), not Uber H3.
- Resting heart rate needs a watch/band app that writes it to Health Connect.
- Activity data and the daily plan inputs are stored on the phone (`shared_preferences`). Firebase is used for sign-in.
- Foreground-service tracking is untested on many phones; Xiaomi/Oppo etc. may need battery optimisation turned off.
- Follow the OpenStreetMap tile usage policy before any public launch.
- Custom exercises are device-local only and are not backed up to cloud.
- Workout Player engine is merged to `main`; persistence integration is pending (2A.4), and Strength Tracker launch integration is not yet present. The Player is not yet available as an end-to-end workout flow.

## Layout
```
lib/            app code (main.dart, home_screen.dart, gps_engine.dart, health_sync.dart, billing.dart, pro*.dart, ...)
lib/security/   data integrity helpers
lib/pro_engine/ Today's plan coach engine
test/           unit tests
android/app/src/main/AndroidManifest.xml   permissions (location, foreground service, notifications)
.github/workflows/build.yml                CI: analyze, test, build release APK
CHANGELOG.md    release notes
```
Only the manifest lives in `android/`; CI generates the rest of the Android project with `flutter create`.

## Build the APK without a computer
The **Build APK** workflow runs on every push and pull request to `main`, and can also be started from GitHub -> Actions -> **Build APK** -> *Run workflow*. It analyzes, tests and builds a release APK. When it finishes, download the
`territory-apk-<n>` artifact, unzip it and install `app-release.apk`. If a build fails, download
the `build-log` artifact.

The release build is signed with a permanent keystore. These repository secrets must exist or the build fails: `ANDROID_KEYSTORE_B64`, `ANDROID_KEYSTORE_PASSWORD`, `ANDROID_KEY_ALIAS`, `ANDROID_KEY_PASSWORD`.

## Run on a computer
```bash
cp android/app/src/main/AndroidManifest.xml /tmp/AndroidManifest.xml
flutter create . --platforms=android --project-name territory_app --org com.territory
cp /tmp/AndroidManifest.xml android/app/src/main/AndroidManifest.xml
flutter pub get
flutter run
```
Sign-in uses Firebase (`lib/firebase_options.dart` and `android/app/google-services.json`). The CI step "Prepare Android project" also patches the generated Gradle files for the Firebase plugin and sets the application id to `com.territory`; a local `flutter run` may need the same changes (not verified locally).
