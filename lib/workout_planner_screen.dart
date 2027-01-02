import 'package:flutter/material.dart';
import 'workout_player/player_exercise_selection_screen.dart';
import 'workout_player/session_state.dart';
import 'training_profile.dart';
import 'training_profile_screen.dart';
import 'ui_kit.dart';
import 'workout_planner.dart';

class WorkoutPlannerScreen extends StatefulWidget {
  const WorkoutPlannerScreen({super.key});
  @override
  State<WorkoutPlannerScreen> createState() => _WorkoutPlannerScreenState();
}

class _WorkoutPlannerScreenState extends State<WorkoutPlannerScreen> {
  WorkoutPlan? _plan;
  TrainingProfile _profile = const TrainingProfile();
  bool _loading = true;
  bool _saving = false;

  @override
  void initState() { super.initState(); _load(); }

  Future<void> _load() async {
    final profile = await TrainingProfileStore.load();
    final plan = await WorkoutPlanStore.load();
    if (!mounted) return;
    setState(() { _profile = profile; _plan = plan; _loading = false; });
  }

  Future<void> _generate() async {
    setState(() => _saving = true);
    try {
      final profile = await TrainingProfileStore.load();
      final plan = WorkoutPlanGenerator.generate(profile);
      await WorkoutPlanStore.save(plan);
      if (!mounted) return;
      setState(() { _profile = profile; _plan = plan; });
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Weekly plan saved on this device.')));
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Plan generate nahi ho paya. Dobara try karo.')));
    } finally { if (mounted) setState(() => _saving = false); }
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) return Scaffold(backgroundColor: Soft.bg, appBar: AppBar(title: const Text('Workout planner')), body: const Center(child: CircularProgressIndicator()));
    return Scaffold(
      backgroundColor: Soft.bg,
      appBar: AppBar(title: const Text('Workout planner')),
      body: ListView(padding: const EdgeInsets.all(18), children: [
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(22)),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Text('Your weekly training plan', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800, color: Soft.ink)),
            const SizedBox(height: 6),
            Text('${_profile.trainingDays.length} preferred days • ${_profile.sessionMinutes} min sessions', style: const TextStyle(color: Soft.muted)),
            const SizedBox(height: 10),
            const Text('Built from your saved goal, experience, schedule and available equipment.', style: TextStyle(color: Soft.muted)),
            const SizedBox(height: 14),
            FilledButton.icon(onPressed: _saving ? null : _generate, icon: const Icon(Icons.auto_awesome), label: Text(_plan == null ? 'Generate my week' : 'Regenerate plan')),
            TextButton(onPressed: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const TrainingProfileScreen())), child: const Text('Edit training profile')),
          ]),
        ),
        const SizedBox(height: 14),
        if (_plan == null) const Padding(padding: EdgeInsets.all(20), child: Text('Generate a plan to see your training days and exercise suggestions.'))
        else if (_plan!.sessions.isEmpty) const Padding(padding: EdgeInsets.all(20), child: Text('Choose at least one training day in your profile, then regenerate your plan.'))
        else for (final session in _plan!.sessions)
          Card(color: Colors.white, child: Padding(padding: const EdgeInsets.all(16), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(session.title, style: const TextStyle(fontWeight: FontWeight.w800, color: Soft.ink)),
            const SizedBox(height: 8),
            for (final exercise in session.exercises)
              Padding(padding: const EdgeInsets.only(bottom: 6), child: Row(children: [
                const Icon(Icons.fitness_center, size: 17, color: Soft.skyDeep),
                const SizedBox(width: 8),
                Expanded(child: Text(exercise.name)),
                Text('${exercise.sets} × ${exercise.reps}', style: const TextStyle(color: Soft.muted)),
              ])),
            const SizedBox(height: 8),
            OutlinedButton.icon(
              onPressed: () => Navigator.of(context).push(MaterialPageRoute(
                builder: (_) => PlayerExerciseSelectionScreen(
                  initialExercises: session.exercises.map((exercise) => SessionExercise(
                    exerciseId: exercise.exerciseId,
                    displayName: exercise.name,
                    targetReps: exercise.reps,
                    plannedSets: exercise.sets,
                    restBetweenSets: Duration(seconds: exercise.restSeconds),
                    restBetweenExercises: const Duration(seconds: 90),
                  )).toList(),
                ),
              )),
              icon: const Icon(Icons.play_arrow_rounded),
              label: const Text('Start this planned session'),
            ),
          ]))),
        const SizedBox(height: 8),
        const Text('Suggestions are a starting template, not a medical assessment. Review exercises and choose a comfortable level before starting.', style: TextStyle(fontSize: 12, color: Soft.muted)),
      ]),
    );
  }
}
