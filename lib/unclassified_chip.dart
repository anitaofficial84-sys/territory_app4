import 'package:flutter/material.dart';

/// Read-only indicator for workout exercise names that don't match the
/// Exercise Library catalogue. Tapping opens a view-only sheet.
///
/// Option A contract: this widget must never rename, merge or rewrite
/// historical workout names.
class UnclassifiedChip extends StatelessWidget {
  const UnclassifiedChip({
    super.key,
    required this.unclassifiedNames,
  });

  final Set<String> unclassifiedNames;

  @override
  Widget build(BuildContext context) {
    if (unclassifiedNames.isEmpty) return const SizedBox.shrink();
    return Align(
      alignment: Alignment.centerLeft,
      child: ActionChip(
        key: const ValueKey('unclassified_chip'),
        avatar: const Icon(Icons.info_outline, size: 18),
        label: Text('${unclassifiedNames.length} unclassified'),
        onPressed: () => _showSheet(context),
      ),
    );
  }

  void _showSheet(BuildContext context) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (_) => _UnclassifiedSheet(names: unclassifiedNames),
    );
  }
}

class _UnclassifiedSheet extends StatelessWidget {
  const _UnclassifiedSheet({required this.names});

  final Set<String> names;

  @override
  Widget build(BuildContext context) {
    final sorted = names.toList()..sort();
    return SafeArea(
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.of(context).size.height * 0.75,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 4),
              child: Text(
                'Unclassified exercises',
                style: Theme.of(context).textTheme.titleMedium,
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
              child: Text(
                'These exercise names from your workout history do not '
                'match the Exercise Library catalogue. This view is '
                'read-only — nothing is changed.',
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ),
            const Divider(height: 1),
            Flexible(
              child: ListView.separated(
                key: const ValueKey('unclassified_sheet_list'),
                shrinkWrap: true,
                itemCount: sorted.length,
                separatorBuilder: (_, __) => const Divider(height: 1),
                itemBuilder: (_, i) => ListTile(
                  key: ValueKey('unclassified_name_${sorted[i]}'),
                  leading: const Icon(Icons.help_outline, size: 20),
                  title: Text(sorted[i]),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
