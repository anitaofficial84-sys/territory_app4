# Phase 4 — Wave 2: Smart Workout Planner

## Goal
Turn the saved Personal Training Profile into a local weekly workout plan and connect planned sessions to the existing Workout Player. Extend the current exercise catalogue, strength session flow and coaching engine; do not create a second player or paid AI dependency.

## Step-by-step implementation
1. Planner domain and persistence: versioned plan/session/exercise models; generate only on selected weekdays; use saved goal, experience, session duration and equipment; safely ignore corrupt/unsupported stored plans.
2. Weekly planner screen: show planned days, exercise suggestions, sets/reps and profile context; regenerate after profile changes; support empty schedule and unavailable-equipment states.
3. Exercise editing and replacement: reuse Exercise Library IDs and filters; add/remove/replace without rewriting historical workouts; validate session size and equipment.
4. Workout Player handoff: pass planned exercise IDs/configuration into the existing player selection flow; preserve custom exercises, timer, rest, persistence and summary.
5. Plan history and safe adaptation boundary: save plan versions and restore earlier plans; keep plan generation grounded in saved profile/catalogue data. Completed-workout progression and recovery-aware adaptation are intentionally handed to Phase 4 Wave 3/4, where those signals are implemented and verified; never fabricate history or auto-increase load from missing data.
6. Verification: unit/widget tests, full Flutter analyze/test and signed APK CI; phone QA for generation, persistence, profile changes, regeneration and starting a planned session.

## Safety and data rules
No weight-loss targeting or body-shape promises. No aggressive automatic progression. User reviews a plan before starting. All plan data remains local; no paid API or cloud sync is introduced.

## Wave 2 completion criteria
- Equipment and goal constraints are enforced; unavailable combinations are surfaced instead of silently substituting unrelated exercises.
- Session exercise count scales with the selected session duration and is capped.
- Add, replace, edit and remove operations preserve exercise IDs and reject duplicate IDs.
- Plan history skips corrupt snapshots without discarding valid entries.
- Planned sessions seed the existing Workout Player with IDs, sets, reps and rest configuration.
- Automated CI and phone QA verify the complete flow.

Progression based on completed-workout records and recovery signals is deferred to Wave 3/4; this is an explicit dependency boundary, not a Wave 2 claim.
