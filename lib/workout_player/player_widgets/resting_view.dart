import 'package:flutter/material.dart';

import '../session_controller.dart';

class RestingView extends StatelessWidget {
  const RestingView({
    super.key,
    required this.controller,
    required this.onDiscard,
  });

  final WorkoutSessionController controller;
  final VoidCallback onDiscard;

  @override
  Widget build(BuildContext context) {
    final session = controller.session;
    final exIdx = session.progressExerciseIndex;
    final setNumber = session.progressSetIndex + 1;

    String nextLabel = 'Next set';
    if (exIdx >= 0 && exIdx < session.exercises.length) {
      nextLabel = 'Next: ' +
          session.exercises[exIdx].displayName +
          ' · Set ' + setNumber.toString();
    }

    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text('Rest',
                style: Theme.of(context).textTheme.headlineMedium),
            const SizedBox(height: 8),
            Text(
              (controller.remainingRest.inMilliseconds / Duration.millisecondsPerSecond).ceil().toString() + 's',
              style: Theme.of(context).textTheme.displayMedium,
            ),
            const SizedBox(height: 8),
            Text(nextLabel,
                style: Theme.of(context).textTheme.bodyLarge,
                textAlign: TextAlign.center),
            const SizedBox(height: 32),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                OutlinedButton(
                  onPressed: controller.skipRest,
                  child: const Text('Skip Rest'),
                ),
                const SizedBox(width: 12),
                OutlinedButton(
                  onPressed: controller.pause,
                  child: const Text('Pause'),
                ),
              ],
            ),
            const SizedBox(height: 24),
            TextButton(
              onPressed: onDiscard,
              child: const Text('Discard Workout'),
            ),
          ],
        ),
      ),
    );
  }
}