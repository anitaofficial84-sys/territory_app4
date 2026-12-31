# Changelog

## Planned — 2A.4 (not yet implemented)

### Workout Player persistence — limitations when 2A.4 ships

These limitations apply **only when** Workout Player persistence
(2A.4) is implemented:

- An in-progress workout may be lost if Android terminates the
  app process before the workout is saved. Process-death recovery
  is deferred to Phase 2.
- Screen-off/background behavior is not yet protected by a
  dedicated workout wakelock guarantee. This will be addressed
  in a future phase.

## Unreleased
- Home: the Achievements card title no longer truncates; the Performance Path challenge row now reads like the Insights challenges (for example 1 / 5 days) instead of a second percentage.
- Recordings under 50 m: Finish asks before saving them, and they are not counted in Home stats, streak, Last Activity or the consistency score. Older short recordings stop counting too.
- Map: if OpenStreetMap tiles fail, CARTO tiles are used as a fallback, and a small banner shows the tile error so a blank map can be diagnosed.
- GPS: moving time no longer collapses on stop-start fixes (a short flicker is credited once movement is confirmed), gap bridging survives the same flicker, and max speed is a short median so one GPS spike cannot set it.
- GPS: the tracker status line shows why fixes were dropped (low accuracy, jumps, no-fix gaps) to make field runs diagnosable.
- Activity replay: pace is smoothed over at least 45 s and 100 m, so the chart no longer swings on GPS noise.
- Everything that was Pro is now free and lives directly on the Insights tab: advanced stats, custom goal, export, weekly summary, 30/90-day windows and Today's plan.
- Removed the Territory Pro screen, the paywall lock icons and the Profile entry. The old billing code is kept but no longer used.
- Today's plan now looks at your 7-day goal. A goal can hold the plan back (goal already reached) but never makes it harder.
- Shows "Building baseline" until there is enough history, instead of a normal-looking plan.
- After a break of 10+ days the plan eases you back in. Confidence is capped when only a few sessions are recorded.

## 0.7.0+17
- Today's plan: a daily push, maintain or recover suggestion based on your own data (Pro).
- Soreness check-in (1-5) on Today's plan, stored on this device for 60 days. A soreness of 5 turns Push into Maintain.
- Resting heart rate (last 28 days) from Health Connect now feeds recovery. It needs a watch/band app that writes resting HR to Health Connect.
- Profile: Delete account (removes your Firebase account and clears data on this device).
- New Health Connect permission: resting heart rate, asked when you tap Connect. Steps and calories sync is unchanged and is not affected if the heart-rate read fails.

## 0.6.0+16
- Google Play Billing for Territory Pro (needs the `territory_pro_monthly` subscription in Play Console).
- Pro tools: advanced stats (best 1/5/10 km, weekly pace, longest run), custom 7-day goal, CSV/GPX export, shareable weekly summary.

## 0.5.1+15
- Health Connect: steps and active calories sync into daily totals (Android). Recordings remain the source for distance/time.

## 0.5.0+14
- Fitness-first release: territory game layer (hex capture, XP, coins) switched off (flag: gameConceptEnabled).
- Insights tab: today, 7/30/90d performance, path suggestion, challenges.
- Territory Pro screen (₹599/month; Google Play billing not configured yet).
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
