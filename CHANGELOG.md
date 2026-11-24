# Changelog

## 0.6.0+16
- Google Play Billing for Territory Pro (needs the `territory_pro_monthly` subscription in Play Console).
- Pro tools: advanced stats (best 1/5/10 km, weekly pace, longest run), custom 7-day goal, CSV/GPX export, shareable weekly summary.

## 0.5.1+15
- Health Connect: steps and active calories sync into daily totals (Android). Recordings remain the source for distance/time.

## 0.5.0+14
- Fitness-first release: territory game layer (hex capture, XP, coins) switched off (flag: gameConceptEnabled).
- Insights tab: today, 7/30/90d performance, path suggestion, challenges.
- Territory Pro screen (Ã¢ÂÂ¹599/month; Google Play billing not configured yet).
- Phase 2 daily aggregation now preserves steps/calories (Health Connect ready).

## 0.4.4+13
- Show persisted Territory XP on the tracking screen.
- Reduce GPS altitude noise counted as elevation gain.
- Auto-pause now resumes automatically when movement is detected.
- Manual pause/resume behavior remains unchanged.

## 0.4.3+12
- Fixed build-breaking Dart syntax errors.
- Fixed resume-after-pause distance and max-speed contamination.
- Improved location status updates.
- Moved Flutter source to repository root layout and cleaned obsolete zip/patch files.
