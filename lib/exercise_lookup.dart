import 'exercise.dart';
import 'exercise_catalogue.dart';
import 'strength_models.dart';

Map<String, Exercise>? _cachedIndex;

/// Builds the immutable built-in name/alias index on first use.
Map<String, Exercise> _getIndex() {
  final cached = _cachedIndex;
  if (cached != null) return cached;

  final index = <String, Exercise>{};
  for (final exercise in kBuiltinExercises) {
    index[normalizeExerciseName(exercise.name)] = exercise;
    for (final alias in exercise.aliases) {
      index[normalizeExerciseName(alias)] = exercise;
    }
  }

  _cachedIndex = index;
  return index;
}

/// Exact normalized lookup by display name or alias. No fuzzy matching.
Exercise? findExerciseByQuery(String rawQuery) {
  final query = normalizeExerciseName(rawQuery);
  if (query.isEmpty) return null;
  return _getIndex()[query];
}

/// Returns catalogue exercises represented by [historicalNames] that match
/// [muscle]. Primary and secondary muscle assignments are both considered.
/// Results are unique and retain catalogue order; unknown names are ignored.
List<Exercise> filterByMuscle(
  MuscleGroup muscle,
  Iterable<String> historicalNames,
) {
  final index = _getIndex();
  final matchedIds = <String>{};

  for (final historicalName in historicalNames) {
    final normalized = normalizeExerciseName(historicalName);
    if (normalized.isEmpty) continue;

    final exercise = index[normalized];
    if (exercise == null) continue;

    final matchesMuscle = exercise.primaryMuscle == muscle ||
        exercise.secondaryMuscles.contains(muscle);
    if (matchesMuscle) matchedIds.add(exercise.id);
  }

  return kBuiltinExercises
      .where((exercise) => matchedIds.contains(exercise.id))
      .toList(growable: false);
}

/// Returns distinct normalized historical names that have no catalogue match.
/// This is read-only: it never rewrites or merges historical workout records.
Set<String> findUnclassified(Iterable<String> historicalNames) {
  final index = _getIndex();
  final unclassified = <String>{};

  for (final historicalName in historicalNames) {
    final normalized = normalizeExerciseName(historicalName);
    if (normalized.isNotEmpty && !index.containsKey(normalized)) {
      unclassified.add(normalized);
    }
  }

  return unclassified;
}

/// True only when [rawQuery] exactly resolves to one catalogue exercise.
bool isValidQuery(String rawQuery) =>
    findExerciseByQuery(rawQuery) != null;
