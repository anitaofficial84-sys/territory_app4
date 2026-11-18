import 'package:flutter/material.dart';
import 'activity_model.dart';

class ActivityHistoryScreen extends StatelessWidget {
  const ActivityHistoryScreen({super.key, required this.activities, required this.onOpen});
  final List<Activity> activities;
  final void Function(Activity) onOpen;

  String _dur(int s) => '${(s~/3600).toString().padLeft(2,'0')}:${((s%3600)~/60).toString().padLeft(2,'0')}:${(s%60).toString().padLeft(2,'0')}';
  String _pace(double v) => v <= 0 ? '--:--' : '${v.floor()}:${((v-v.floor())*60).round().toString().padLeft(2,'0')}';

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Activity history')),
    body: activities.isEmpty
        ? const Center(child: Text('No saved activities yet.'))
        : ListView.separated(
            padding: const EdgeInsets.all(16),
            itemCount: activities.length,
            separatorBuilder: (_, __) => const SizedBox(height: 8),
            itemBuilder: (_, i) {
              final a = activities[activities.length - 1 - i];
              return Card(elevation: 0, child: ListTile(
                onTap: () => onOpen(a),
                leading: const CircleAvatar(child: Icon(Icons.directions_run)),
                title: Text('${a.distanceKm.toStringAsFixed(2)} km • ${a.sport}', style: const TextStyle(fontWeight: FontWeight.w800)),
                subtitle: Text('${_pace(a.avgPaceMinPerKm)}/km • ${_dur(a.movingSeconds)} • ${a.elevationGainM.round()} m'),
                trailing: Text('+${a.newCells} cells'),
              ));
            },
          ),
  );
}
