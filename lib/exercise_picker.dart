import 'package:flutter/material.dart';

import 'exercise.dart';
import 'exercise_catalogue.dart';
import 'exercise_lookup.dart';
import 'strength_models.dart';

/// Searchable catalogue picker. The caller owns the modal route and closes it
/// from [onSelected] when an exercise is chosen.
class ExercisePicker extends StatefulWidget {
  const ExercisePicker({
    super.key,
    required this.onSelected,
    this.initialQuery,
    this.customExercises = const [],
  });

  final ValueChanged<Exercise> onSelected;
  final String? initialQuery;
  final List<Exercise> customExercises;

  @override
  State<ExercisePicker> createState() => _ExercisePickerState();
}

class _ExercisePickerState extends State<ExercisePicker> {
  late final TextEditingController _query;
  late final FocusNode _focusNode;
  MuscleGroup? _selectedFilter;

  @override
  void initState() {
    super.initState();
    _query = TextEditingController(text: widget.initialQuery ?? '');
    _focusNode = FocusNode();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _focusode.requestFocus();
    });
  }

  @override
  void dispose() {
    _query.dispose();
    _focusNode.dispose();
    super.dispose();
  }

  String _normalise(String value) => normalizeExerciseName(value);

  String _muscleLabel(MuscleGroup muscle) {
    switch (muscle) {
      case MuscleGroup.fullBody:
        return 'Full body';
      default:
        final words = muscle.name.replaceAllMapped(
          RegExp(r'[A-Z]'),
          (match) => ' ${match.group(0)}',
        );
        return '${words[0].toUpperCase()}${words.substring(1)}';
    }
  }

  String _equipmentLabel(Equipment equipment) {
    switch (equipment) {
      case Equipment.bodyweight:
        return 'Bodyweight';
      case Equipment.kettlebell:
        return 'Kettlebell';
      default:
        return '${equipment.name[0].toUpperCase()}${equipment.name.substring(1)}';
    }
  }

  List<Exercise> _results(String rawQuery) {
    final query = _normalise(rawQuery);

    // Empty query + All filter keeps the existing instruction state.
    if (query.isEmpty && _selectedFilter == null) return const [];

    // Empty query + a selected muscle browses that muscle's catalogue.
    if (query.isEmpty && _selectedFilter != null) {
      return <Exercise>[
        ...kBuiltinExercises.where((e) => e.primaryMuscle == _selectedFilter),
        ...widget.customExercises.where((e) => e.primaryMuscle == _selectedFilter),
      ];
    }

    bool matchesFilter(Exercise exercise) =>
        _selectedFilter == null || exercise.primaryMuscle == _selectedFilter;

    final exact = findExerciseByQuery(rawQuery);
    final customExact = widget.customExercises.where((exercise) {
      return _normalise(exercise.name) == query ||
          exercise.aliases.any((alias) => _normalise(alias) == query);
    }).toList();
    final candidates = <Exercise>[
      ...kBuiltinExercises.where((exercise) {
