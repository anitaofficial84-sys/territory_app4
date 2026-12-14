import 'package:flutter/material.dart';

import '../session_controller.dart';
import '../session_state.dart';

class SummaryView extends StatelessWidget {
  const SummaryView({
    super.key,
    required this.controller,
    required this.onRetrySave,
    required this.onExit,
  });

  final WorkoutSessionController controller;
  final VoidCallback onRetrySave;
  final VoidCallback onExit;

  @override
  Widget build(BuildContext context) {
    final session = controller.session;
    final finishedAt = session.finishedAt ?? session.startedAt;
    final duration = finishedAt.difference(session.startedAt);
    final totalSets = session.completedByExerciseId.values
        .fold<int>(0, (n, list) => n + list.length);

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
          for (final ex in session.exercises)
            _buildExerciseRow(context, ex),
          const SizedBox(height: 24),
          if (totalSets == 0)
            const Text('No completed sets to save.')
          else if (controller.saveState == SaveState.saved)
            const Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(Icons.check_circle_outline),
                SizedBox(width: 8),
                Text('Saved to workout history'),
              ],
            )
          else ...[
            if (controller.saveError != null) ...[
              Text(
                controller.saveError!,
                textAlign: TextAlign.center,
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
              const SizedBox(height: 8),
            ],
            FilledButton(
              onPressed: controller.saveState == SaveState.saving
                  ? null
                  : onRetrySave,
              child: Text(controller.saveState == SaveState.saving
                  ? 'Saving workout…'
                  : controller.saveError == null
                      ? 'Save Workout'
                      : 'Retry Save'),
            ),
          ],
          const SizedBox(height: 8),
          OutlinedButton(
            onPressed: onExit,
            child: Text(totalSets == 0 ||
                    controller.saveState == SaveState.saved
                ? 'Done'
                : 'Exit without saving'),
          ),
        ],
      ),
    );
  }

  Widget _buildExerciseRow(BuildContext context, SessionExercise ex) {
    final session = controller.session;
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
      markerStyle = TextStyle(
        color: secondary,
        fontSize: 13,
        fontStyle: FontStyle.italic,
      );
    } else if (isCompleted) {
      marker = 'Completed';
      markerStyle = TextStyle(
        color: primary,
        fontSize: 13,
        fontWeight: FontWeight.w600,
      );
    } else if (isPartial) {
      marker = 'Partial';
      markerStyle = TextStyle(
        color: primary,
        fontSize: 13,
        fontWeight: FontWeight.w500,
      );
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
          Text(
            ex.displayName,
            style: theme.textTheme.bodyLarge?.copyWith(color: primary),
          ),
          const SizedBox(height: 2),
          Row(
            children: [
              Text(marker, style: markerStyle),
              Text(' · ',
                  style: TextStyle(color: secondary, fontSize: 13)),
              Text(
                completedCount.toString() +
                    '/' +
                    plannedCount.toString() +
                    ' sets',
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
