import 'package:flutter/material.dart';

import 'training_profile.dart';
import 'ui_kit.dart';
import 'workout_planner_screen.dart';

class TrainingProfileScreen extends StatefulWidget {
  const TrainingProfileScreen({super.key});

  @override
  State<TrainingProfileScreen> createState() => _TrainingProfileScreenState();
}

class _TrainingProfileScreenState extends State<TrainingProfileScreen> {
  TrainingProfile _profile = const TrainingProfile();
  bool _loading = true;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final profile = await TrainingProfileStore.load();
    if (!mounted) return;
    setState(() { _profile = profile; _loading = false; });
  }

  Future<void> _save() async {
    setState(() => _saving = true);
    try {
      await TrainingProfileStore.save(_profile);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Training profile saved on this device.')),
      );
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Profile save nahi ho paya. Dobara try karo.')),
      );
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  String _goalLabel(TrainingGoal goal) => switch (goal) {
    TrainingGoal.generalFitness => 'General fitness',
    TrainingGoal.strength => 'Build strength',
    TrainingGoal.endurance => 'Improve endurance',
    TrainingGoal.mobility => 'Mobility and movement',
    TrainingGoal.consistency => 'Build consistency',
  };

  String _experienceLabel(TrainingExperience value) => switch (value) {
    TrainingExperience.beginner => 'Beginner',
    TrainingExperience.intermediate => 'Intermediate',
    TrainingExperience.experienced => 'Experienced',
  };

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return Scaffold(
        backgroundColor: Soft.bg,
        appBar: AppBar(title: const Text('Training profile')),
        body: const Center(child: CircularProgressIndicator()),
      );
    }
    return Scaffold(
      backgroundColor: Soft.bg,
      appBar: AppBar(title: const Text('Training profile')),
      body: ListView(
        padding: const EdgeInsets.all(18),
        children: [
          const Text('Help your coach understand your training preferences.',
              style: TextStyle(color: Soft.muted)),
          const SizedBox(height: 18),
          _section('Smart workout planner', [
            const Text('Build a weekly schedule from your saved training preferences.'),
            const SizedBox(height: 10),
            SizedBox(
              width: double.infinity,
              child: OutlinedButton.icon(
                onPressed: () => Navigator.of(context).push(
                  MaterialPageRoute(builder: (_) => const WorkoutPlannerScreen()),
                ),
                icon: const Icon(Icons.calendar_month_rounded),
                label: const Text('Open workout planner'),
              ),
            ),
          ]),
          _section('Main goal', [
            DropdownButtonFormField<TrainingGoal>(
              value: _profile.goal,
              decoration: const InputDecoration(labelText: 'What do you want to focus on?'),
              items: TrainingGoal.values.map((v) =>
                DropdownMenuItem(value: v, child: Text(_goalLabel(v)))).toList(),
              onChanged: (v) { if (v != null) setState(() => _profile = _profile.copyWith(goal: v)); },
            ),
          ]),
          _section('Training experience', [
            DropdownButtonFormField<TrainingExperience>(
              value: _profile.experience,
              decoration: const InputDecoration(labelText: 'Your experience'),
              items: TrainingExperience.values.map((v) =>
                DropdownMenuItem(value: v, child: Text(_experienceLabel(v)))).toList(),
              onChanged: (v) { if (v != null) setState(() => _profile = _profile.copyWith(experience: v)); },
            ),
          ]),
          _section('Preferred training days', [
            const Text('Choose the days that usually work for you.'),
            const SizedBox(height: 8),
            Wrap(spacing: 7, runSpacing: 4, children: [
              for (var day = 1; day <= 7; day++)
                FilterChip(
                  label: Text(const ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'][day - 1]),
                  selected: _profile.trainingDays.contains(day),
                  onSelected: (selected) {
                    final next = List<int>.from(_profile.trainingDays);
                    if (selected) { next.add(day); } else { next.remove(day); }
                    next.sort();
                    setState(() => _profile = _profile.copyWith(trainingDays: next));
                  },
                ),
            ]),
            if (_profile.trainingDays.isEmpty)
              const Text('No preferred days selected yet.', style: TextStyle(color: Soft.muted, fontSize: 12)),
          ]),
          _section('Usual session length', [
            Text('${_profile.sessionMinutes} minutes',
                style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 17)),
            Slider(
              value: _profile.sessionMinutes.toDouble(),
              min: 10, max: 120, divisions: 11,
              label: '${_profile.sessionMinutes} min',
              onChanged: (v) => setState(() =>
                _profile = _profile.copyWith(sessionMinutes: v.round())),
            ),
          ]),
          _section('Available equipment', [
            const Text('Select what you can use. You can choose more than one.'),
            const SizedBox(height: 8),
            Wrap(spacing: 7, runSpacing: 4, children: [
              for (final item in TrainingProfileStore.equipmentOptions)
                FilterChip(
                  label: Text(item),
                  selected: _profile.equipment.contains(item),
                  onSelected: (selected) {
                    final next = List<String>.from(_profile.equipment);
                    if (selected) { next.add(item); } else { next.remove(item); }
                    setState(() => _profile = _profile.copyWith(equipment: next));
                  },
                ),
            ]),
            if (_profile.equipment.isEmpty)
              const Text('No equipment selected. Select Bodyweight if you train without equipment.',
                  style: TextStyle(color: Soft.muted, fontSize: 12)),
          ]),
          const SizedBox(height: 12),
          SizedBox(
            height: 52,
            child: FilledButton(
              onPressed: _saving ? null : _save,
              style: FilledButton.styleFrom(
                backgroundColor: Soft.skyDeep,
                foregroundColor: Colors.white,
                shape: const StadiumBorder(),
              ),
              child: _saving
                  ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2))
                  : const Text('Save training profile', style: TextStyle(fontWeight: FontWeight.w800)),
            ),
          ),
          const SizedBox(height: 12),
          const Text('These are training preferences, not medical or performance measurements. You can change them any time.',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 12, color: Soft.muted)),
        ],
      ),
    );
  }

  Widget _section(String title, List<Widget> children) => Container(
    margin: const EdgeInsets.only(bottom: 12),
    padding: const EdgeInsets.all(16),
    decoration: BoxDecoration(
      color: Colors.white,
      borderRadius: BorderRadius.circular(22),
      border: Border.all(color: const Color(0xFFE1E7EB)),
    ),
    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text(title, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: Soft.ink)),
      const SizedBox(height: 12),
      ...children,
    ]),
  );
}
