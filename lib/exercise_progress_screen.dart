import 'package:flutter/material.dart';

import 'exercise_progression.dart';
import 'strength_models.dart';
import 'strength_stats.dart';
import 'workout_store.dart';

class ExerciseProgressScreen extends StatefulWidget {
  const ExerciseProgressScreen({super.key, this.initialExerciseName});

  final String? initialExerciseName;

  @override
  State<ExerciseProgressScreen> createState() => _ExerciseProgressScreenState();
}

class _ExerciseProgressScreenState extends State<ExerciseProgressScreen> {
  List<Workout> _workouts = const [];
  String? _selected;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _selected = widget.initialExerciseName;
    _load();
  }

  Future<void> _load() async {
    final workouts = await WorkoutStore.loadAll();
    if (!mounted) return;
    setState(() {
      _workouts = workouts;
      _loading = false;
      if (_selected == null) {
        final names = _exerciseNames(workouts);
        _selected = names.isEmpty ? null : names.first;
      }
    });
  }

  List<String> _exerciseNames(List<Workout> workouts) {
    final names = <String, String>{};
    for (final workout in workouts) {
      for (final exercise in workout.exercises) {
        names[exercise.key] = exercise.name;
      }
    }
    return names.values.toList()..sort((a, b) => a.toLowerCase().compareTo(b.toLowerCase()));
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) return const Scaffold(body: Center(child: CircularProgressIndicator()));
    final names = _exerciseNames(_workouts);
    final matches = names.where((n) => normalizeExerciseName(n) == normalizeExerciseName(_selected ?? '')).toList();
    final selected = matches.isEmpty ? null : matches.first;
    final insight = selected == null ? null : ExerciseProgressionInsight.analyze(selected, _workouts);
    final pr = insight?.personalRecord ?? const ExercisePr();
    return Scaffold(
      appBar: AppBar(title: const Text('Exercise progress')),
      body: names.isEmpty
          ? const Center(child: Text('Completed workout history will appear here.'))
          : ListView(
              padding: const EdgeInsets.all(16),
              children: [
                const Text('Choose an exercise', style: TextStyle(fontWeight: FontWeight.w700)),
                const SizedBox(height: 8),
                DropdownButtonFormField<String>(
                  value: selected,
                  decoration: const InputDecoration(border: OutlineInputBorder(), labelText: 'Exercise'),
                  items: names.map((name) => DropdownMenuItem(value: name, child: Text(name))).toList(),
                  onChanged: (value) => setState(() => _selected = value),
                ),
                if (insight != null) ...[
                  const SizedBox(height: 16),
                  Card(child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      const Text('Personal records', style: TextStyle(fontWeight: FontWeight.w800)),
                      const SizedBox(height: 8),
                      Text(pr.maxWeightKg > 0 ? 'Best working-set weight: ${pr.maxWeightKg.toStringAsFixed(1)} kg' : 'Best reps: ${pr.maxReps}'),
                      if (pr.bestE1rmKg > 0) Text('Estimated strength marker: ${pr.bestE1rmKg.toStringAsFixed(1)} kg (estimate, not a tested max)'),
                      Text('${insight.history.length} completed sessions recorded'),
                    ]),
                  )),
                  const SizedBox(height: 8),
                  Card(child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      const Text('Progression insight', style: TextStyle(fontWeight: FontWeight.w800)),
                      const SizedBox(height: 8),
                      Text(insight.advice),
                      const SizedBox(height: 6),
                      const Text('Suggestions are optional and based only on saved completed workouts.', style: TextStyle(fontSize: 12)),
                    ]),
                  )),
                  const SizedBox(height: 8),
                  const Text('Performance history', style: TextStyle(fontWeight: FontWeight.w800)),
                  for (final point in insight.history.reversed)
                    Card(child: ListTile(
                      title: Text('${point.date.toLocal().year}-${point.date.toLocal().month.toString().padLeft(2, '0')}-${point.date.toLocal().day.toString().padLeft(2, '0')}'),
                      subtitle: Text('${point.workingSets} working sets · ${point.bestWeightKg.toStringAsFixed(1)} kg × ${point.bestReps} reps · volume ${point.volumeKg.toStringAsFixed(0)} kg'),
                      trailing: point.averageRpe == null ? const Text('RPE —') : Text('RPE ${point.averageRpe!.toStringAsFixed(1)}'),
                    )),
                ],
              ],
            ),
    );
  }
}
