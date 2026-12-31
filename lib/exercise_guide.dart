/// Illustrated form guides for the Exercise Guide screens.
///
/// Guides are keyed by the catalogue exercise id where one exists
/// (for example `bw_push_up`). Pose images live in `assets/exercises/` and are
/// cross-faded in the app: two poses for a repetition exercise, one for a hold.
library;

import 'exercise.dart';

enum GuideMotion { reps, hold }

class ExerciseGuide {
  const ExerciseGuide({
    required this.id,
    required this.name,
    required this.poseAssets,
    required this.motion,
    required this.primary,
    this.secondary = const <MuscleGroup>[],
    required this.steps,
    required this.mistakes,
    required this.tip,
  });

  final String id;
  final String name;

  /// Start pose first, end pose second; a single entry for a hold.
  final List<String> poseAssets;
  final GuideMotion motion;
  final List<MuscleGroup> primary;
  final List<MuscleGroup> secondary;
  final List<String> steps;
  final List<String> mistakes;
  final String tip;
}

const List<ExerciseGuide> kExerciseGuides = <ExerciseGuide>[
  ExerciseGuide(
    id: 'bw_push_up',
    name: 'Push-Up',
    poseAssets: <String>[
      'assets/exercises/push_up_top.jpg',
      'assets/exercises/push_up_bottom.jpg',
    ],
    motion: GuideMotion.reps,
    primary: <MuscleGroup>[MuscleGroup.chest],
    secondary: <MuscleGroup>[MuscleGroup.triceps, MuscleGroup.shoulders],
    steps: <String>[
      'Start in a high plank with your hands just wider than your shoulders and your body in one straight line.',
      'Brace your core and squeeze your glutes so your hips stay level.',
      'Lower your chest toward the floor with your elbows at about 45 degrees from your body.',
      'Stop when your chest is just above the floor.',
      'Press the floor away to return to the start, keeping your body straight.',
    ],
    mistakes: <String>[
      'Hips sagging toward the floor or piking up',
      'Elbows flaring straight out to the sides',
      'Head dropping or neck craning forward',
      'Only going down a few centimetres',
      'Hands placed too far in front of the shoulders',
    ],
    tip:
        'Too hard? Put your hands on a bench or sofa to make it easier, then work your way down to the floor.',
  ),
  ExerciseGuide(
    id: 'bw_squat',
    name: 'Bodyweight Squat',
    poseAssets: <String>[
      'assets/exercises/squat_top.jpg',
      'assets/exercises/squat_bottom.jpg',
    ],
    motion: GuideMotion.reps,
    primary: <MuscleGroup>[MuscleGroup.quads, MuscleGroup.glutes],
    secondary: <MuscleGroup>[MuscleGroup.hamstrings, MuscleGroup.core],
    steps: <String>[
      'Stand with your feet about shoulder-width apart and your toes turned out slightly.',
      'Brace your core, keep your chest tall and reach your arms forward for balance.',
      'Push your hips back and bend your knees, lowering until your thighs are about parallel to the floor.',
      'Keep your knees in line with your toes and your heels flat on the floor.',
      'Drive through your whole foot to stand back up tall.',
    ],
    mistakes: <String>[
      'Knees caving inward',
      'Heels lifting off the floor',
      'Chest dropping and lower back rounding',
      'Stopping well above parallel',
      'Weight shifting onto the toes',
    ],
    tip:
        'If your heels lift, squat a little less deep or stand with your heels on a thin book until your ankles loosen up.',
  ),
  ExerciseGuide(
    id: 'bw_plank',
    name: 'Forearm Plank',
    poseAssets: <String>['assets/exercises/plank.jpg'],
    motion: GuideMotion.hold,
    primary: <MuscleGroup>[MuscleGroup.core],
    secondary: <MuscleGroup>[MuscleGroup.shoulders, MuscleGroup.glutes],
    steps: <String>[
      'Place your forearms flat on the floor with your elbows directly under your shoulders.',
      'Step your feet back so your body forms one straight line from head to heels.',
      'Squeeze your glutes and pull your belly button toward your spine.',
      'Look at the floor a little ahead of your hands and keep breathing steadily.',
      'Hold, and stop the set when your form starts to break down.',
    ],
    mistakes: <String>[
      'Hips sagging toward the floor',
      'Hips lifted too high',
      'Holding your breath',
      'Neck dropping or looking forward',
      'Shoulders sinking between the shoulder blades',
    ],
    tip:
        'Start with short holds of 20 to 30 seconds and add a few seconds each time you do it.',
  ),
];

/// Returns the guide for a catalogue exercise id, or null when none exists.
ExerciseGuide? guideForExerciseId(String id) {
  for (final guide in kExerciseGuides) {
    if (guide.id == id) {
      return guide;
    }
  }
  return null;
}
