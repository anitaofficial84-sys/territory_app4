import 'package:flutter/material.dart';

import 'activity_model.dart';
import 'cloud_sync.dart';
import 'ui_kit.dart';
import 'sync_status.dart';

class ActivityHistoryScreen extends StatefulWidget {
  const ActivityHistoryScreen({super.key, required this.activities, required this.onOpen});
  final List<Activity> activities;
  final void Function(Activity) onOpen;

  @override
  State<ActivityHistoryScreen> createState() => _ActivityHistoryScreenState();
}

class _ActivityHistoryScreenState extends State<ActivityHistoryScreen> {
  bool _retrying = false;

  @override
  void initState() {
    super.initState();
    SyncTracker.load();
  }

  String _dur(int s) => '${(s~/3600).toString().padLeft(2,'0')}:${((s%3600)~/60).toString().padLeft(2,'0')}:${(s%60).toString().padLeft(2,'0')}';
  String _pace(double v) => v <= 0 ? '--:--' : '${v.floor()}:${((v-v.floor())*60).round().toString().padLeft(2,'0')}';

  Future<void> _retry() async {
    setState(() => _retrying = true);
    try {
      await CloudSync.sync().timeout(const Duration(seconds: 12), onTimeout: () {});
    } finally {
      if (mounted) setState(() => _retrying = false);
    }
    if (!mounted) return;
    final msg = SyncTracker.hasUnsynced
        ? 'Some activities are still waiting. Check your connection and try again.'
        : 'All activities are backed up.';
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
  }

  @override
  Widget build(BuildContext context) {
    final activities = widget.activities;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Activity history'),
        actions: [
          ValueListenableBuilder<int>(
            valueListenable: SyncTracker.version,
            builder: (_, __, ___) {
              if (!SyncTracker.hasUnsynced) return const SizedBox.shrink();
              return TextButton.icon(
                onPressed: _retrying ? null : _retry,
                icon: const Icon(Icons.sync),
                label: Text(_retrying ? 'Syncing...' : 'Retry sync'),
              );
            },
          ),
        ],
      ),
      body: activities.isEmpty
          ? const Center(
              child: Padding(
                padding: EdgeInsets.all(32),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    CircleAvatar(
                      radius: 36,
                      backgroundColor: Soft.sky,
                      foregroundColor: Soft.skyDeep,
                      child: Icon(Icons.directions_run, size: 36),
                    ),
                    SizedBox(height: 16),
                    Text('No saved activities yet',
                        style: TextStyle(
                            fontSize: 18, fontWeight: FontWeight.w800)),
                    SizedBox(height: 6),
                    Text('Record your first run and it will show up here.',
                        textAlign: TextAlign.center,
                        style: TextStyle(color: Soft.muted)),
                  ],
                ),
              ),
            )
          : ListView.separated(
              padding: const EdgeInsets.all(16),
              itemCount: activities.length,
              separatorBuilder: (_, __) => const SizedBox(height: 8),
              itemBuilder: (_, i) {
                final a = activities[activities.length - 1 - i];
                return Card(elevation: 0, child: ListTile(
                  onTap: () => widget.onOpen(a),
                  leading: const CircleAvatar(
                    backgroundColor: Soft.sky,
                    foregroundColor: Soft.skyDeep,
                    child: Icon(Icons.directions_run)),
                  title: Text('${a.distanceKm.toStringAsFixed(2)} km • ${a.sport}', style: const TextStyle(fontWeight: FontWeight.w800)),
                  subtitle: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('${_pace(a.avgPaceMinPerKm)}/km • ${_dur(a.movingSeconds)} • ${a.elevationGainM.round()} m'),
                      SyncStatusChip(activityId: a.id),
                    ],
                  ),
                  trailing: Text('+${a.newCells} cells',
                      style: const TextStyle(
                          color: Soft.skyDeep, fontWeight: FontWeight.w700)),
                ));
              },
            ),
    );
  }
}
