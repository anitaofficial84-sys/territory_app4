# Workout Player — Feature Documentation

**Status:** Phase 2 in progress  
**Last updated:** 2026-12-14

## 2A.4 — Automatic local save and cloud handoff

### Save behaviour

When the Player enters its summary state, `PlayerScreen` maps completed sets
into the existing `Workout` / `ExerciseEntry` / `StrengthSet` model and saves
through `WorkoutStore.save()`. The existing `sessionId` is reused as
`Workout.id`, so a retry replaces the same record rather than creating a
duplicate. The Strength screen reloads local history after the Player closes.

Only exercises with at least one completed set are included. Skipped and
unattempted exercises with no completed sets remain visible in the Player
summary but are omitted from saved history. If the session has zero completed
sets, no empty workout is written and the summary explains why.

### Failure and retry

Local save is the success boundary. A successful `WorkoutStore.save()` changes
`SaveState` to `saved`; a thrown local write changes it back to `notSaved` and
shows a retry action. The user may leave the summary, but the UI never reports
local success before the write completes.

### Cloud backup

After local success, `WorkoutSync.pushWorkout()` is handed the saved workout
as a separate best-effort operation. Its current implementation queues the
Firestore write and updates `SyncTracker` asynchronously; returning from the
method is not proof that the server has confirmed the upload. A cloud failure
does not roll back or hide the local workout.

### Known limitations

- Process-death recovery for an in-progress Player session is not included in
  this save integration.
- Cloud upload confirmation remains represented by the existing sync tracker,
  not by the local `SaveState` shown in the Player summary.

## 2B.1 — Timer Service

### Overview

`TimerService` drives the workout player's rest countdown. It calls
`WorkoutSessionController.tick()` at a fixed 250ms interval, which
triggers `notifyListeners()` on the controller when the rest deadline
has passed. The absolute `restEndsAt` deadline in `WorkoutSession`
remains the source of truth — the timer is a UI refresh mechanism,
not the clock itself.

### Round-up countdown display

Rest countdown uses `ceil()` rounding on remaining seconds:

| Remaining | Display |
|-----------|---------|
| 0.001s    | 1s      |
| 0.5s      | 1s      |
| 1.0s      | 1s      |
| 0.0s      | 0s      |

**Rationale:** showing "0s" while the timer still has a fractional
second remaining is misleading. `ceil()` ensures "0s" appears only
when the deadline has truly passed.

### Fake-clock testing policy

Every test that asserts on countdown text or deadline-driven state
transitions MUST inject a fixed clock via
`_activeController(now: () => DateTime(2026, 1, 1))`. Failure to do
so caused the Build #304 failure (T7 flakiness — wall-clock reads
during test execution produced off-by-one-second assertions).

### Known limitations (v1)

- **Foreground only.** Dart `Timer.periodic` may be suspended when the
  app is backgrounded. On foreground return, the controller recalculates
  remaining time from the absolute deadline, so the countdown is correct
  on resume — but it does not run continuously in the background.
- **No local notifications.** Rest-complete alerts while backgrounded
  are Phase 2B.2 scope.
- **No wakelock.** The screen may auto-off during rest. Phase 2B.3 scope.
- **No process-death recovery.** If the OS kills the app during rest,
  the session is lost. Deferred to v1.1.

### Ownership

`PlayerScreen` creates a `TimerService` in `initState` and disposes it
in `dispose`. Tests may inject a custom instance via
`PlayerScreen.timerService`; the screen still owns disposal in all
cases. `TimerService.dispose()` is idempotent.

### Integration contract

| Signal | Source | Destination |
|--------|--------|-------------|
| Timer start | Controller status → `resting` | `PlayerScreen._syncTimer` → `TimerService.start()` |
| Timer stop | Controller status ≠ `resting` | `PlayerScreen._syncTimer` → `TimerService.stop()` |
| Countdown value | `WorkoutSessionController.remainingRest` | `RestingView` rebuild via `ListenableBuilder` |
| Deadline advance | `TimerService` tick → `controller.tick()` | `WorkoutSessionController` transitions resting→active |
