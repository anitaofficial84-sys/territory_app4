# Territory changelog

## 0.4.3+12
- Fixes the build-breaking syntax error in `lib/main.dart` (missing `)` in `_top()`), which made every CI build fail since 0.4.2.
- Resume after pause no longer adds a straight-line jump to distance/speed if you moved while paused.
- Location status messages ("Location is off", "Location blocked", ...) now update the UI.
- Removed an unused `SharedPreferences.getInstance()` call in `build()`.
- Repo restructured: real Flutter source at the repo root instead of zip files; the unzip + `apply_gps_fix.py` step is gone from CI (the patch was already included in 0.4.2). The old zips remain in git history.
- CI now also runs on pull requests, uploads the APK as `territory-apk-<run number>`, and runs `flutter analyze` as an informational step.

## 0.4.2+11
- Fixes the extra class-closing brace in the app entry point.
- Converts invalid arrow-function statement blocks to valid setState block callbacks.
- Retains GPS outlier filtering and stationary auto-pause fixes.
- Preserves Territory UI and gameplay concept.

## 0.4.1+10
- GPS outlier checks now compare consecutive raw GPS fixes before smoothing.
- Rejects non-monotonic GPS timestamps.
- Prevents a rejected smoothed segment from leaving the smoother in a changed state.
- Keeps the existing Territory interface and gameplay concept unchanged.
