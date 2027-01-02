# Phase 4 — Wave 3: Progressive Overload Intelligence

## Scope
Wave 3 extends Territory's existing Workout / ExerciseEntry / StrengthSet history. It does not create a parallel workout database or replace existing PR calculations.

## Data integrity
- Workout Player summary saves completed sets into the existing WorkoutStore using the stable session ID.
- Skipped and unattempted exercises are omitted; sessions with zero completed working sets are not saved.
- Warm-up sets remain in history but are excluded from working-set volume and progression analysis.
- Local save is authoritative; cloud sync remains best-effort and cannot invalidate local history.

## Exercise progress
- ExerciseProgressionInsight builds chronological history from actual saved workouts.
- The progress screen shows working-set count, best working-set load/reps, working-set volume, optional RPE and existing personal records.
- The same progress screen is reachable from Strength personal records and the Workout Planner.

## Suggestion rules
- Fewer than three recorded sessions: insufficient data; no progression suggestion.
- Missing RPE: hold steady and encourage effort-rating capture rather than guessing.
- Latest average RPE >= 9: recommend a comfortable recovery-focused next session.
- Two latest sessions at the same best working-set load, both average RPE <= 7, with stable/improving reps: offer an optional gradual progression review.
- Suggestions never change a plan automatically, never prescribe max-effort testing, and remain user-controlled.

## Boundaries
- RPE is optional; no synthetic values are inserted into strength history.
- Estimated 1RM remains an estimate, not a tested maximum.
- The feature is a training log insight, not a medical assessment.
- This wave does not claim sleep-based or full readiness analysis for strength sessions.
