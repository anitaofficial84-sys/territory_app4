import 'package:flutter/material.dart';

import 'exercise.dart';
import 'exercise_guide.dart';
import 'exercise_guide_screen.dart';
import 'exercise_labels.dart';
import 'ui_kit.dart';

/// Metadata details for any built-in or user-created exercise.
/// Illustrated instructions are shown only when a matching authored guide exists.
class ExerciseDetailScreen extends StatelessWidget {
  const ExerciseDetailScreen({super.key, required this.exercise});

  final Exercise exercise;

  ExerciseGuide? _guideForExercise() {
    for (final guide in kExerciseGuides) {
      if (guide.id == exercise.id) return guide;
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final guide = _guideForExercise();
    return Scaffold(
      backgroundColor: Soft.bg,
      appBar: AppBar(
        title: const Text('Exercise details'),
        backgroundColor: Soft.bg,
        foregroundColor: Soft.ink,
        elevation: 0,
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 28),
        children: [
          Card(
            color: Colors.white,
            child: Padding(
              padding: const EdgeInsets.all(18),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          exercise.name,
                          style: const TextStyle(
                            color: Soft.ink,
                            fontSize: 20,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                      if (exercise.isCustom)
                        const Chip(label: Text('Custom')),
                    ],
                  ),
                  const SizedBox(height: 16),
                  _DetailRow(
                    label: 'Primary muscle',
                    value: muscleGroupLabel(exercise.primaryMuscle),
                  ),
                  const SizedBox(height: 12),
                  _DetailRow(
                    label: 'Equipment',
                    value: equipmentLabel(exercise.equipment),
                  ),
                  if (exercise.secondaryMuscles.isNotEmpty) ...[
                    const SizedBox(height: 12),
                    _DetailRow(
                      label: 'Supporting muscles',
                      value: exercise.secondaryMuscles
                          .map(muscleGroupLabel)
                          .join(', '),
                    ),
                  ],
                  if (exercise.aliases.isNotEmpty) ...[
                    const SizedBox(height: 12),
                    _DetailRow(
                      label: 'Also known as',
                      value: exercise.aliases.join(', '),
                    ),
                  ],
                ],
              ),
            ),
          ),
          const SizedBox(height: 16),
          if (guide != null)
            Card(
              color: Colors.white,
              child: ListTile(
                leading: const Icon(Icons.ondemand_video_outlined),
                title: const Text('Illustrated form guide'),
                subtitle: const Text('Steps, muscle focus and common mistakes'),
                trailing: const Icon(Icons.chevron_right_rounded),
                onTap: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => ExerciseGuideDetailScreen(guide: guide),
                  ),
                ),
              ),
            )
          else
            Card(
              color: Colors.white,
              child: const Padding(
                padding: EdgeInsets.all(16),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(Icons.info_outline, color: Soft.muted),
                    SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        'An illustrated step-by-step form guide is not available for this exercise yet. This page shows verified catalogue details only.',
                        style: TextStyle(color: Soft.ink),
                      ),
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _DetailRow extends StatelessWidget {
  const _DetailRow({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: const TextStyle(
            color: Soft.muted,
            fontSize: 12,
            fontWeight: FontWeight.w600,
          ),
        ),
        const SizedBox(height: 3),
        Text(
          value,
          style: const TextStyle(
            color: Soft.ink,
            fontSize: 15,
            fontWeight: FontWeight.w600,
          ),
        ),
      ],
    );
  }
}
