import 'dart:ui' show Offset;

/// A stick-figure skeleton in a unit square: x goes right, y goes down and the
/// ground is at y = 0.94. Limb A is the near side, limb B the far side.
class Pose {
  const Pose(
    this.head,
    this.neck,
    this.hip,
    this.elbowA,
    this.handA,
    this.elbowB,
    this.handB,
    this.kneeA,
    this.footA,
    this.kneeB,
    this.footB,
  );

  final Offset head;
  final Offset neck;
  final Offset hip;
  final Offset elbowA;
  final Offset handA;
  final Offset elbowB;
  final Offset handB;
  final Offset kneeA;
  final Offset footA;
  final Offset kneeB;
  final Offset footB;

  List<Offset> get joints => [
        head,
        neck,
        hip,
        elbowA,
        handA,
        elbowB,
        handB,
        kneeA,
        footA,
        kneeB,
        footB,
      ];

  /// Same pose with the near and far legs swapped (for alternating moves).
  Pose swapLegs() => Pose(head, neck, hip, elbowA, handA, elbowB, handB, kneeB, footB, kneeA, footA);

  static Pose lerp(Pose a, Pose b, double t) {
    Offset l(Offset x, Offset y) => Offset.lerp(x, y, t)!;
    return Pose(
      l(a.head, b.head),
      l(a.neck, b.neck),
      l(a.hip, b.hip),
      l(a.elbowA, b.elbowA),
      l(a.handA, b.handA),
      l(a.elbowB, b.elbowB),
      l(a.handB, b.handB),
      l(a.kneeA, b.kneeA),
      l(a.footA, b.footA),
      l(a.kneeB, b.kneeB),
      l(a.footB, b.footB),
    );
  }
}

enum ExerciseMode { reps, timed }

/// Muscle groups that get highlighted in the animation.
enum Muscle { legs, arms, core }

class Exercise {
  const Exercise({
    required this.id,
    required this.name,
    required this.mode,
    required this.how,
    required this.tip,
    required this.focus,
    required this.frames,
    required this.muscles,
    required this.cycleMs,
    this.repsPerCycle = 1,
  });

  final String id;
  final String name;
  final ExerciseMode mode;
  final String how;
  final String tip;
  final String focus;
  final List<Pose> frames;
  final Set<Muscle> muscles;

  /// Time for one full loop through [frames].
  final int cycleMs;

  /// How many reps one loop contains (2 for alternating lunges).
  final int repsPerCycle;
}

// head, neck, hip, elbowA, handA, elbowB, handB, kneeA, footA, kneeB, footB
const Pose _jackDown = Pose(
  Offset(0.50, 0.12), Offset(0.50, 0.22), Offset(0.50, 0.55),
  Offset(0.43, 0.38), Offset(0.44, 0.54),
  Offset(0.57, 0.38), Offset(0.56, 0.54),
  Offset(0.48, 0.74), Offset(0.47, 0.92),
  Offset(0.52, 0.74), Offset(0.53, 0.92),
);

const Pose _jackUp = Pose(
  Offset(0.50, 0.12), Offset(0.50, 0.22), Offset(0.50, 0.55),
  Offset(0.38, 0.14), Offset(0.32, 0.03),
  Offset(0.62, 0.14), Offset(0.68, 0.03),
  Offset(0.38, 0.74), Offset(0.30, 0.92),
  Offset(0.62, 0.74), Offset(0.70, 0.92),
);

const Pose _squatStand = Pose(
  Offset(0.40, 0.12), Offset(0.42, 0.22), Offset(0.40, 0.55),
  Offset(0.52, 0.36), Offset(0.64, 0.36),
  Offset(0.52, 0.36), Offset(0.64, 0.36),
  Offset(0.44, 0.74), Offset(0.48, 0.92),
  Offset(0.44, 0.74), Offset(0.48, 0.92),
);

const Pose _squatDown = Pose(
  Offset(0.36, 0.30), Offset(0.40, 0.39), Offset(0.28, 0.64),
  Offset(0.52, 0.42), Offset(0.64, 0.42),
  Offset(0.52, 0.42), Offset(0.64, 0.42),
  Offset(0.58, 0.68), Offset(0.48, 0.92),
  Offset(0.58, 0.68), Offset(0.48, 0.92),
);

const Pose _pushUp = Pose(
  Offset(0.87, 0.36), Offset(0.78, 0.42), Offset(0.45, 0.58),
  Offset(0.79, 0.61), Offset(0.80, 0.80),
  Offset(0.79, 0.61), Offset(0.80, 0.80),
  Offset(0.275, 0.69), Offset(0.10, 0.80),
  Offset(0.275, 0.69), Offset(0.10, 0.80),
);

const Pose _pushDown = Pose(
  Offset(0.87, 0.62), Offset(0.78, 0.66), Offset(0.45, 0.72),
  Offset(0.68, 0.76), Offset(0.80, 0.80),
  Offset(0.68, 0.76), Offset(0.80, 0.80),
  Offset(0.275, 0.76), Offset(0.10, 0.80),
  Offset(0.275, 0.76), Offset(0.10, 0.80),
);

const Pose _plankHigh = Pose(
  Offset(0.84, 0.43), Offset(0.74, 0.49), Offset(0.42, 0.56),
  Offset(0.74, 0.78), Offset(0.86, 0.80),
  Offset(0.74, 0.78), Offset(0.86, 0.80),
  Offset(0.26, 0.68), Offset(0.10, 0.80),
  Offset(0.26, 0.68), Offset(0.10, 0.80),
);

const Pose _plankLow = Pose(
  Offset(0.84, 0.46), Offset(0.74, 0.52), Offset(0.42, 0.63),
  Offset(0.74, 0.78), Offset(0.86, 0.80),
  Offset(0.74, 0.78), Offset(0.86, 0.80),
  Offset(0.26, 0.72), Offset(0.10, 0.80),
  Offset(0.26, 0.72), Offset(0.10, 0.80),
);

const Pose _lungeStand = Pose(
  Offset(0.50, 0.12), Offset(0.50, 0.22), Offset(0.50, 0.55),
  Offset(0.50, 0.38), Offset(0.50, 0.52),
  Offset(0.50, 0.38), Offset(0.50, 0.52),
  Offset(0.52, 0.74), Offset(0.52, 0.92),
  Offset(0.48, 0.74), Offset(0.48, 0.92),
);

const Pose _lungeDown = Pose(
  Offset(0.52, 0.26), Offset(0.52, 0.36), Offset(0.52, 0.64),
  Offset(0.52, 0.48), Offset(0.52, 0.60),
  Offset(0.52, 0.48), Offset(0.52, 0.60),
  Offset(0.72, 0.70), Offset(0.72, 0.92),
  Offset(0.40, 0.86), Offset(0.22, 0.92),
);

const Pose _climbA = Pose(
  Offset(0.87, 0.36), Offset(0.78, 0.42), Offset(0.45, 0.58),
  Offset(0.79, 0.61), Offset(0.80, 0.80),
  Offset(0.79, 0.61), Offset(0.80, 0.80),
  Offset(0.62, 0.68), Offset(0.56, 0.80),
  Offset(0.275, 0.69), Offset(0.10, 0.80),
);

const Pose _climbB = Pose(
  Offset(0.87, 0.36), Offset(0.78, 0.42), Offset(0.45, 0.58),
  Offset(0.79, 0.61), Offset(0.80, 0.80),
  Offset(0.79, 0.61), Offset(0.80, 0.80),
  Offset(0.275, 0.69), Offset(0.10, 0.80),
  Offset(0.62, 0.68), Offset(0.56, 0.80),
);

const Pose _kneeLeft = Pose(
  Offset(0.50, 0.12), Offset(0.50, 0.22), Offset(0.50, 0.55),
  Offset(0.38, 0.40), Offset(0.40, 0.28),
  Offset(0.62, 0.40), Offset(0.60, 0.52),
  Offset(0.43, 0.56), Offset(0.44, 0.72),
  Offset(0.55, 0.74), Offset(0.55, 0.92),
);

const Pose _kneeRight = Pose(
  Offset(0.50, 0.12), Offset(0.50, 0.22), Offset(0.50, 0.55),
  Offset(0.38, 0.40), Offset(0.40, 0.52),
  Offset(0.62, 0.40), Offset(0.60, 0.28),
  Offset(0.45, 0.74), Offset(0.45, 0.92),
  Offset(0.57, 0.56), Offset(0.56, 0.72),
);

const Pose _bridgeDown = Pose(
  Offset(0.11, 0.84), Offset(0.20, 0.84), Offset(0.50, 0.84),
  Offset(0.34, 0.86), Offset(0.46, 0.87),
  Offset(0.34, 0.86), Offset(0.46, 0.87),
  Offset(0.68, 0.62), Offset(0.78, 0.88),
  Offset(0.68, 0.62), Offset(0.78, 0.88),
);

const Pose _bridgeUp = Pose(
  Offset(0.11, 0.84), Offset(0.20, 0.84), Offset(0.50, 0.62),
  Offset(0.34, 0.86), Offset(0.46, 0.87),
  Offset(0.34, 0.86), Offset(0.46, 0.87),
  Offset(0.70, 0.64), Offset(0.78, 0.88),
  Offset(0.70, 0.64), Offset(0.78, 0.88),
);

const Pose _sideStand = Pose(
  Offset(0.46, 0.12), Offset(0.48, 0.22), Offset(0.46, 0.55),
  Offset(0.48, 0.38), Offset(0.48, 0.52),
  Offset(0.48, 0.38), Offset(0.48, 0.52),
  Offset(0.48, 0.74), Offset(0.50, 0.92),
  Offset(0.48, 0.74), Offset(0.50, 0.92),
);

const Pose _burpeeCrouch = Pose(
  Offset(0.57, 0.44), Offset(0.50, 0.50), Offset(0.30, 0.72),
  Offset(0.58, 0.70), Offset(0.66, 0.90),
  Offset(0.58, 0.70), Offset(0.66, 0.90),
  Offset(0.50, 0.76), Offset(0.40, 0.92),
  Offset(0.50, 0.76), Offset(0.40, 0.92),
);

const Pose _burpeeJump = Pose(
  Offset(0.48, 0.14), Offset(0.49, 0.24), Offset(0.48, 0.54),
  Offset(0.51, 0.14), Offset(0.52, 0.03),
  Offset(0.51, 0.14), Offset(0.52, 0.03),
  Offset(0.50, 0.72), Offset(0.50, 0.86),
  Offset(0.50, 0.72), Offset(0.50, 0.86),
);

const Pose _crunchDown = Pose(
  Offset(0.12, 0.84), Offset(0.20, 0.84), Offset(0.50, 0.84),
  Offset(0.22, 0.72), Offset(0.14, 0.78),
  Offset(0.22, 0.72), Offset(0.14, 0.78),
  Offset(0.68, 0.62), Offset(0.78, 0.88),
  Offset(0.68, 0.62), Offset(0.78, 0.88),
);

const Pose _crunchUp = Pose(
  Offset(0.25, 0.60), Offset(0.32, 0.66), Offset(0.50, 0.84),
  Offset(0.36, 0.52), Offset(0.28, 0.56),
  Offset(0.36, 0.52), Offset(0.28, 0.56),
  Offset(0.68, 0.62), Offset(0.78, 0.88),
  Offset(0.68, 0.62), Offset(0.78, 0.88),
);

const Pose _legDown = Pose(
  Offset(0.12, 0.84), Offset(0.20, 0.84), Offset(0.50, 0.84),
  Offset(0.34, 0.86), Offset(0.46, 0.87),
  Offset(0.34, 0.86), Offset(0.46, 0.87),
  Offset(0.71, 0.85), Offset(0.92, 0.86),
  Offset(0.71, 0.85), Offset(0.92, 0.86),
);

const Pose _legUp = Pose(
  Offset(0.12, 0.84), Offset(0.20, 0.84), Offset(0.50, 0.84),
  Offset(0.34, 0.86), Offset(0.46, 0.87),
  Offset(0.34, 0.86), Offset(0.46, 0.87),
  Offset(0.50, 0.63), Offset(0.50, 0.42),
  Offset(0.50, 0.63), Offset(0.50, 0.42),
);

const Pose _supermanDown = Pose(
  Offset(0.86, 0.83), Offset(0.78, 0.84), Offset(0.45, 0.84),
  Offset(0.88, 0.84), Offset(0.96, 0.85),
  Offset(0.88, 0.84), Offset(0.96, 0.85),
  Offset(0.28, 0.85), Offset(0.12, 0.86),
  Offset(0.28, 0.85), Offset(0.12, 0.86),
);

const Pose _supermanUp = Pose(
  Offset(0.86, 0.70), Offset(0.78, 0.74), Offset(0.45, 0.84),
  Offset(0.88, 0.70), Offset(0.96, 0.66),
  Offset(0.88, 0.70), Offset(0.96, 0.66),
  Offset(0.28, 0.78), Offset(0.12, 0.70),
  Offset(0.28, 0.78), Offset(0.12, 0.70),
);

const Pose _jumpSquat = Pose(
  Offset(0.40, 0.06), Offset(0.42, 0.16), Offset(0.40, 0.46),
  Offset(0.52, 0.30), Offset(0.64, 0.30),
  Offset(0.52, 0.30), Offset(0.64, 0.30),
  Offset(0.43, 0.66), Offset(0.46, 0.84),
  Offset(0.43, 0.66), Offset(0.46, 0.84),
);

final List<Exercise> kExercises = [
  Exercise(
    id: 'jumping_jacks',
    name: 'Jumping jacks',
    mode: ExerciseMode.timed,
    how: 'Jump your feet apart while raising both arms overhead, then jump back to the start.',
    tip: 'Land softly on the balls of your feet.',
    focus: 'Full-body cardio',
    frames: [_jackDown, _jackUp],
    muscles: {Muscle.legs, Muscle.arms},
    cycleMs: 1000,
  ),
  Exercise(
    id: 'squats',
    name: 'Squats',
    mode: ExerciseMode.reps,
    how: 'Feet shoulder-width apart. Sit your hips back and down with your chest up, then stand tall.',
    tip: 'Keep your knees in line with your toes.',
    focus: 'Legs and glutes',
    frames: [_squatStand, _squatDown, _squatDown, _squatStand],
    muscles: {Muscle.legs},
    cycleMs: 3200,
  ),
  Exercise(
    id: 'push_ups',
    name: 'Push-ups',
    mode: ExerciseMode.reps,
    how: 'Hands under your shoulders, body in one straight line. Lower your chest toward the floor, then push back up.',
    tip: 'Too hard? Do them on your knees.',
    focus: 'Chest, arms and core',
    frames: [_pushUp, _pushDown, _pushDown, _pushUp],
    muscles: {Muscle.arms, Muscle.core},
    cycleMs: 2800,
  ),
  Exercise(
    id: 'plank',
    name: 'Plank',
    mode: ExerciseMode.timed,
    how: 'Rest on your forearms with your body in a straight line from head to heels. Hold still and breathe.',
    tip: 'Do not let your hips sag or rise.',
    focus: 'Core',
    frames: [_plankHigh, _plankLow],
    muscles: {Muscle.core},
    cycleMs: 3000,
  ),
  Exercise(
    id: 'lunges',
    name: 'Lunges',
    mode: ExerciseMode.reps,
    how: 'Step forward and lower until both knees bend about 90 degrees, then push back up. Alternate legs.',
    tip: 'Keep your front knee over your ankle.',
    focus: 'Legs and balance',
    frames: [_lungeStand, _lungeDown, _lungeStand, _lungeDown.swapLegs()],
    muscles: {Muscle.legs},
    cycleMs: 4800,
    repsPerCycle: 2,
  ),
  Exercise(
    id: 'mountain_climbers',
    name: 'Mountain climbers',
    mode: ExerciseMode.timed,
    how: 'From a high plank, drive your knees toward your chest one after the other at a steady pace.',
    tip: 'Keep your hips low and your shoulders over your hands.',
    focus: 'Cardio and core',
    frames: [_climbA, _climbB],
    muscles: {Muscle.core, Muscle.legs},
    cycleMs: 900,
  ),
  Exercise(
    id: 'high_knees',
    name: 'High knees',
    mode: ExerciseMode.timed,
    how: 'Run on the spot, lifting each knee to hip height and pumping your arms.',
    tip: 'Stay on the balls of your feet.',
    focus: 'Cardio',
    frames: [_kneeLeft, _kneeRight],
    muscles: {Muscle.legs, Muscle.core},
    cycleMs: 800,
  ),
  Exercise(
    id: 'glute_bridge',
    name: 'Glute bridge',
    mode: ExerciseMode.reps,
    how: 'Lie on your back with knees bent and feet flat. Push through your heels to lift your hips, squeeze, then lower.',
    tip: 'Do not arch your lower back.',
    focus: 'Glutes and hamstrings',
    frames: [_bridgeDown, _bridgeUp, _bridgeUp, _bridgeDown],
    muscles: {Muscle.legs, Muscle.core},
    cycleMs: 3200,
  ),
  Exercise(
    id: 'burpees',
    name: 'Burpees',
    mode: ExerciseMode.reps,
    how: 'From standing, drop your hands to the floor, kick your feet back to a plank, bring them in again and jump up with your arms overhead.',
    tip: 'Keep a steady pace. Step back instead of jumping if it is too hard.',
    focus: 'Full body',
    frames: [_sideStand, _burpeeCrouch, _pushUp, _burpeeCrouch, _burpeeJump],
    muscles: {Muscle.legs, Muscle.arms, Muscle.core},
    cycleMs: 3600,
  ),
  Exercise(
    id: 'crunches',
    name: 'Crunches',
    mode: ExerciseMode.reps,
    how: 'Lie on your back with knees bent and hands by your head. Curl your shoulders off the floor, then lower slowly.',
    tip: 'Lift with your abs, not by pulling on your neck.',
    focus: 'Abs',
    frames: [_crunchDown, _crunchUp, _crunchUp, _crunchDown],
    muscles: {Muscle.core},
    cycleMs: 2400,
  ),
  Exercise(
    id: 'leg_raises',
    name: 'Leg raises',
    mode: ExerciseMode.reps,
    how: 'Lie flat with your legs straight. Raise both legs until they point at the ceiling, then lower slowly without touching the floor.',
    tip: 'Press your lower back into the floor. Bend your knees a little if it hurts.',
    focus: 'Lower abs',
    frames: [_legDown, _legUp, _legDown, _legDown],
    muscles: {Muscle.core, Muscle.legs},
    cycleMs: 3200,
  ),
  Exercise(
    id: 'superman',
    name: 'Superman',
    mode: ExerciseMode.reps,
    how: 'Lie face down with your arms stretched forward. Lift your chest, arms and legs off the floor, pause, then lower.',
    tip: 'Look at the floor to keep your neck relaxed.',
    focus: 'Back and glutes',
    frames: [_supermanDown, _supermanUp, _supermanUp, _supermanDown],
    muscles: {Muscle.core, Muscle.legs},
    cycleMs: 3200,
  ),
  Exercise(
    id: 'jump_squats',
    name: 'Jump squats',
    mode: ExerciseMode.reps,
    how: 'Squat down, then jump up explosively and land softly back into the squat.',
    tip: 'Land on the balls of your feet with soft knees.',
    focus: 'Legs and power',
    frames: [_squatStand, _squatDown, _jumpSquat, _squatStand],
    muscles: {Muscle.legs},
    cycleMs: 2400,
  ),
];

final Map<String, Exercise> _byId = {
  for (final e in kExercises) e.id: e,
};

Exercise exerciseById(String id) {
  final e = _byId[id];
  if (e == null) throw ArgumentError('Unknown exercise $id');
  return e;
}

/// One exercise inside a session. [amount] is reps or seconds, depending on
/// the exercise mode.
class SessionStep {
  const SessionStep(this.exerciseId, this.amount);
  final String exerciseId;
  final int amount;
}

class TrainingSession {
  const TrainingSession({
    required this.id,
    required this.name,
    required this.level,
    required this.blurb,
    required this.restSeconds,
    required this.steps,
  });

  final String id;
  final String name;
  final String level;
  final String blurb;
  final int restSeconds;
  final List<SessionStep> steps;

  int get totalSeconds {
    var total = 0;
    for (final s in steps) {
      final e = exerciseById(s.exerciseId);
      total += e.mode == ExerciseMode.timed
          ? s.amount
          : (s.amount * e.cycleMs / e.repsPerCycle / 1000).round();
    }
    if (steps.length > 1) total += restSeconds * (steps.length - 1);
    return total;
  }

  int get minutes {
    final m = (totalSeconds / 60).ceil();
    return m < 1 ? 1 : m;
  }
}

const List<TrainingSession> kSessions = [
  TrainingSession(
    id: 'beginner_full_body',
    name: 'Beginner full body',
    level: 'Beginner',
    blurb: 'A gentle start that moves every part of your body.',
    restSeconds: 30,
    steps: [
      SessionStep('jumping_jacks', 30),
      SessionStep('squats', 10),
      SessionStep('push_ups', 6),
      SessionStep('plank', 20),
      SessionStep('lunges', 8),
      SessionStep('glute_bridge', 10),
    ],
  ),
  TrainingSession(
    id: 'cardio_burst',
    name: 'Cardio burst',
    level: 'Medium',
    blurb: 'Short, fast and good for a quick sweat.',
    restSeconds: 20,
    steps: [
      SessionStep('jumping_jacks', 40),
      SessionStep('high_knees', 40),
      SessionStep('mountain_climbers', 30),
      SessionStep('squats', 15),
      SessionStep('high_knees', 30),
    ],
  ),
  TrainingSession(
    id: 'legs_and_glutes',
    name: 'Legs and glutes',
    level: 'Medium',
    blurb: 'Lower-body strength with no equipment.',
    restSeconds: 25,
    steps: [
      SessionStep('squats', 15),
      SessionStep('lunges', 12),
      SessionStep('glute_bridge', 15),
      SessionStep('high_knees', 30),
    ],
  ),
  TrainingSession(
    id: 'core_strength',
    name: 'Core strength',
    level: 'Medium',
    blurb: 'Plank-based work for a strong middle.',
    restSeconds: 20,
    steps: [
      SessionStep('plank', 30),
      SessionStep('mountain_climbers', 30),
      SessionStep('glute_bridge', 12),
      SessionStep('push_ups', 8),
      SessionStep('plank', 30),
    ],
  ),
  TrainingSession(
    id: 'full_body_burn',
    name: 'Full body burn',
    level: 'Hard',
    blurb: 'Burpees, jumps and pushing. Bring some energy.',
    restSeconds: 20,
    steps: [
      SessionStep('jumping_jacks', 40),
      SessionStep('burpees', 8),
      SessionStep('jump_squats', 10),
      SessionStep('push_ups', 10),
      SessionStep('mountain_climbers', 30),
      SessionStep('lunges', 12),
    ],
  ),
  TrainingSession(
    id: 'floor_core',
    name: 'Floor core',
    level: 'Medium',
    blurb: 'All on the floor: abs, lower back and glutes.',
    restSeconds: 20,
    steps: [
      SessionStep('crunches', 15),
      SessionStep('leg_raises', 10),
      SessionStep('superman', 10),
      SessionStep('plank', 30),
      SessionStep('glute_bridge', 12),
    ],
  ),
];
