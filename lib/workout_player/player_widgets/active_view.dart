import 'package:flutter/material.dart';

import '../session_controller.dart';

class ActiveView extends StatefulWidget {
  const ActiveView({
    super.key,
    required this.controller,
    required this.onDiscard,
  });

  final WorkoutSessionController controller;
  final VoidCallback onDiscard;

  @override
  State<ActiveView> createState() => _ActiveViewState();
}

class _ActiveViewState extends State<ActiveView> {
  final _weightCtrl = TextEditingController(text: '0');
  final _repsCtrl = TextEditingController();
  final _rpeCtrl = TextEditingController();
  bool _warmup = false;

  @override
  void dispose() {
    _weightCtrl.dispose();
    _repsCtrl.dispose();
    _rpeCtrl.dispose();
    super.dispose();
  }

  void _showError(String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message)),
    );
  }

  void _onDone() {
    final weightRaw = _weightCtrl.text.trim();
    final weight = weightRaw.isEmpty ? 0.0 : double.tryParse(weightRaw);
    if (weight == null || !weight.isFinite || weight < 0) {
      _showError('Weight must be a number >= 0');
      return;
    }

    final reps = int.tryParse(_repsCtrl.text.trim());
    if (reps == null || reps <= 0) {
      _showError('Enter valid reps (> 0)');
      return;
    }

    final rpeRaw = _rpeCtrl.text.trim();
    double? rpe;
    if (rpeRaw.isNotEmpty) {
      rpe = double.tryParse(rpeRaw);
      if (rpe == null || !rpe.isFinite || rpe < 0 || rpe > 10) {
        _showError('RPE must be a number between 0 and 10');
        return;
      }
    }

    try {
      widget.controller.markSetDone(
        weightKg: weight,
        reps: reps,
        rpe: rpe,
        warmup: _warmup,
      );
    } catch (e) {
      _showError(e.toString());
    }
  }

  @override
  Widget build(BuildContext context) {
    final session = widget.controller.session;
    final isHistory = widget.controller.isViewingHistory;
    final displayIdx = isHistory
        ? session.viewingExerciseIndex
        : session.progressExerciseIndex;

    if (displayIdx < 0 || displayIdx >= session.exercises.length) {
      return const Center(child: Text('Invalid state'));
    }
    final exercise = session.exercises[displayIdx];

    final completedCount =
        session.completedByExerciseId[exercise.exerciseId]?.length ?? 0;
    final displaySetNumber =
        isHistory ? completedCount : session.progressSetIndex + 1;

    final setLabel = isHistory
        ? 'Set ' + displaySetNumber.toString() +
            ' of ' + exercise.plannedSets.toString() + ' · completed'
        : 'Set ' + displaySetNumber.toString() +
            ' of ' + exercise.plannedSets.toString() +
            ' · target ' + exercise.targetReps.toString() + ' reps';

    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            exercise.displayName,
            style: Theme.of(context).textTheme.headlineSmall,
          ),
          const SizedBox(height: 4),
          Text(setLabel, style: Theme.of(context).textTheme.bodyMedium),
          if (isHistory) ...[
            const SizedBox(height: 8),
            Chip(
              label: const Text('Viewing past set (read-only)'),
              backgroundColor:
                  Theme.of(context).colorScheme.surfaceContainerHighest,
            ),
          ],
          const SizedBox(height: 16),
          TextField(
            controller: _weightCtrl,
            enabled: !isHistory,
            keyboardType:
                const TextInputType.numberWithOptions(decimal: true),
            decoration: const InputDecoration(
              labelText: 'Weight (kg)',
              border: OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _repsCtrl,
            enabled: !isHistory,
            keyboardType: TextInputType.number,
            decoration: const InputDecoration(
              labelText: 'Reps done',
              border: OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _rpeCtrl,
            enabled: !isHistory,
            keyboardType:
                const TextInputType.numberWithOptions(decimal: true),
            decoration: const InputDecoration(
              labelText: 'RPE (optional)',
              border: OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 8),
          CheckboxListTile(
            value: _warmup,
            onChanged: isHistory
                ? null
                : (v) => setState(() => _warmup = v ?? false),
            title: const Text('Warmup set'),
            contentPadding: EdgeInsets.zero,
            controlAffinity: ListTileControlAffinity.leading,
          ),
          const SizedBox(height: 16),
          OutlinedButton(
            onPressed: isHistory ? null : widget.onDiscard,
            child: const Text('Discard Workout'),
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: OutlinedButton(
                  onPressed: isHistory
                      ? null
                      : widget.controller.skipExercise,
                  child: const Text('Skip Exercise'),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: OutlinedButton(
                  onPressed: widget.controller.pause,
                  child: const Text('Pause'),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          FilledButton(
            onPressed: isHistory ? null : _onDone,
            child: const Text('Done'),
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              Expanded(
                child: OutlinedButton(
                  onPressed: widget.controller.goToPreviousExercise,
                  child: const Text('Previous'),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: OutlinedButton(
                  onPressed: widget.controller.goToNextExercise,
                  child: const Text('Next'),
                ),
              ),
            ],
          ),
          if (isHistory) ...[
            const SizedBox(height: 8),
            TextButton(
              onPressed: widget.controller.returnToCurrentFromHistory,
              child: const Text('Return to Current'),
            ),
          ],
        ],
      ),
    );
  }
}