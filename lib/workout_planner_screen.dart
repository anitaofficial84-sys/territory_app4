import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

import 'custom_exercise_store.dart';
import 'exercise.dart';
import 'exercise_catalogue.dart';
import 'workout_player/player_exercise_selection_screen.dart';
import 'workout_player/session_state.dart';
import 'training_profile.dart';
import 'training_profile_screen.dart';
import 'ui_kit.dart';
import 'workout_planner.dart';
import 'exercise_progress_screen.dart';

class WorkoutPlannerScreen extends StatefulWidget {
  const WorkoutPlannerScreen({super.key});
  @override
  State<WorkoutPlannerScreen> createState() => _WorkoutPlannerScreenState();
}

class _WorkoutPlannerScreenState extends State<WorkoutPlannerScreen> {
  WorkoutPlan? _plan;
  TrainingProfile _profile = const TrainingProfile();
  List<Exercise> _customExercises = const <Exercise>[];
  List<WorkoutPlan> _history = const <WorkoutPlan>[];
  bool _loading = true;
  bool _saving = false;

  String _userId() {
    try {
      return FirebaseAuth.instance.currentUser?.uid ?? 'local';
    } catch (_) {
      return 'local';
    }
  }

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final profile = await TrainingProfileStore.load();
    final plan = await WorkoutPlanStore.load();
    final history = await WorkoutPlanStore.loadHistory();
    List<Exercise> custom = const <Exercise>[];
    try {
      custom = await CustomExerciseStore(userId: _userId()).load();
    } catch (_) {
      // The planner remains usable with the built-in catalogue if custom
      // exercise storage is temporarily unavailable.
    }
    if (!mounted) return;
    setState(() {
      _profile = profile;
      _plan = plan;
      _history = history;
      _customExercises = custom;
      _loading = false;
    });
  }

  Future<bool> _applyRepsProgression(String exerciseName) async {
    if (_saving || _plan == null) return false;
    final key = exerciseName.trim().toLowerCase();
    var found = false;
    final sessions = <PlannedSession>[];
    for (final session in _plan!.sessions) {
      final exercises = <PlannedExercise>[];
      for (final exercise in session.exercises) {
        if (!found && exercise.name.trim().toLowerCase() == key && exercise.reps < 30) {
          exercises.add(PlannedExercise(
            exerciseId: exercise.exerciseId,
            name: exercise.name,
            sets: exercise.sets,
            reps: exercise.reps + 1,
            restSeconds: exercise.restSeconds,
          ));
          found = true;
        } else {
          exercises.add(exercise);
        }
      }
      sessions.add(PlannedSession(weekday: session.weekday, title: session.title, exercises: exercises));
    }
    if (!found) return false;
    setState(() => _saving = true);
    try {
      final updated = WorkoutPlan(createdAt: DateTime.now(), sessions: sessions);
      await WorkoutPlanStore.save(updated);
      final history = await WorkoutPlanStore.loadHistory();
      if (!mounted) return false;
      setState(() {
        _plan = updated;
        _history = history;
      });
      return true;
    } catch (_) {
      return false;
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _savePlan(WorkoutPlan plan, {String message = 'Plan saved on this device.'}) async {
    if (_saving) return;
    setState(() => _saving = true);
    try {
      await WorkoutPlanStore.save(plan);
      final history = await WorkoutPlanStore.loadHistory();
      if (!mounted) return;
      setState(() {
        _plan = plan;
        _history = history;
      });
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Plan save nahi ho paya. Dobara try karo.')),
      );
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _generate() async {
    if (_saving) return;
    setState(() => _saving = true);
    try {
      final profile = await TrainingProfileStore.load();
      final plan = WorkoutPlanGenerator.generate(
        profile,
        catalogue: <Exercise>[...kBuiltinExercises, ..._customExercises],
      );
      await WorkoutPlanStore.save(plan);
      final history = await WorkoutPlanStore.loadHistory();
      if (!mounted) return;
      setState(() {
        _profile = profile;
        _plan = plan;
        _history = history;
      });
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Weekly plan saved on this device.')),
      );
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Plan generate nahi ho paya. Dobara try karo.')),
      );
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _editExercise(int sessionIndex, int exerciseIndex) async {
    if (_saving) return;
    final session = _plan!.sessions[sessionIndex];
    final current = session.exercises[exerciseIndex];
    final sets = TextEditingController(text: current.sets.toString());
    final reps = TextEditingController(text: current.reps.toString());
    final rest = TextEditingController(text: current.restSeconds.toString());
    final result = await showDialog<PlannedExercise>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text('Edit ${current.name}'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(controller: sets, keyboardType: TextInputType.number,
              decoration: const InputDecoration(labelText: 'Sets (1–5)')),
            TextField(controller: reps, keyboardType: TextInputType.number,
              decoration: const InputDecoration(labelText: 'Reps (1–30)')),
            TextField(controller: rest, keyboardType: TextInputType.number,
              decoration: const InputDecoration(labelText: 'Rest seconds (0–300)')),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dialogContext), child: const Text('Cancel')),
          FilledButton(
            onPressed: () {
              final s = int.tryParse(sets.text);
              final r = int.tryParse(reps.text);
              final t = int.tryParse(rest.text);
              if (s == null || r == null || t == null ||
                  s < 1 || s > 5 || r < 1 || r > 30 || t < 0 || t > 300) return;
              Navigator.pop(dialogContext, PlannedExercise(
                exerciseId: current.exerciseId, name: current.name,
                sets: s, reps: r, restSeconds: t,
              ));
            },
            child: const Text('Save'),
          ),
        ],
      ),
    );
    sets.dispose();
    reps.dispose();
    rest.dispose();
    if (result == null || !mounted) return;
    final exercises = List<PlannedExercise>.from(session.exercises);
    exercises[exerciseIndex] = result;
    await _replaceSession(sessionIndex, PlannedSession(
      weekday: session.weekday, title: session.title, exercises: exercises,
    ));
  }

  Future<void> _addExercise(int sessionIndex) async {
    if (_saving) return;
    final options = WorkoutPlanGenerator.availableExercises(
      _profile, sessionIndex: sessionIndex,
      catalogue: <Exercise>[...kBuiltinExercises, ..._customExercises],
    );
    if (options.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
        content: Text('No exercises match your selected equipment. Update your training profile first.'),
      ));
      return;
    }
    final selected = await showDialog<Exercise>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Add exercise'),
        content: SizedBox(
          width: double.maxFinite,
          height: 420,
          child: ListView.builder(
            itemCount: options.length,
            itemBuilder: (_, index) {
              final item = options[index];
              return ListTile(
                dense: true,
                title: Text(item.name),
                subtitle: Text(item.isCustom ? 'Custom exercise' : item.equipment.name),
                onTap: () => Navigator.pop(dialogContext, item),
              );
            },
          ),
        ),
      ),
    );
    if (selected == null || !mounted) return;
    final session = _plan!.sessions[sessionIndex];
    if (session.exercises.any((item) => item.exerciseId == selected.id)) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('This exercise is already in the session.')),
      );
      return;
    }
    if (session.exercises.length >= WorkoutPlanGenerator.maxExercisesPerSession) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
        content: Text('A session can contain up to 6 exercises.'),
      ));
      return;
    }
    final exercises = List<PlannedExercise>.from(session.exercises)
      ..add(PlannedExercise(exerciseId: selected.id, name: selected.name));
    await _replaceSession(sessionIndex, PlannedSession(
      weekday: session.weekday, title: session.title, exercises: exercises,
    ));
  }

  Future<void> _replaceExercise(int sessionIndex, int exerciseIndex) async {
    if (_saving) return;
    final session = _plan!.sessions[sessionIndex];
    final options = WorkoutPlanGenerator.availableExercises(
      _profile, sessionIndex: sessionIndex,
      catalogue: <Exercise>[...kBuiltinExercises, ..._customExercises],
    );
    if (options.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
        content: Text('No exercises match your selected equipment. Update your training profile first.'),
      ));
      return;
    }
    final selected = await showDialog<Exercise>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Replace exercise'),
        content: SizedBox(
          width: double.maxFinite,
          height: 420,
          child: ListView.builder(
            itemCount: options.length,
            itemBuilder: (_, index) {
              final item = options[index];
              return ListTile(
                dense: true,
                title: Text(item.name),
                subtitle: Text(item.isCustom ? 'Custom exercise' : item.equipment.name),
                onTap: () => Navigator.pop(dialogContext, item),
              );
            },
          ),
        ),
      ),
    );
    if (selected == null || !mounted) return;
    final old = session.exercises[exerciseIndex];
    if (session.exercises.asMap().entries.any((entry) =>
        entry.key != exerciseIndex && entry.value.exerciseId == selected.id)) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
        content: Text('This exercise is already in the session.'),
      ));
      return;
    }
    final exercises = List<PlannedExercise>.from(session.exercises);
    exercises[exerciseIndex] = PlannedExercise(
      exerciseId: selected.id,
      name: selected.name,
      sets: old.sets,
      reps: old.reps,
      restSeconds: old.restSeconds,
    );
    await _replaceSession(sessionIndex, PlannedSession(
      weekday: session.weekday, title: session.title, exercises: exercises,
    ));
  }

  Future<void> _removeExercise(int sessionIndex, int exerciseIndex) async {
    if (_saving) return;
    final session = _plan!.sessions[sessionIndex];
    final exercises = List<PlannedExercise>.from(session.exercises)..removeAt(exerciseIndex);
    await _replaceSession(sessionIndex, PlannedSession(
      weekday: session.weekday, title: session.title, exercises: exercises,
    ));
  }

  Future<void> _replaceSession(int index, PlannedSession session) async {
    final sessions = List<PlannedSession>.from(_plan!.sessions);
    sessions[index] = session;
    await _savePlan(WorkoutPlan(createdAt: DateTime.now(), sessions: sessions));
  }

  Future<void> _showHistory() async {
    final history = await WorkoutPlanStore.loadHistory();
    if (!mounted) return;
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (sheetContext) => SafeArea(
        child: SizedBox(
          height: MediaQuery.of(sheetContext).size.height * .65,
          child: Column(
            children: [
              const Padding(
                padding: EdgeInsets.all(18),
                child: Text('Previous plans', style: TextStyle(fontSize: 19, fontWeight: FontWeight.w800)),
              ),
              Expanded(
                child: history.isEmpty
                    ? const Center(child: Text('No previous plans saved yet.'))
                    : ListView.builder(
                        itemCount: history.length,
                        itemBuilder: (_, index) {
                          final plan = history[index];
                          return ListTile(
                            leading: const Icon(Icons.history),
                            title: Text('${plan.sessions.length} training days'),
                            subtitle: Text(plan.createdAt.toLocal().toString().split('.').first),
                            trailing: TextButton(
                              child: const Text('Restore'),
                              onPressed: _saving ? null : () async {
                                Navigator.pop(sheetContext);
                                await _savePlan(plan, message: 'Previous plan restored.');
                              },
                            ),
                          );
                        },
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return Scaffold(
        backgroundColor: Soft.bg,
        appBar: AppBar(title: const Text('Workout planner')),
        body: const Center(child: CircularProgressIndicator()),
      );
    }
    return Scaffold(
      backgroundColor: Soft.bg,
      appBar: AppBar(
        title: const Text('Workout planner'),
        actions: [
          IconButton(
            tooltip: 'Exercise progress',
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute(builder: (_) => ExerciseProgressScreen(onApplyRepsProgression: _applyRepsProgression)),
            ),
            icon: const Icon(Icons.insights_outlined),
          ),
          IconButton(
            tooltip: 'Plan history',
            onPressed: _saving ? null : _showHistory,
            icon: const Icon(Icons.history),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(18),
        children: [
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(22)),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('Your weekly training plan',
                  style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800, color: Soft.ink)),
                const SizedBox(height: 6),
                Text('${_profile.trainingDays.length} preferred days • ${_profile.sessionMinutes} min sessions',
                  style: const TextStyle(color: Soft.muted)),
                const SizedBox(height: 10),
                const Text('Built from your saved goal, experience, schedule and available equipment.',
                  style: TextStyle(color: Soft.muted)),
                const SizedBox(height: 14),
                FilledButton.icon(
                  onPressed: _saving ? null : _generate,
                  icon: const Icon(Icons.auto_awesome),
                  label: Text(_plan == null ? 'Generate my week' : 'Regenerate plan'),
                ),
                TextButton(
                  onPressed: () => Navigator.of(context).push(
                    MaterialPageRoute(builder: (_) => const TrainingProfileScreen())),
                  child: const Text('Edit training profile'),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          if (_plan == null)
            const Padding(padding: EdgeInsets.all(20),
              child: Text('Generate a plan to see your training days and exercise suggestions.'))
          else if (_plan!.sessions.isEmpty)
            const Padding(padding: EdgeInsets.all(20),
              child: Text('No matching sessions are available. Choose training days and equipment that match your exercise library, then regenerate.'))
          else if (_plan!.sessions.length < _profile.trainingDays.length)
            const Padding(padding: EdgeInsets.all(12), child: Text(
              'Some preferred days have no matching exercises for the selected equipment and goal. Update your profile or equipment, then regenerate.',
              style: TextStyle(color: Soft.muted),
            )),
          if (_plan != null && _plan!.sessions.isNotEmpty)
            for (var sessionIndex = 0; sessionIndex < _plan!.sessions.length; sessionIndex++)
              _sessionCard(_plan!.sessions[sessionIndex], sessionIndex),
          const SizedBox(height: 8),
          const Text(
            'Suggestions are a starting template, not a medical assessment. Review exercises and choose a comfortable level before starting.',
            style: TextStyle(fontSize: 12, color: Soft.muted),
          ),
        ],
      ),
    );
  }

  Widget _sessionCard(PlannedSession session, int sessionIndex) {
    return Card(
      color: Colors.white,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(session.title, style: const TextStyle(fontWeight: FontWeight.w800, color: Soft.ink)),
            const SizedBox(height: 8),
            for (var exerciseIndex = 0; exerciseIndex < session.exercises.length; exerciseIndex++)
              Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: Row(
                  children: [
                    const Icon(Icons.fitness_center, size: 17, color: Soft.skyDeep),
                    const SizedBox(width: 8),
                    Expanded(child: Text(session.exercises[exerciseIndex].name)),
                    Text('${session.exercises[exerciseIndex].sets} × ${session.exercises[exerciseIndex].reps}',
                      style: const TextStyle(color: Soft.muted)),
                    PopupMenuButton<String>(
                      enabled: !_saving,
                      onSelected: (action) {
                        if (action == 'edit') _editExercise(sessionIndex, exerciseIndex);
                        if (action == 'replace') _replaceExercise(sessionIndex, exerciseIndex);
                        if (action == 'remove') _removeExercise(sessionIndex, exerciseIndex);
                      },
                      itemBuilder: (_) => const [
                        PopupMenuItem(value: 'edit', child: Text('Edit sets / reps / rest')),
                        PopupMenuItem(value: 'replace', child: Text('Replace exercise')),
                        PopupMenuItem(value: 'remove', child: Text('Remove exercise')),
                      ],
                    ),
                  ],
                ),
              ),
            const SizedBox(height: 8),
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton.icon(
                onPressed: _saving ? null : () => _addExercise(sessionIndex),
                icon: const Icon(Icons.add),
                label: const Text('Add exercise'),
              ),
            ),
            OutlinedButton.icon(
              onPressed: session.exercises.isEmpty ? null : () => Navigator.of(context).push(
                MaterialPageRoute(
                  builder: (_) => PlayerExerciseSelectionScreen(
                    customExercises: _customExercises,
                    initialExercises: session.exercises.map((exercise) => SessionExercise(
                      exerciseId: exercise.exerciseId,
                      displayName: exercise.name,
                      targetReps: exercise.reps,
                      plannedSets: exercise.sets,
                      restBetweenSets: Duration(seconds: exercise.restSeconds),
                      restBetweenExercises: const Duration(seconds: 90),
                    )).toList(),
                  ),
                ),
              ),
              icon: const Icon(Icons.play_arrow_rounded),
              label: const Text('Start this planned session'),
            ),
          ],
        ),
      ),
    );
  }
}
