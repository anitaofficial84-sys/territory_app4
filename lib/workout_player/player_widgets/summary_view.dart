import 'dart:async';

import 'package:flutter/material.dart';

import '../../strength_models.dart';
import '../../workout_store.dart';
import '../../workout_sync.dart';
import '../workout_persistence.dart';
import '../session_controller.dart';
import '../session_state.dart';

typedef WorkoutSaveCallback = Future<void> Function(
  Workout workout, {
  String? ownerId,
});

class SummaryView extends StatefulWidget {
  const SummaryView({
    super.key,
    required this.controller,
    required this.onExit,
    this.saveWorkout,
  });

  final WorkoutSessionController controller;
  final VoidCallback onExit;
  final WorkoutSaveCallback? saveWorkout;

  @override
  State<SummaryView> createState() => _SummaryViewState();
}

class _SummaryViewState extends State<SummaryView> {
  String? _saveError;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) unawaited(_attemptSave());
    });
  }

  Future<void> _attemptSave() async {
    if (widget.controller.saveState != SaveState.notSaved) return;
    final workout = buildWorkoutFromSession(widget.controller.session);
    if (workout == null) {
      if (mounted) setState(() => _saveError = null);
      return;
    }

    widget.controller.markSaving();
    if (mounted) setState(() => _saveError = null);
    final ownerId = WorkoutStore.currentOwnerId();

    try {
      await (widget.saveWorkout ?? WorkoutStore.save)(
        workout,
        ownerId: ownerId,
      );
      widget.controller.markSaved();
      unawaited(syncPlayerWorkoutBestEffort(
        workout,
        (saved) => WorkoutSync.pushWorkout(saved, ownerId: ownerId),
      ));
    } catch (_) {
      widget.controller.markNotSaved();
      if (mounted) {
        setState(() {
          _saveError =
              'Could not save this workout. Your session is still here. Retry the save.';
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final session = widget.controller.session;
    final workout = buildWorkoutFromSession(session);
    final hasCompletedSets = workout != null;
    final saveState = widget.controller.saveState;
    final finishedAt = session.finishedAt ?? session.startedAt;
    final duration = finishedAt.difference(session.startedAt);
    final totalSets = session.completedByExerciseId.values
        .fold<int>(0, (n, list) => n + list.length);
    final canExit = !hasCompletedSets || saveState == SaveState.saved;

    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('Workout Complete',
              style: Theme.of(context).textTheme.headlineSmall),
          const SizedBox(height: 8),
          Text('Duration: ' + _formatDuration(duration)),
          Text('Exercises: ' + session.exercises.length.toString()),
          Text('Sets completed: ' + totalSets.toString()),
          const Divider(height: 32),
          for (final ex in session.exercises) _buildExerciseRow(context, ex),
          const SizedBox(height: 16),
          if (!hasCompletedSets)
            const Text(
              'No completed sets to save. This session will not be added to workout history.',
            )
          else if (saveState == SaveState.saved)
            const Text('Saved to workout history.')
          else if (saveState == SaveState.saving)
            const Row(
              children: [
                SizedBox(
                  width: 16,
                  height: 16,
                  child: Icon(Icons.save_outlined, size: 16),
                ),
                SizedBox(width: 10),
                Expanded(child: Text('Saving workout...')),
              ],
            )
          else
            Text(_saveError ?? 'Preparing workout save...'),
          if (hasCompletedSets &&
              saveState == SaveState.notSaved &&
              _saveError != null) ...[
            const SizedBox(height: 8),
            FilledButton.icon(
              onPressed: _attemptSave,
              icon: const Icon(Icons.refresh),
              label: const Text('Retry save'),
            ),
          ],
          const SizedBox(height: 8),
          OutlinedButton(
            onPressed: canExit ? widget.onExit : null,
            child: const Text('Done'),
          ),
        ],
      ),
    );
  }

  Widget _buildExerciseRow(BuildContext context, SessionExercise ex) {
    final session = widget.controller.session;
    final completedSets =
        session.completedByExerciseId[ex.exerciseId] ?? const [];
    final isSkipped = session.skippedExerciseIds.contains(ex.exerciseId);
    final completedCount = completedSets.length;
    final plannedCount = ex.plannedSets;
    final isCompleted = completedCount >= plannedCount;
    final isPartial =
        !isSkipped && completedCount > 0 && completedCount < plannedCount;
    final isNotAttempted = !isSkipped && completedCount == 0;
    final theme = Theme.of(context);
    final primary = theme.colorScheme.onSurface;
    final secondary = theme.colorScheme.onSurfaceVariant;

    String marker;
    TextStyle markerStyle;
    if (isSkipped) {
      marker = 'Skipped';
      markerStyle = TextStyle(color: secondary, fontSize: 13, fontStyle: FontStyle.italic);
    } else if (isCompleted) {
      marker = 'Completed';
      markerStyle = TextStyle(color: primary, fontSize: 13, fontWeight: FontWeight.w600);
    } else if (isPartial) {
      marker = 'Partial';
      markerStyle = TextStyle(color: primary, fontSize: 13, fontWeight: FontWeight.w500);
    } else if (isNotAttempted) {
      marker = 'Not attempted';
      markerStyle = TextStyle(color: secondary, fontSize: 13);
    } else {
      marker = '—';
      markerStyle = TextStyle(color: secondary, fontSize: 13);
    }

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(ex.displayName,
              style: theme.textTheme.bodyLarge?.copyWith(color: primary)),
          const SizedBox(height: 2),
          Row(
            children: [
              Text(marker, style: markerStyle),
              Text(' · ', style: TextStyle(color: secondary, fontSize: 13)),
              Text(
                completedCount.toString() + '/' + plannedCount.toString() + ' sets',
                style: TextStyle(color: secondary, fontSize: 13),
              ),
            ],
          ),
        ],
      ),
    );
  }

  String _formatDuration(Duration d) {
    final minutes = d.inMinutes;
    if (minutes < 1) return '< 1 min';
    return minutes.toString() + ' min';
  }
}
