import 'dart:async';

import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';

import 'custom_exercise_store.dart';
import 'custom_exercise_form.dart';
import 'exercise.dart';
import 'exercise_picker.dart';
import 'exercise_lookup.dart';
import 'unclassified_chip.dart';

import 'strength_models.dart';
import 'strength_stats.dart';
import 'exercise_progress_screen.dart';
import 'sync_status.dart';
import 'units_pref.dart';
import 'workout_store.dart';
import 'workout_sync.dart';
import 'workout_player/player_exercise_selection_screen.dart';
import 'workout_player/player_screen.dart';
import 'workout_player/session_controller.dart';

String _two(int n) => n.toString().padLeft(2, '0');

String _date(DateTime d) {
  final l = d.toLocal();
  return '${l.year}-${_two(l.month)}-${_two(l.day)}';
}

class StrengthScreen extends StatefulWidget {
  const StrengthScreen({super.key});

  @override
  State<StrengthScreen> createState() => _StrengthScreenState();
}

class _StrengthScreenState extends State<StrengthScreen> {
  List<Workout> _workouts = const [];
  bool _loading = true;
  bool _syncing = false;
  Set<String> _unclassifiedNames = const {};

  @override
  void initState() {
    super.initState();
    _init();
  }

  Future<void> _init() async {
    await UnitPrefs.load();
    await _reload();
    await _syncNow();
  }

  Future<void> _syncNow() async {
    if (_syncing) return;
    setState(() => _syncing = true);
    final changed = await WorkoutSync.sync();
    if (!mounted) return;
    setState(() => _syncing = false);
    if (changed) await _reload();
  }

  Future<void> _reload() async {
    final list = await WorkoutStore.loadAll();
    if (!mounted) return;
    final unclassified = findUnclassified(
      list.expand((w) => w.exercises.map((e) => e.name)),
    );
    setState(() {
      _workouts = list;
      _unclassifiedNames = unclassified;
      _loading = false;
    });
  }

  Future<void> _open([Workout? existing]) async {
    final others = _workouts.where((w) => w.id != existing?.id).toList();
    final saved = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) => WorkoutEditorScreen(existing: existing, others: others),
      ),
    );
    if (saved == true) await _reload();
  }

  Future<void> _startPlayer() async {
    String userId;
    try {
      userId = FirebaseAuth.instance.currentUser?.uid ?? 'local';
    } catch (_) {
      userId = 'local';
    }
    List<Exercise> customExercises;
    try {
      customExercises = await CustomExerciseStore(userId: userId).load();
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Could not load custom exercises. Try again.'),
        ),
      );
      return;
    }
    if (!mounted) return;

    final controller = await Navigator.of(context).push<WorkoutSessionController>(
      MaterialPageRoute(
        builder: (_) => PlayerExerciseSelectionScreen(
          customExercises: customExercises,
        ),
      ),
    );
    if (!mounted || controller == null) return;

    await Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) => PlayerScreen(controller: controller),
      ),
    );
    if (mounted) await _reload();
  }

  Future<void> _confirmDelete(Workout w) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Delete this workout?'),
        content: Text('${_date(w.started)} - this cannot be undone.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    await WorkoutStore.delete(w.id);
    unawaited(WorkoutSync.pushDelete(w.id));
    await _reload();
  }

  Widget _prCard(WeightUnit unit) {
    final prs = computePrs(_workouts);
    if (prs.isEmpty) return const SizedBox.shrink();
    final names = displayNames(_workouts);
    final keys = prs.keys.toList()
      ..sort((a, b) {
        final pa = prs[a]!;
        final pb = prs[b]!;
        final byE1 = pb.bestE1rmKg.compareTo(pa.bestE1rmKg);
        return byE1 != 0 ? byE1 : pb.maxReps.compareTo(pa.maxReps);
      });
    final label = unitLabel(unit);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Personal records',
              style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16),
            ),
            const SizedBox(height: 8),
            for (final k in keys.take(8))
              InkWell(
                key: ValueKey('exercise-progress-${k}'),
                borderRadius: BorderRadius.circular(8),
                onTap: () => Navigator.of(context).push(
                  MaterialPageRoute(
                    builder: (_) => ExerciseProgressScreen(
                      initialExerciseName: names[k] ?? k,
                    ),
                  ),
                ),
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 7, horizontal: 4),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: Text(
                          names[k] ?? k,
                          style: const TextStyle(fontWeight: FontWeight.w600),
                        ),
                      ),
                      Text(
                        prs[k]!.maxWeightKg > 0
                            ? '${formatWeight(prs[k]!.maxWeightKg, unit)} $label'
                                '${prs[k]!.bestE1rmKg > 0 ? ' - est. 1RM ${formatWeight(prs[k]!.bestE1rmKg, unit)}' : ''}'
                            : '${prs[k]!.maxReps} reps',
                      ),
                      const SizedBox(width: 4),
                      const Icon(Icons.chevron_right, size: 18),
                    ],
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Strength training'),
        actions: [
          TextButton.icon(
            onPressed: _startPlayer,
            icon: const Icon(Icons.play_circle_outline),
            label: const Text('Player'),
          ),
          ValueListenableBuilder<int>(
            valueListenable: SyncTracker.version,
            builder: (_, __, ___) {
              if (!SyncTracker.hasUnsyncedWithPrefix('workout:')) {
                return const SizedBox.shrink();
              }
              return TextButton.icon(
                onPressed: _syncing ? null : _syncNow,
                icon: const Icon(Icons.sync),
                label: Text(_syncing ? 'Syncing...' : 'Retry sync'),
              );
            },
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _open(),
        icon: const Icon(Icons.add),
        label: const Text('Start workout'),
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : ValueListenableBuilder<WeightUnit>(
              valueListenable: UnitPrefs.unit,
              builder: (context, unit, _) {
                final recent = _workouts.reversed.toList();
                return ListView(
                  padding: const EdgeInsets.fromLTRB(16, 16, 16, 96),
                  children: [
                    Row(
                      children: [
                        const Expanded(child: Text('Weight unit')),
                        SegmentedButton<WeightUnit>(
                          segments: const [
                            ButtonSegment(value: WeightUnit.kg, label: Text('kg')),
                            ButtonSegment(value: WeightUnit.lb, label: Text('lb')),
                          ],
                          selected: {unit},
                          onSelectionChanged: (s) => UnitPrefs.set(s.first),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    _prCard(unit),
                    if (_unclassifiedNames.isNotEmpty) ...[
                      const SizedBox(height: 8),
                      UnclassifiedChip(unclassifiedNames: _unclassifiedNames),
                    ],
                    const SizedBox(height: 8),
                    if (recent.isEmpty)
                      const Padding(
                        padding: EdgeInsets.all(24),
                        child: Text(
                          'No workouts yet. Tap Start workout to log your first one.',
                          textAlign: TextAlign.center,
                        ),
                      ),
                    for (final w in recent)
                      Card(
                        child: ListTile(
                          onTap: () => _open(w),
                          title: Text(
                            _date(w.started),
                            style: const TextStyle(fontWeight: FontWeight.w800),
                          ),
                          subtitle: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                '${w.exercises.map((e) => e.name).join(', ')}\n'
                                '${w.setCount} sets - volume ${formatWeight(w.volumeKg, unit)} ${unitLabel(unit)}',
                              ),
                              SyncStatusChip(activityId: WorkoutSync.trackerId(w.id)),
                            ],
                          ),
                          trailing: IconButton(
                            tooltip: 'Delete workout',
                            icon: const Icon(Icons.delete_outline),
                            onPressed: () => _confirmDelete(w),
                          ),
                        ),
                      ),
                  ],
                );
              },
            ),
    );
  }
}

class _SetDraft {
  _SetDraft({String weight = '', String reps = '', String rpe = '', this.warmup = false})
      : weight = TextEditingController(text: weight),
        reps = TextEditingController(text: reps),
        rpe = TextEditingController(text: rpe);

  final TextEditingController weight;
  final TextEditingController reps;
  final TextEditingController rpe;
  bool warmup;

  void dispose() {
    weight.dispose();
    reps.dispose();
    rpe.dispose();
  }
}

class _ExerciseDraft {
  _ExerciseDraft(String name) : name = TextEditingController(text: name);

  final TextEditingController name;
  final List<_SetDraft> sets = [];

  void dispose() {
    name.dispose();
    for (final s in sets) {
      s.dispose();
    }
  }
}

class WorkoutEditorScreen extends StatefulWidget {
  const WorkoutEditorScreen({
    super.key,
    this.existing,
    required this.others,
    this.customExerciseStoreFactory,
  });

  /// The workout being edited, or null for a new one.
  final Workout? existing;

  /// Every other saved workout, used for suggestions, prefill and records.
  final List<Workout> others;

  @visibleForTesting
  final CustomExerciseStore Function(String userId)? customExerciseStoreFactory;

  @override
  State<WorkoutEditorScreen> createState() => _WorkoutEditorScreenState();
}

class _WorkoutEditorScreenState extends State<WorkoutEditorScreen> {
  final List<_ExerciseDraft> _drafts = [];
  final DateTime _opened = DateTime.now();
  late final WeightUnit _unit = UnitPrefs.unit.value;

  @override
  void initState() {
    super.initState();
    final ex = widget.existing;
    if (ex == null) {
      final d = _ExerciseDraft('');
      d.sets.add(_SetDraft());
      _drafts.add(d);
    } else {
      for (final e in ex.exercises) {
        final d = _ExerciseDraft(e.name);
        for (final s in e.sets) {
          d.sets.add(_SetDraft(
            weight: s.weightKg == 0 ? '' : formatWeight(s.weightKg, _unit),
            reps: s.reps.toString(),
            rpe: s.rpe == null ? '' : s.rpe.toString(),
            warmup: s.warmup,
          ));
        }
        _drafts.add(d);
      }
    }
  }

  @override
  void dispose() {
    for (final d in _drafts) {
      d.dispose();
    }
    super.dispose();
  }

  StrengthSet? _lastSetFor(String name) {
    final key = normalizeExerciseName(name);
    if (key.isEmpty) return null;
    final newestFirst = widget.others.toList()
      ..sort((a, b) => b.started.compareTo(a.started));
    for (final w in newestFirst) {
      for (final e in w.exercises) {
        if (e.key != key) continue;
        for (final s in e.sets.reversed) {
          if (!s.warmup) return s;
        }
      }
    }
    return null;
  }

  _SetDraft _prefilled(StrengthSet? s) => s == null
      ? _SetDraft()
      : _SetDraft(
          weight: s.weightKg == 0 ? '' : formatWeight(s.weightKg, _unit),
          reps: s.reps.toString(),
        );

  void _addSet(_ExerciseDraft d) {
    setState(() {
      if (d.sets.isNotEmpty) {
        final last = d.sets.last;
        d.sets.add(_SetDraft(weight: last.weight.text, reps: last.reps.text));
      } else {
        d.sets.add(_prefilled(_lastSetFor(d.name.text)));
      }
    });
  }

  String _currentUserId() {
    try {
      return FirebaseAuth.instance.currentUser?.uid ?? 'local';
    } catch (_) {
      return 'local';
    }
  }

  CustomExerciseStore _customStoreFor(String userId) =>
      widget.customExerciseStoreFactory?.call(userId) ??
      CustomExerciseStore(userId: userId);

  Future<void> _openExercisePicker(_ExerciseDraft draft) async {
    final store = _customStoreFor(_currentUserId());
    var customExercises = await store.load();
    if (!mounted) return;

    final selected = await showModalBottomSheet<Exercise>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (sheetContext) => StatefulBuilder(
        builder: (sheetContext, setSheetState) {
          Future<void> refreshCustomExercises() async {
            final refreshed = await store.load();
            if (!sheetContext.mounted) return;
            setSheetState(() => customExercises = refreshed);
          }

          Future<void> addCustomExercise() async {
            final saved = await showModalBottomSheet<bool>(
              context: sheetContext,
              isScrollControlled: true,
              builder: (_) => CustomExerciseForm(
                validateName: (name) =>
                    validateCustomExerciseName(name, customExercises),
                onSave: (name, muscle, equipment) async {
                  final id = await store.generateId(name);
                  await store.add(Exercise.custom(
                    id: id,
                    name: name,
                    primaryMuscle: muscle,
                    equipment: equipment,
                  ));
                },
              ),
            );
            if (saved == true) await refreshCustomExercises();
          }

          Future<void> editCustomExercise(Exercise exercise) async {
            final saved = await showModalBottomSheet<bool>(
              context: sheetContext,
              isScrollControlled: true,
              builder: (_) => CustomExerciseForm(
                initialExercise: exercise,
                validateName: (name) => validateCustomExerciseName(
                  name,
                  customExercises,
                  excludeId: exercise.id,
                ),
                onSave: (name, muscle, equipment) async {
                  await store.update(Exercise.custom(
                    id: exercise.id,
                    name: name,
                    primaryMuscle: muscle,
                    secondaryMuscles: exercise.secondaryMuscles,
                    equipment: equipment,
                    aliases: exercise.aliases,
                  ));
                },
              ),
            );
            if (saved == true) await refreshCustomExercises();
          }

          Future<void> deleteCustomExercise(Exercise exercise) async {
            final confirmed = await showDialog<bool>(
              context: sheetContext,
              builder: (dialogContext) => AlertDialog(
                title: const Text('Delete custom exercise?'),
                content: Text('Delete ${exercise.name} from your exercise list?'),
                actions: [
                  TextButton(
                    onPressed: () => Navigator.of(dialogContext).pop(false),
                    child: const Text('Cancel'),
                  ),
                  TextButton(
                    onPressed: () => Navigator.of(dialogContext).pop(true),
                    child: const Text('Delete'),
                  ),
                ],
              ),
            );
            if (!sheetContext.mounted || confirmed != true) return;
            try {
              await store.remove(exercise.id);
            } catch (_) {
              if (!sheetContext.mounted) return;
              ScaffoldMessenger.maybeOf(sheetContext)?.showSnackBar(
                const SnackBar(content: Text('Could not delete this exercise. Try again.')),
              );
              return;
            }
            await refreshCustomExercises();
          }

          return FractionallySizedBox(
            heightFactor: 0.85,
            child: ExercisePicker(
              customExercises: customExercises,
              onSelected: (exercise) =>
                  Navigator.of(sheetContext).pop(exercise),
              onAddCustom: addCustomExercise,
              onEditCustom: editCustomExercise,
              onDeleteCustom: deleteCustomExercise,
            ),
          );
        },
      ),
    );

    if (selected != null && mounted) {
      setState(() {
        draft.name.text = selected.name;
        final blank = draft.sets.length == 1 &&
            draft.sets.first.weight.text.isEmpty &&
            draft.sets.first.reps.text.isEmpty;
        if (blank) {
          draft.sets.first.dispose();
          draft.sets
            ..clear()
            ..add(_prefilled(_lastSetFor(selected.name)));
        }
      });
    }
  }

  double? _parse(String s) => double.tryParse(s.trim().replaceAll(',', '.'));

  Future<void> _save() async {
    final exercises = <ExerciseEntry>[];
    for (final d in _drafts) {
      final name = d.name.text.trim().replaceAll(RegExp(r'\s+'), ' ');
      final sets = <StrengthSet>[];
      for (final s in d.sets) {
        final reps = int.tryParse(s.reps.text.trim());
        if (reps == null || reps <= 0) continue;
        final raw = s.weight.text.trim().isEmpty ? 0.0 : _parse(s.weight.text);
        if (raw == null || raw < 0) continue;
        final rpe = _parse(s.rpe.text);
        sets.add(StrengthSet(
          weightKg: _unit == WeightUnit.kg ? raw : lbToKg(raw),
          reps: reps,
          rpe: (rpe != null && rpe >= 1 && rpe <= 10) ? rpe : null,
          warmup: s.warmup,
        ));
      }
      if (name.isEmpty || sets.isEmpty) continue;
      exercises.add(ExerciseEntry(name: name, sets: sets));
    }
    if (exercises.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Add an exercise name and at least one set with reps.')),
      );
      return;
    }
    final ex = widget.existing;
    final workout = Workout(
      id: ex?.id ?? 'w${DateTime.now().microsecondsSinceEpoch}',
      started: ex?.started ?? _opened,
      ended: DateTime.now(),
      exercises: exercises,
    );
    try {
      await WorkoutStore.save(workout);
      unawaited(WorkoutSync.pushWorkout(workout));
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Could not save the workout. Try again.')),
      );
      return;
    }
    final prs = findNewPrs(workout, widget.others);
    if (!mounted) return;
    if (prs.isNotEmpty) {
      await showDialog<void>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('New personal records'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [for (final p in prs) Text(_describe(p))],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: const Text('Nice'),
            ),
          ],
        ),
      );
    }
    if (!mounted) return;
    Navigator.of(context).pop(true);
  }

  String _describe(NewPr p) {
    final label = unitLabel(_unit);
    switch (p.kind) {
      case PrKind.weight:
        return '${p.exercise}: heaviest set ${formatWeight(p.value, _unit)} $label';
      case PrKind.reps:
        return '${p.exercise}: most reps ${p.value.round()}';
      case PrKind.oneRepMax:
        return '${p.exercise}: est. 1RM ${formatWeight(p.value, _unit)} $label';
    }
  }

  Widget _setRow(_ExerciseDraft d, int i) {
    final s = d.sets[i];
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: Row(
        children: [
          Tooltip(
            message: 'Warm-up set',
            child: SizedBox(
              width: 40,
              child: Checkbox(
                value: s.warmup,
                onChanged: (v) => setState(() => s.warmup = v ?? false),
              ),
            ),
          ),
          Expanded(
            flex: 3,
            child: TextField(
              controller: s.weight,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              decoration: InputDecoration(
                isDense: true,
                border: const OutlineInputBorder(),
                labelText: unitLabel(_unit),
              ),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            flex: 2,
            child: TextField(
              controller: s.reps,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(
                isDense: true,
                border: OutlineInputBorder(),
                labelText: 'Reps',
              ),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            flex: 2,
            child: TextField(
              controller: s.rpe,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              decoration: const InputDecoration(
                isDense: true,
                border: OutlineInputBorder(),
                labelText: 'RPE',
              ),
            ),
          ),
          IconButton(
            tooltip: 'Remove set',
            icon: const Icon(Icons.close),
            onPressed: () => setState(() {
              d.sets.removeAt(i).dispose();
            }),
          ),
        ],
      ),
    );
  }

  Widget _exerciseCard(_ExerciseDraft d) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: d.name,
                    readOnly: true,
                    onTap: () => _openExercisePicker(d),
                    decoration: const InputDecoration(
                      labelText: 'Exercise',
                      hintText: 'Choose an exercise',
                      suffixIcon: Icon(Icons.search),
                      border: OutlineInputBorder(),
                    ),
                  ),
                ),
                IconButton(
                  tooltip: 'Remove exercise',
                  icon: const Icon(Icons.delete_outline),
                  onPressed: () => setState(() {
                    _drafts.remove(d);
                    d.dispose();
                  }),
                ),
              ],
            ),
            const SizedBox(height: 8),
            const Text('Tick the box for a warm-up set. RPE is optional (1 to 10).'),
            for (var i = 0; i < d.sets.length; i++) _setRow(d, i),
            TextButton.icon(
              onPressed: () => _addSet(d),
              icon: const Icon(Icons.add),
              label: const Text('Add set'),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.existing == null ? 'New workout' : 'Edit workout'),
        actions: [TextButton(onPressed: _save, child: const Text('Save'))],
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          for (final d in _drafts) _exerciseCard(d),
          OutlinedButton.icon(
            onPressed: () => setState(() {
              final d = _ExerciseDraft('');
              d.sets.add(_SetDraft());
              _drafts.add(d);
            }),
            icon: const Icon(Icons.add),
            label: const Text('Add exercise'),
          ),
        ],
      ),
    );
  }
}
