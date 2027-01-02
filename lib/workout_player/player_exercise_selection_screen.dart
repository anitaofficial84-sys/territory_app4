import 'package:flutter/material.dart';

import '../exercise.dart';
import '../exercise_labels.dart';
import '../exercise_catalogue.dart';
import '../exercise_detail_screen.dart';
import '../exercise_guide.dart';
import '../exercise_guide_screen.dart';
import '../strength_models.dart';
import 'session_controller.dart';
import 'rest_notification_service.dart';
import 'screen_wakelock_service.dart';
import 'session_state.dart';

class SelectionConfig {
  SelectionConfig({
    required this.exerciseId,
    required this.displayName,
    this.reps = 8,
    this.sets = 3,
    this.restBetweenSets = const Duration(seconds: 90),
    this.restBetweenExercises = const Duration(seconds: 120),
  });

  final String exerciseId;
  final String displayName;
  int reps;
  int sets;
  Duration restBetweenSets;
  Duration restBetweenExercises;

  bool repsValid = true;
  bool setsValid = true;
  bool restSetsValid = true;
  bool restExsValid = true;

  bool get isValid =>
      repsValid &&
      setsValid &&
      restSetsValid &&
      restExsValid &&
      reps > 0 &&
      sets > 0 &&
      restBetweenSets >= Duration.zero &&
      restBetweenExercises >= Duration.zero;
}

class PlayerExerciseSelectionScreen extends StatefulWidget {
  const PlayerExerciseSelectionScreen({
    super.key,
    this.customExercises = const <Exercise>[],
    this.initialExercises = const <SessionExercise>[],
  });

  /// Custom exercises loaded from the current user's device-local store.
  final List<Exercise> customExercises;

  /// Optional planned session seed. Manual selection remains unchanged.
  final List<SessionExercise> initialExercises;

  @override
  State<PlayerExerciseSelectionScreen> createState() =>
      _PlayerExerciseSelectionScreenState();
}

class _PlayerExerciseSelectionScreenState
    extends State<PlayerExerciseSelectionScreen> {
  final _query = TextEditingController();
  final _selected = <String, SelectionConfig>{};
  MuscleGroup? _muscleFilter;
  Equipment? _equipmentFilter;

  @override
  void initState() {
    super.initState();
    for (final item in widget.initialExercises) {
      _selected[item.exerciseId] = SelectionConfig(
        exerciseId: item.exerciseId,
        displayName: item.displayName,
        reps: item.targetReps,
        sets: item.plannedSets,
        restBetweenSets: item.restBetweenSets,
        restBetweenExercises: item.restBetweenExercises,
      );
    }
  }

  @override
  void dispose() {
    _query.dispose();
    super.dispose();
  }

  List<Exercise> _visibleExercises() {
    final raw = _query.text;
    final normalized = normalizeExerciseName(raw);

    Iterable<Exercise> source = <Exercise>[
      ...kBuiltinExercises,
      ...widget.customExercises,
    ];
    if (_muscleFilter != null) {
      source = source.where((e) =>
          e.primaryMuscle == _muscleFilter ||
          e.secondaryMuscles.contains(_muscleFilter));
    }
    if (_equipmentFilter != null) {
      source = source.where((e) => e.equipment == _equipmentFilter);
    }

    if (normalized.isEmpty) {
      return source.toList();
    }

    return source.where((e) {
      if (normalizeExerciseName(e.name).contains(normalized)) return true;
      return e.aliases
          .any((a) => normalizeExerciseName(a).contains(normalized));
    }).toList();
  }

  void _openDetails(Exercise exercise) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => ExerciseDetailScreen(exercise: exercise),
      ),
    );
  }

  void _toggleSelection(Exercise exercise) {
    setState(() {
      if (_selected.containsKey(exercise.id)) {
        _selected.remove(exercise.id);
      } else {
        _selected[exercise.id] = SelectionConfig(
          exerciseId: exercise.id,
          displayName: exercise.name,
        );
      }
    });
  }

  void _onStart() {
    for (final config in _selected.values) {
      if (!config.isValid) {
        _showError(
          'Invalid config for ${config.displayName}: '
          'check reps, sets and rest.',
        );
        return;
      }
    }

    final exercises = _selected.values
        .map((c) => SessionExercise(
              exerciseId: c.exerciseId,
              displayName: c.displayName,
              targetReps: c.reps,
              plannedSets: c.sets,
              restBetweenSets: c.restBetweenSets,
              restBetweenExercises: c.restBetweenExercises,
            ))
        .toList();

    final controller = WorkoutSessionController(
      notificationScheduler: RestNotificationService.instance,
      wakelockReleaser: ScreenWakelockService.instance,
    );
    try {
      controller.startSession(exercises);
    } catch (e) {
      controller.dispose();
      _showError('Cannot start workout: ' + e.toString());
      return;
    }

    if (!mounted) {
      controller.dispose();
      return;
    }
    Navigator.pop(context, controller);
  }

  void _showError(String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message)),
    );
  }

  String _muscleLabel(MuscleGroup m) {
    if (m == MuscleGroup.fullBody) return 'Full Body';
    final name = m.name;
    return name[0].toUpperCase() + name.substring(1);
  }

  @override
  Widget build(BuildContext context) {
    final visible = _visibleExercises();
    return Scaffold(
      appBar: AppBar(
        title: const Text('Select Exercises'),
        actions: [
          TextButton(
            onPressed: _selected.isEmpty ||
                    _selected.values.any((c) => !c.isValid)
                ? null
                : _onStart,
            child: Text(
              _selected.isEmpty
                  ? 'Start'
                  : 'Start (' + _selected.length.toString() + ')',
            ),
          ),
        ],
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.all(12),
            child: TextField(
              controller: _query,
              decoration: const InputDecoration(
                prefixIcon: Icon(Icons.search),
                hintText: 'Search exercises...',
                border: OutlineInputBorder(),
              ),
              onChanged: (_) => setState(() {}),
            ),
          ),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: Row(
              children: [
                ChoiceChip(
                  label: const Text('All'),
                  selected: _muscleFilter == null,
                  onSelected: (_) => setState(() => _muscleFilter = null),
                ),
                for (final m in MuscleGroup.values)
                  Padding(
                    padding: const EdgeInsets.only(left: 8),
                    child: ChoiceChip(
                      label: Text(_muscleLabel(m)),
                      selected: _muscleFilter == m,
                      onSelected: (_) => setState(() {
                        _muscleFilter = _muscleFilter == m ? null : m;
                      }),
                    ),
                  ),
              ],
            ),
          ),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: Row(
              children: [
                ChoiceChip(
                  label: const Text('All equipment'),
                  selected: _equipmentFilter == null,
                  onSelected: (_) => setState(() => _equipmentFilter = null),
                ),
                for (final equipment in Equipment.values)
                  Padding(
                    padding: const EdgeInsets.only(left: 8),
                    child: ChoiceChip(
                      label: Text(equipmentLabel(equipment)),
                      selected: _equipmentFilter == equipment,
                      onSelected: (_) => setState(() {
                        _equipmentFilter = _equipmentFilter == equipment
                            ? null
                            : equipment;
                      }),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 8),
          Expanded(
            child: ListView.builder(
              itemCount: visible.length,
              itemBuilder: (context, i) {
                final exercise = visible[i];
                final config = _selected[exercise.id];
                final isSelected = config != null;
                return _ExerciseRow(
                  key: ValueKey(exercise.id),
                  exercise: exercise,
                  config: config,
                  isSelected: isSelected,
                  onToggle: () => _toggleSelection(exercise),
                  onDetails: () => _openDetails(exercise),
                  onConfigChanged: () => setState(() {}),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

class _ExerciseRow extends StatelessWidget {
  const _ExerciseRow({
    super.key,
    required this.exercise,
    required this.config,
    required this.isSelected,
    required this.onToggle,
    required this.onDetails,
    required this.onConfigChanged,
  });

  final Exercise exercise;
  final SelectionConfig? config;
  final bool isSelected;
  final VoidCallback onToggle;
  final VoidCallback onDetails;
  final VoidCallback onConfigChanged;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        ListTile(
          leading: Checkbox(
            value: isSelected,
            onChanged: (_) => onToggle(),
          ),
          title: Text(exercise.name),
          trailing: IconButton(
            tooltip: 'Exercise details',
            icon: const Icon(Icons.info_outline),
            onPressed: onDetails,
          ),
          subtitle: Text(
            exercise.primaryMuscle.name + ' · ' + exercise.equipment.name,
          ),
          onTap: onToggle,
        ),
        if (isSelected && config != null)
          Padding(
            padding: const EdgeInsets.fromLTRB(56, 0, 16, 12),
            child: Column(
              children: [
                Row(
                  children: [
                    Expanded(
                      child: _NumberField(
                        label: 'Reps',
                        initialValue: config!.reps,
                        onChanged: (v) {
                          config!.reps = v;
                          onConfigChanged();
                        },
                        onValidityChanged: (v) {
                          config!.repsValid = v;
                          onConfigChanged();
                        },
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: _NumberField(
                        label: 'Sets',
                        initialValue: config!.sets,
                        onChanged: (v) {
                          config!.sets = v;
                          onConfigChanged();
                        },
                        onValidityChanged: (v) {
                          config!.setsValid = v;
                          onConfigChanged();
                        },
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: _NumberField(
                        label: 'Rest (s)',
                        initialValue: config!.restBetweenSets.inSeconds,
                        minValue: 0,
                        onChanged: (v) {
                          config!.restBetweenSets = Duration(seconds: v);
                          onConfigChanged();
                        },
                        onValidityChanged: (v) {
                          config!.restSetsValid = v;
                          onConfigChanged();
                        },
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: _NumberField(
                        label: 'Rest ex (s)',
                        initialValue:
                            config!.restBetweenExercises.inSeconds,
                        minValue: 0,
                        onChanged: (v) {
                          config!.restBetweenExercises =
                              Duration(seconds: v);
                          onConfigChanged();
                        },
                        onValidityChanged: (v) {
                          config!.restExsValid = v;
                          onConfigChanged();
                        },
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
      ],
    );
  }
}

class _NumberField extends StatefulWidget {
  const _NumberField({
    required this.label,
    required this.initialValue,
    required this.onChanged,
    required this.onValidityChanged,
    this.minValue = 1,
  });

  final String label;
  final int initialValue;
  final ValueChanged<int> onChanged;
  final ValueChanged<bool> onValidityChanged;
  final int minValue;

  @override
  State<_NumberField> createState() => _NumberFieldState();
}

class _NumberFieldState extends State<_NumberField> {
  late final TextEditingController _ctrl;

  @override
  void initState() {
    super.initState();
    _ctrl = TextEditingController(text: widget.initialValue.toString());
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  void _handleChange(String raw) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) {
      widget.onValidityChanged(false);
      return;
    }
    final n = int.tryParse(trimmed);
    if (n == null || n < widget.minValue) {
      widget.onValidityChanged(false);
      return;
    }
    widget.onValidityChanged(true);
    widget.onChanged(n);
  }

  @override
  Widget build(BuildContext context) {
    return TextField(
      controller: _ctrl,
      keyboardType: TextInputType.number,
      decoration: InputDecoration(
        labelText: widget.label,
        isDense: true,
        border: const OutlineInputBorder(),
      ),
      onChanged: _handleChange,
    );
  }
}
