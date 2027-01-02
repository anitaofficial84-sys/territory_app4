# Phase 4 — Wave 2: Smart Workout Planner

## Goal
Turn the saved Personal Training Profile into a local weekly workout plan and connect planned sessions to the existing Workout Player. Extend the current exercise catalogue, strength session flow and coaching engine; do not create a second player or paid AI dependency.

## Step-by-step implementation
1. Planner domain and persistence: versioned plan/session/exercise models; generate only on selected weekdays; use saved goal, experience, session duration and equipment; safely ignore corrupt/unsupported stored plans.
2. Weekly planner screen: show planned days, exercise suggestions, sets/reps and profile context; regenerate after profile changes; support empty schedule and unavailable-equipment states.
3. Exercise editing and replacement: reuse Exercise Library IDs and filters; add/remove/replace without rewriting historical workouts; validate session size and equipment.
4. Workout Player handoff: pass planned exercise IDs/configuration into the existing player selection flow; preserve custom exercises, timer, rest, persistence and summary.
5. Plan history and adaptation: save plan versions and restore earlier plans; use completed workout records and coach/recovery signals only when data exists; never fabricate history or auto-increase load from missing data.
6. Verification: unit/widget tests, full Flutter analyze/test and signed APK CI; phone QA for generation, persistence, profile changes, regeneration and starting a planned session.

## Safety and data rules
No weight-loss targeting or body-shape promises. No aggressive automatic progression. User reviews a plan before starting. All plan data remains local; no paid API or cloud sync is introduced.

## Current implementation slice
Step 1 and an initial planner screen are implemented. Exercise editing, exact planned-session handoff, plan history and full QA remain open work in this wave.
