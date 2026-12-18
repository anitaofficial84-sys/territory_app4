import 'package:flutter/material.dart';

import '../session_controller.dart';
import '../session_state.dart';

class PausedView extends StatelessWidget {
  const PausedView({
    super.key,
    required this.controller,
    required this.onDiscard,
  });

  final WorkoutSessionController controller;
  final VoidCallback onDiscard;

  Future<void> _onFinishEarly(BuildContext context) async {
    controller.resume();
    final status = controller.status;
    if (status != PlayerState.active && status != PlayerState.resting) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Cannot finish — resume failed')),
        );
      }
      return;
    }
    await controller.finishEarly();
  }

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text('Paused',
                style: Theme.of(context).textTheme.headlineMedium),
            const SizedBox(height: 32),
            FilledButton(
              onPressed: controller.resume,
              child: const Text('Resume'),
            ),
            const SizedBox(height: 12),
            OutlinedButton(
              onPressed: () => _onFinishEarly(context),
              child: const Text('Finish Early'),
            ),
            const SizedBox(height: 12),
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
