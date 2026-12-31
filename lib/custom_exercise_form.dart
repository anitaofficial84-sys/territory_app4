import 'package:flutter/material.dart';

import 'exercise.dart';
import 'exercise_labels.dart';

/// Form content intended to be hosted inside a scroll-controlled bottom sheet.
class CustomExerciseForm extends StatefulWidget {
  const CustomExerciseForm({
    super.key,
    this.initialExercise,
    required this.validateName,
    required this.onSave,
  });

  final Exercise? initialExercise;
  final String? Function(String name) validateName;
  final Future<void> Function(
    String name,
    MuscleGroup primaryMuscle,
    Equipment equipment,
  ) onSave;

  @override
  State<CustomExerciseForm> createState() => _CustomExerciseFormState();
}

class _CustomExerciseFormState extends State<CustomExerciseForm> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _nameController;
  MuscleGroup? _muscle;
  Equipment? _equipment;
  bool _saving = false;
  String? _generalError;

  @override
  void initState() {
    super.initState();
    final initial = widget.initialExercise;
    _nameController = TextEditingController(text: initial?.name ?? '');
    _muscle = initial?.primaryMuscle;
    _equipment = initial?.equipment;
  }

  @override
  void dispose() {
    _nameController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_saving || !(_formKey.currentState?.validate() ?? false)) return;
    final muscle = _muscle;
    final equipment = _equipment;
    if (muscle == null || equipment == null) return;

    setState(() {
      _saving = true;
      _generalError = null;
    });
    try {
      await widget.onSave(_nameController.text.trim(), muscle, equipment);
      if (!mounted) return;
      Navigator.of(context).pop(true);
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _generalError = 'Could not save this exercise. Your entries are still here. Try again.';
      });
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final editing = widget.initialExercise != null;
    return SafeArea(
      top: false,
      child: SingleChildScrollView(
        padding: EdgeInsets.only(
          left: 20,
          right: 20,
          top: 20,
          bottom: MediaQuery.viewInsetsOf(context).bottom + 24,
        ),
        child: Form(
          key: _formKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                editing ? 'Edit custom exercise' : 'Create custom exercise',
                style: Theme.of(context).textTheme.titleLarge,
              ),
              const SizedBox(height: 16),
              TextFormField(
                key: const Key('custom-exercise-name'),
                controller: _nameController,
                textCapitalization: TextCapitalization.sentences,
                decoration: const InputDecoration(
                  labelText: 'Exercise name',
                  border: OutlineInputBorder(),
                ),
                validator: (value) => widget.validateName(value ?? ''),
              ),
              const SizedBox(height: 12),
              DropdownButtonFormField<MuscleGroup>(
                key: const Key('custom-exercise-muscle'),
                initialValue: _muscle,
                isExpanded: true,
                decoration: const InputDecoration(
                  labelText: 'Primary muscle',
                  border: OutlineInputBorder(),
                ),
                items: [
                  for (final muscle in MuscleGroup.values)
                    DropdownMenuItem(
                      value: muscle,
                      child: Text(muscleGroupLabel(muscle)),
                    ),
                ],
                onChanged: _saving ? null : (value) => setState(() => _muscle = value),
                validator: (value) => value == null ? 'Choose a primary muscle.' : null,
              ),
              const SizedBox(height: 12),
              DropdownButtonFormField<Equipment>(
                key: const Key('custom-exercise-equipment'),
                initialValue: _equipment,
                isExpanded: true,
                decoration: const InputDecoration(
                  labelText: 'Equipment',
                  border: OutlineInputBorder(),
                ),
                items: [
                  for (final equipment in Equipment.values)
                    DropdownMenuItem(
                      value: equipment,
                      child: Text(equipmentLabel(equipment)),
                    ),
                ],
                onChanged: _saving ? null : (value) => setState(() => _equipment = value),
                validator: (value) => value == null ? 'Choose equipment.' : null,
              ),
              if (_generalError != null) ...[
                const SizedBox(height: 12),
                Text(
                  _generalError!,
                  key: const Key('custom-exercise-save-error'),
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
              ],
              const SizedBox(height: 18),
              FilledButton(
                key: const Key('custom-exercise-save'),
                onPressed: _saving ? null : _submit,
                child: Text(_saving ? 'Saving...' : 'Save exercise'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
