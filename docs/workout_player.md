# Workout Player

## 1. Current implementation status

Status verified 19 December 2026 at main commit:
`2c06cd86e8c88890562148deba6672c8163827bd`

The Workout Player session engine has been merged into `main`.

The merged engine includes:

- Workout session state and controller.
- Exercise selection screen.
- Active, paused, resting and summary views.
- Timer service for rest intervals.
- Session and completed-set models.

The following integration work is still pending:

- Saving a completed Player session into the existing workout history.
- Automatic local persistence when Summary opens.
- Cloud sync integration after successful local save.
- Launching the Player from the Strength Tracker.

The Summary screen currently displays a disabled
`Save Workout (coming in 2A.4)` action.

Therefore, the engine is merged, but the complete Player workout
flow is not yet available as an end-to-end user feature.

## 2. Scope and authorization

2A.4 covers Workout Player save/persistence integration.

The architecture and acceptance contract below are frozen.
Documentation approval does not authorize implementation.

Implementation requires a separate explicit GO decision after
the documentation has been applied and verified on `main`.

No parallel workout-history database is permitted.
The existing `Workout`, `ExerciseEntry`, `StrengthSet` and
`WorkoutStore` remain the history system.

### Legacy branch — do not merge

The branch `feature/workout-player-phase2` was found to be
diverged from `main` (19 commits ahead, 15 commits behind as
of the 19 December 2026 audit). Its last inspected commit
reverted an automatic-save attempt. The clean engine extraction
from PR #64 is already merged into `main`.

Do not merge `feature/workout-player-phase2` into `main`.
Treat this branch as superseded and archive it.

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

A dedicated workout wakelock guarantee is not included in 2A.4.
Users should not assume an in-progress session will survive
every screen-off or background scenario.

This will be addressed in a future phase.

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
- Dedicated wakelock/background behavior, with device testing.
- Cloud sync retry queue and automatic/manual retry mechanism.

These items must receive their own scope and acceptance review
before implementation.

## 10. Implementation-time verification checklist

Before implementing 2A.4, verify:

- `WorkoutStore.save()` exception and replacement behavior.
- `WorkoutSync.pushWorkout()` completion and failure semantics.
- SummaryView binding and retry behavior.
- Mapping of completed sets into existing history models.
- Duplicate-ID and retry idempotency.
- Empty-session no-save behavior.
- Skipped/unattempted exercise omission.
- Existing PR calculations and historical grouping compatibility.
- Local save failure and cloud failure independence.
- When 2A.4 is implemented and its release notes are prepared,
  rename the planned `CHANGELOG.md` section to the actual release
  version and move the entry into that release section.

The frozen acceptance plan also requires tests for mapping,
partial/early finish, storage failure/retry, SaveState,
history visibility, restart persistence and cloud failure.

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
