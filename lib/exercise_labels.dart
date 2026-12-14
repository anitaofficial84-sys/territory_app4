import 'exercise.dart';

String muscleGroupLabel(MuscleGroup muscle) {
  switch (muscle) {
    case MuscleGroup.fullBody:
      return 'Full body';
    default:
      final words = muscle.name.replaceAllMapped(
        RegExp(r'[A-Z]'),
        (match) => ' ${match.group(0)}',
      );
      return '${words[0].toUpperCase()}${words.substring(1)}';
  }
}

String equipmentLabel(Equipment equipment) {
  switch (equipment) {
    case Equipment.bodyweight:
      return 'Bodyweight';
    case Equipment.kettlebell:
      return 'Kettlebell';
    default:
      return '${equipment.name[0].toUpperCase()}${equipment.name.substring(1)}';
  }
}
