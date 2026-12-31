import 'package:flutter/material.dart';

import 'exercise.dart';
import 'exercise_catalogue.dart';
import 'exercise_lookup.dart';
import 'exercise_labels.dart';
import 'strength_models.dart';

/// Searchable catalogue picker. The caller owns the modal route and closes it
/// from [onSelected] when an exercise is chosen.
class ExercisePicker extends StatefulWidget {
  const ExercisePicker({
    super.key,
    required this.onSelected,
    this.initialQuery,
    this.customExercises = const [],
    this.onAddCustom,
    this.onEditCustom,
    this.onDeleteCustom,
  });

  final ValueChanged<Exercise> onSelected;
  final String? initialQuery;
  final List<Exercise> customExercises;
  final Future<void> Function()? onAddCustom;
  final Future<void> Function(Exercise)? onEditCustom;
  final Future<void> Function(Exercise)? onDeleteCustom;

  @override
  State<ExercisePicker> createState() => _ExercisePickerState();
}

class _ExercisePickerState extends State<ExercisePicker> {
  late final TextEditingController _query;
  late final FocusNode _focusNode;
  MuscleGroup? _selectedFilter;

  @override
  void initState() {
    super.initState();
    _query = TextEditingController(text: widget.initialQuery ?? '');
    _focusNode = FocusNode();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _focusNode.requestFocus();
    });
  }

  @override
  void dispose() {
    _query.dispose();
    _focusNode.dispose();
    super.dispose();
  }

  String _normalise(String value) => normalizeExerciseName(value);

  List<Exercise> _results(String rawQuery) {
    final query = _normalise(rawQuery);

    // Empty query + All filter keeps the existing instruction state.
    if (query.isEmpty && _selectedFilter == null) return const [];

    // Empty query + a selected muscle browses that muscle's catalogue.
    if (query.isEmpty && _selectedFilter != null) {
      return <Exercise>[
        ...kBuiltinExercises.where((e) => e.primaryMuscle == _selectedFilter),
        ...widget.customExercises.where((e) => e.primaryMuscle == _selectedFilter),
      ];
    }

    bool matchesFilter(Exercise exercise) =>
        _selectedFilter == null || exercise.primaryMuscle == _selectedFilter;

    final exact = findExerciseByQuery(rawQuery);
    final customExact = widget.customExercises.where((exercise) {
      return _normalise(exercise.name) == query ||
          exercise.aliases.any((alias) => _normalise(alias) == query);
    }).toList();
    final candidates = <Exercise>[
      ...kBuiltinExercises.where((exercise) {
        if (!matchesFilter(exercise)) return false;
        final name = _normalise(exercise.name);
        if (name.contains(query)) return true;
        if (exercise.aliases.any((alias) => _normalise(alias).contains(query))) {
          return true;
        }
        return _normalise(exercise.equipment.name).contains(query);
      }),
      ...widget.customExercises.where((exercise) {
        if (!matchesFilter(exercise)) return false;
        final name = _normalise(exercise.name);
        if (name.contains(query)) return true;
        if (exercise.aliases.any((alias) => _normalise(alias).contains(query))) {
          return true;
        }
        return _normalise(exercise.equipment.name).contains(query);
      }),
    ];

    final ordered = <Exercise>[];
    final matchingCustomExact = customExact.where(matchesFilter).toList();
    final preferred = exact != null && matchesFilter(exact)
        ? exact
        : (matchingCustomExact.isEmpty ? null : matchingCustomExact.first);
    if (preferred != null) ordered.add(preferred);
    for (final exercise in candidates) {
      if (!ordered.any((item) => item.id == exercise.id)) {
        ordered.add(exercise);
      }
    }
    return ordered;
  }

  Widget _exerciseRow(Exercise exercise, {bool highlighted = false}) {
    final existingTrailing =
        highlighted ? const Icon(Icons.check_circle_outline) : null;
    Widget? trailing = existingTrailing;
    if (exercise.isCustom) {
      final actions = <Widget>[
        if (widget.onEditCustom != null)
          IconButton(
            tooltip: 'Edit',
            icon: const Icon(Icons.edit_outlined),
            onPressed: () => widget.onEditCustom!(exercise),
          ),
        if (widget.onDeleteCustom != null)
          IconButton(
            tooltip: 'Delete',
            icon: const Icon(Icons.delete_outline),
            onPressed: () => widget.onDeleteCustom!(exercise),
          ),
      ];
      if (actions.isNotEmpty) {
        trailing = Row(
          mainAxisSize: MainAxisSize.min,
          children: [if (existingTrailing != null) existingTrailing, ...actions],
        );
      }
    }
    return ListTile(
      key: ValueKey('exercise-${exercise.id}'),
      contentPadding: const EdgeInsets.symmetric(horizontal: 12),
      title: Text(
        exercise.name,
        style: TextStyle(
          fontWeight: highlighted ? FontWeight.w800 : FontWeight.w600,
        ),
      ),
      subtitle: Padding(
        padding: const EdgeInsets.only(top: 5),
        child: Wrap(
          spacing: 6,
          runSpacing: 4,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            _smallBadge(equipmentLabel(exercise.equipment)),
            Text(
              muscleGroupLabel(exercise.primaryMuscle),
              style: Theme.of(context).textTheme.bodySmall,
            ),
            if (exercise.isCustom) _smallBadge('Custom'),
          ],
        ),
      ),
      trailing: trailing,
      onTap: () => widget.onSelected(exercise),
    );
  }

  Widget _smallBadge(String label) => DecoratedBox(
        decoration: BoxDecoration(
          color: Theme.of(context).colorScheme.surfaceContainerHighest,
          borderRadius: BorderRadius.circular(20),
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
          child: Text(label, style: Theme.of(context).textTheme.labelSmall),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final results = _results(_query.text);
    final exact = findExerciseByQuery(_query.text);
    final exactCustom = widget.customExercises.where((exercise) {
      final query = _normalise(_query.text);
      return query.isNotEmpty &&
          (_normalise(exercise.name) == query ||
              exercise.aliases.any((alias) => _normalise(alias) == query));
    });
    final preferredId = exact?.id ?? (exactCustom.isEmpty ? null : exactCustom.first.id);
    final preferred = results.where((exercise) => exercise.id == preferredId).toList();
    final grouped = <MuscleGroup, List<Exercise>>{};
    for (final exercise in results) {
      if (exercise.id == preferredId) continue;
      grouped.putIfAbsent(exercise.primaryMuscle, () => []).add(exercise);
    }

    return Material(
      color: Theme.of(context).scaffoldBackgroundColor,
      clipBehavior: Clip.antiAlias,
      borderRadius: const BorderRadius.vertical(top: Radius.circular(22)),
      child: SafeArea(
        top: false,
        child: Column(
          children: [
            const SizedBox(height: 10),
            Container(
              width: 36,
              height: 4,
              decoration: BoxDecoration(
                color: Theme.of(context).dividerColor,
                borderRadius: BorderRadius.circular(4),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 10),
              child: TextField(
                key: const Key('exercise-search-field'),
                controller: _query,
                focusNode: _focusNode,
                autofocus: true,
                textInputAction: TextInputAction.search,
                onChanged: (_) => setState(() {}),
                decoration: InputDecoration(
                  hintText: 'Search exercises...',
                  prefixIcon: const Icon(Icons.search),
                  suffixIcon: _query.text.isEmpty
                      ? null
                      : IconButton(
                          tooltip: 'Clear search',
                          onPressed: () {
                            _query.clear();
                            setState(() {});
                          },
                          icon: const Icon(Icons.close),
                        ),
                  border: const OutlineInputBorder(),
                ),
              ),
            ),
            if (widget.onAddCustom != null)
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: OutlinedButton.icon(
                    key: const Key('add-custom-exercise'),
                    onPressed: widget.onAddCustom,
                    icon: const Icon(Icons.add),
                    label: const Text('Add custom exercise'),
                  ),
                ),
              ),
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              child: Row(
                children: [
                  FilterChip(
                    key: const ValueKey('filter-all'),
                    label: const Text('All'),
                    selected: _selectedFilter == null,
                    onSelected: (_) => setState(() => _selectedFilter = null),
                  ),
                  for (final muscle in MuscleGroup.values)
                    Padding(
                      padding: const EdgeInsets.only(left: 8),
                      child: FilterChip(
                        key: ValueKey('filter-${muscle.name}'),
                        label: Text(muscleGroupLabel(muscle)),
                        selected: _selectedFilter == muscle,
                        onSelected: (_) => setState(() {
                          _selectedFilter = _selectedFilter == muscle ? null : muscle;
                        }),
                      ),
                    ),
                ],
              ),
            ),
            Expanded(
              child: _query.text.trim().isEmpty && _selectedFilter == null
                  ? const Center(
                      child: Text('Search by exercise name, alias or equipment.'),
                    )
                  : results.isEmpty
                      ? const Center(
                          child: Padding(
                            padding: EdgeInsets.all(24),
                            child: Text(
                              'No exercise found. Try a different spelling.',
                              textAlign: TextAlign.center,
                            ),
                          ),
                        )
                      : ListView(
                          key: const Key('exercise_picker_list'),
                          keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
                          children: [
                            if (preferred.isNotEmpty) ...[
                              const Padding(
                                padding: EdgeInsets.fromLTRB(16, 8, 16, 4),
                                child: Text(
                                  'Best match',
                                  style: TextStyle(fontWeight: FontWeight.w800),
                                ),
                              ),
                              _exerciseRow(preferred.first, highlighted: true),
                              const Divider(height: 1),
                            ],
                            for (final muscle in MuscleGroup.values)
                              if (grouped.containsKey(muscle)) ...[
                                Padding(
                                  key: ValueKey('muscle-header-${muscle.name}'),
                                  padding: const EdgeInsets.fromLTRB(16, 14, 16, 4),
                                  child: Text(
                                    muscleGroupLabel(muscle),
                                    style: Theme.of(context).textTheme.titleSmall?.copyWith(
                                          fontWeight: FontWeight.w800,
                                        ),
                                  ),
                                ),
                                for (final exercise in grouped[muscle]!)
                                  _exerciseRow(exercise),
                              ],
                          ],
                        ),
            ),
          ],
        ),
      ),
    );
  }
}
