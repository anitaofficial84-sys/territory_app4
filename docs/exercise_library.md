# Exercise Library — Custom Exercises

## 1. Overview

Territory's Exercise Library provides a searchable catalogue of built-in exercises and supports user-created custom exercises inside Strength Tracker.

Users can create, edit and delete custom exercises from the Strength Tracker exercise picker.

Custom exercises are stored locally on the device and are scoped by the current user identity.

## 2. User workflow

### Create
1. Open Strength Tracker.
2. Open the exercise picker.
3. Select **Add custom exercise**.
4. Enter the exercise name.
5. Select a primary muscle group.
6. Select equipment.
7. Save the exercise.

After a successful save, the picker reloads its custom exercise list.

### Edit
1. Find a custom exercise in the picker.
2. Select Edit.
3. Change its name, primary muscle group or equipment.
4. Save.

Editing retains the existing exercise ID, secondary muscle groups and aliases.

### Delete
1. Select Delete on a custom exercise.
2. Review the confirmation dialog.
3. Cancel to keep the exercise, or confirm to remove it.

Deletion removes the exercise from the custom catalogue. It does not rewrite historical workout records.

## 3. Fields and validation

User-editable fields:

- Exercise name
- Primary muscle group
- Equipment

Validation rejects:
- Empty or whitespace-only names.
- Names matching a built-in exercise or its lookup alias.
- Duplicate custom exercise names.

Custom-name comparison uses normalized names, so case and repeated whitespace do not create separate entries.

When editing, the current exercise's own ID is excluded from **custom-name duplicate checks**. Built-in name and alias collision rejection still applies during edits.

New custom exercises start with empty secondary-muscle and alias collections. Existing values are preserved during edits.

## 4. Local storage

Custom exercises are stored in a JSON file:

`<application-support>/<encoded-user-id>/custom_exercises.json`

The user ID is URL-component encoded before it is used as a directory name.

The JSON document contains:
- `version`: currently `1`
- `exercises`: the stored custom exercise collection

Every exercise loaded from this store is treated as custom. Saving also forces `isCustom: true`.

The store uses the application's support directory by default. A storage-directory provider can be injected for tests.

If the stored JSON file is malformed, the loader attempts to back up the damaged file and returns an empty custom exercise collection. This is a recovery behavior, not a guarantee of data preservation.

## 5. Write safety and concurrency

Writes use a temporary file with an exclusive-create attempt to avoid reusing an existing temporary filename.

The store writes and flushes the JSON data, then renames the temporary file to the target file.

If writing or renaming fails, temporary-file cleanup is attempted and the original error is rethrown.

A static per-user queue serializes in-process add, update, remove and save operations to avoid overlapping load-modify-save sequences for the same user.

This is an in-process coordination mechanism; it is not a cross-process lock.

## 6. Privacy and data handling

Custom exercise data is stored locally on the device, partitioned by the current Firebase user ID.

When no signed-in user ID is available, the store uses the `local` identity.

The custom exercise store does not implement Firestore synchronization or cross-device transfer.

The local file should be treated as device-local application data, not as a cloud backup.

## 7. Interaction with workout history

The Strength workout model stores exercise names and sets in historical workout entries.

Exercise Library IDs and aliases are not used to rewrite historical strength records.

Editing a custom exercise retains its stable Library ID. Deleting a custom exercise removes it from the picker catalogue but does not delete or rewrite saved workout history.

## 8. Current limitations and scope

- Custom exercises are device-local.
- Custom exercises do not sync across devices.
- Custom exercise data is not backed up to Firestore or any other cloud storage. Local file loss (for example, from app uninstall or manual data clear) is not recoverable from cloud.
- Signed-out use is stored under the shared `local` identity on that device.
- The custom exercise picker integration is in Strength Tracker.
- Custom exercises are also available in Workout Player when loaded from the current user's local store. They remain device-local and are not synced across devices.
- A storage failure is shown to the user; the form retains entered values so the user can retry manually.
- There is no automatic retry mechanism.

## 9. Verification

Exercise Library v1.1 Scope B verification:

- Automated CI tests: 229 passed.
- Build #322: successful release APK and signing verification.
- Physical-device QA: 8 of 8 checks passed.

Phone QA covered creation, immediate picker refresh, persistence after app restart, editing, duplicate rejection, delete confirmation, cancellation and confirmed deletion.

These results verify the tested build and scenarios; they do not imply cross-device sync or Workout Player integration.

## 10. Workout Player catalogue filtering

The Workout Player exercise-selection screen uses the same versioned built-in catalogue and now supports combined search, primary-muscle and equipment filters. The equipment filter exposes all eight equipment categories and can be cleared independently without discarding selected exercises or their set/rep/rest configuration. Workout Player now loads the current user's device-local custom exercises alongside the built-in catalogue. Custom exercises participate in text search, primary-muscle filtering and equipment filtering, and their stable IDs are retained in session records.



## 11. Exercise details

Workout Player rows expose an Exercise details action. The detail page shows the exercise name, primary muscle, equipment, secondary muscles and aliases available in the catalogue. User-created exercises are labelled Custom.

The detail page links to the existing animated form guide only when an authored guide matches the exercise ID. The current illustrated guide dataset contains three exercises; other exercises show an explicit unavailable message rather than generated or unverified technique instructions.
