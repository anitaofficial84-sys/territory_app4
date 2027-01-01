# Workout Player

## 1. Current implementation status

Status verified 1 January 2027 against `main` commit
`eb41b90fae9781ba9d18be5429835ba69bcc269d`.

- **2A.4 persistence:** merged in PR #80. Completed Player sets are
  saved through the existing workout history store; cloud sync remains
  best-effort after local save.
- **2B.1 rest timer:** `TimerService` is present on `main` and drives
  the controller's absolute rest deadline.
- **2B.2 rest notifications:** merged in PR #81. GitHub Actions passed
  on the merge candidate and Android phone testing was confirmed by the user.
- **2B.3 screen wakelock:** implementation is in progress on
  `feature/workout-player-2b3-wakelock`; CI and device QA are pending.

No parallel workout-history database is used. The existing `Workout`,
`ExerciseEntry`, `StrengthSet` and `WorkoutStore` remain the history system.

## 2. Phase 2B.2 — Rest-complete notifications

### Intended behavior

- Schedule one local Android notification for the current rest deadline.
- Use the device's IANA timezone; do not interpret local rest deadlines as UTC.
- Replace an older pending rest notification when a newer rest begins.
- Cancel the notification when the user skips rest, pauses, the rest
  deadline is reached in the foreground, or the workout exits/completes.
- When a paused rest resumes, schedule only the remaining rest duration.
- Request notification permission when a rest notification is first needed.
  If permission is denied or the notification platform fails, the workout
  timer and workout saving continue normally.
- Keep notifications local-only; no Firebase or cloud notification service.

### Android delivery and permission boundaries

The app requests the standard Android notification permission on Android
13+ when notifications are disabled. It does not request exact-alarm special
access. Rest notifications use `inexactAllowWhileIdle`, so Android Doze,
manufacturer battery policies, notification settings, or force-stop behavior
may delay or suppress delivery. A notification is a reminder, not the source
of truth for the rest timer; the controller's absolute deadline remains the
source of truth.

`RECEIVE_BOOT_COMPLETED` and the plugin's boot receiver are configured so
pending scheduled notifications can be restored after a device reboot.
This does not add in-progress workout recovery; that remains a separate Phase 2 task.

### Architecture and tests

`RestNotificationService` serializes schedule/cancel operations and ignores
stale queued schedules. `WorkoutSessionController` owns lifecycle decisions;
the platform driver only schedules or cancels the fixed local notification.
Scheduling failures are caught and must not block workout progression.

The branch adds controller tests for schedule, skip, pause/resume, natural
expiry and scheduling failure, plus service tests for stale-request ordering
and cancellation ordering. CI and device results must be recorded before merge.

### Legacy branch — do not merge

`feature/workout-player-phase2` is superseded and divergent. Do not merge it
or use it as the base for new work. The active source of truth is `main`.


## 2B.3 — Workout screen wakelock

### Intended behavior

- Keep the display awake while a workout is active or resting in the foreground.
- Release the screen wakelock when the user pauses, finishes, discards, or exits
  the workout; normal Android screen timeout behavior then resumes.
- Reacquire the wakelock when a paused workout resumes.
- Use `wakelock_plus` as a screen-only implementation. It does not keep the CPU
  awake in the background, does not promise background workout execution, and
  does not request special Android permissions.
- Treat platform failures as non-fatal: workout progression and local saving
  must continue even if enabling or disabling the wakelock fails.

### Architecture and tests

`ScreenWakelockService` adapts `wakelock_plus` to the controller's injectable
wakelock contract. `WorkoutSessionController` owns acquire/release decisions:
acquire on session start and resume, release on pause and terminal cleanup.
Unit tests cover service delegation, lifecycle transitions, and failure safety.
Android device testing is required before merge to verify timeout suppression
and restoration on pause/finish.

## 3. Frozen 2A.4 save contract

1. Automatically attempt local save when the Summary opens.
2. Show a visible retry action if local saving fails.
3. Retain the Player session after local save failure.
4. Save only exercises that contain at least one completed set.
5. Omit skipped and unattempted exercises from saved
   `Workout.exercises`.
6. Keep skipped/unattempted details in `WorkoutSession` and
   the Summary only.
7. Do not save an empty workout when there are zero valid
   completed sets; show an appropriate message instead.
8. Reuse the existing `sessionId` as the saved Workout ID.
9. Reuse the existing `WorkoutStore` and `Workout` schema.
10. Keep local save and cloud sync as separate operations.
11. Attempt cloud sync only after successful local save.
12. A cloud sync failure must not delete or invalidate local
    workout history.

## 4. SaveState contract

The existing SaveState states are:

- `notSaved`
- `saving`
- `saved`

Allowed transitions:

`notSaved -> saving -> saved`

On a failed save:

`notSaved -> saving -> notSaved`

Retry starts again from `notSaved`.

Other transitions are no-ops. `notSaved` serves dual purpose as
both initial state and post-failure state; a separate `failed`
state is not part of the current contract.

## 5. Cloud sync boundary — C2

Cloud sync is attempted only after successful local save.

Cloud sync failure does not delete or invalidate local history.

A retry queue and automatic/manual retry mechanism are
explicitly out of scope for 2A.4 and deferred to Phase 2.

The implementation must verify the actual completion/error
semantics of `WorkoutSync.pushWorkout()` before relying on it.

**No cloud backup guarantee**: `WorkoutSync.pushWorkout()` is
attempted opportunistically after local save. Cloud durability,
cross-device sync, and server-side backup are not guarantees of
2A.4. Users must not assume workout history is backed up.

## 6. Existing Workout schema mapping — C6

2A.4 reuses the existing Workout schema without adding fields.

| Player information | 2A.4 history behavior |
|---|---|
| Exercise display name | Preserved as exercise name |
| Completed sets | Preserved |
| Reps | Preserved |
| Weight | Preserved |
| RPE | Preserved |
| Warmup flag | Preserved |
| Exercise order | Preserved |
| Set number | Implied by completed-set list order (represents sequence of completed sets, not original planned set number if user skipped sets) |
| `restBetweenSets` | Not persisted |
| `restBetweenExercises` | Not persisted |
| `exerciseId` | Not persisted; history remains name-based |
| `plannedSets` | Dropped; only completed sets are saved |

No schema field is added for these omissions in 2A.4.
No JSON workaround or note-field encoding is permitted.

The inspected Player session model and existing Workout schema
do not contain a tempo field; no tempo mapping is defined.

## 7. ID and history compatibility

The current manual workout ID generator uses the `w` prefix.
The Player session ID generator uses the `session_` prefix.

The source audit found these generated namespaces distinct.

`WorkoutStore.save()` replaces a stored workout with the same ID.
The Player `sessionId` must therefore be reused consistently
for idempotent saving; do not generate a new history ID on retry.

This is a source-generator audit, not a verification of every
legacy workout record on every user device.

## 8. Known limitations for the 2A.4 release

### Process death

An in-progress workout may be lost if Android terminates the
app process before the workout is saved.

Process-death recovery is deferred to Phase 2.

### Screen-off and background behavior

The 2B.3 screen wakelock is intended to prevent automatic display sleep while
the workout Player is active/resting in the foreground. It does not keep the
CPU awake in the background and does not provide process-death recovery. These
behaviors require separate testing and recovery work.

## 9. Phase 2 technical debt

The following items are explicitly deferred:

### Exercise catalogue linkage

- Add optional `Workout.exerciseId` with a null default and
  backward-compatible handling.
- Preserve catalogue linkage for future Player history.
- Address historical name resolution when a custom exercise
  is renamed.
- Enable reliable muscle-group analytics and catalogue metadata
  lookup from saved workout history.
- Support catalogue-based form guidance from historical entries.

### Rest settings

- Persist `restBetweenSets`.
- Persist `restBetweenExercises`.

### Reliability and sync

- Process-death recovery for in-progress sessions.
- Cloud sync retry queue and automatic/manual retry mechanism.

These items must receive their own scope and acceptance review
before implementation.

## 10. 2A.4 verification record

2A.4 was implemented and merged in PR #80. The verified contract includes:

- Mapping completed Player sets into the existing workout history models.
- Duplicate-ID retry idempotency and empty-session no-save behavior.
- Skipped/unattempted exercise omission.
- Local save failure/retry and cloud failure independence.
- Summary auto-save and history persistence after app restart.

The post-merge main workflow completed Firestore Emulator contract tests,
Flutter Analyze, Flutter Tests, release APK build, APK signing verification,
artifact upload and GitHub Release publishing. The user also confirmed on
an Android device that Summary auto-save, Strength Tracker history visibility,
and force-close/reopen history persistence worked.

The 2B.2 validation is recorded in the current status above. The 2B.3
implementation and device validation remain tracked separately.

## 11. Historical source note

This document is a reconciled replacement created against the
current main engine status. It is not a byte-for-byte restoration
of a file from the 14 December audit ZIP.

Historical contract references:

- `04_REMAINING_WORK_ROADMAP.md` — Workout Player save/persistence
  design and roadmap.
- `06_FROZEN_DECISIONS.md` — frozen Save/Persistence Design v2
  and implementation authorization boundary.

The 14 December audit ZIP contains these audit documents but
does not contain `docs/workout_player.md`.
