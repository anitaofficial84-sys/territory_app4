import 'package:flutter/material.dart';
import 'challenge_system.dart';
import 'daily_activity_store.dart';
import 'path_suggestion_engine.dart';
import 'performance_engine.dart';
import 'performance_snapshot.dart';

class InsightsScreen extends StatefulWidget {
  const InsightsScreen({super.key});
  @override
  State<InsightsScreen> createState() => _InsightsScreenState();
}

class _InsightsScreenState extends State<InsightsScreen> {
  final _store = DailyActivityStore();
  final _engine = const PerformanceEngine();
  final _paths = const PathSuggestionEngine();
  final _challenges = const ChallengeSystem();
  PerformanceSnapshot? _snapshot;
  PathSuggestion? _path;
  List<Challenge> _ch = const [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final history = await _store.load();
    if (!mounted) return;
    final snapshot = _engine.calculate(
      history: history,
      periodEnd: DateTime.now(),
    );
    setState(() {
      _snapshot = snapshot;
      _path = _paths.suggest(snapshot);
      _ch = _challenges.generate(performance: snapshot);
      _loading = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    final s = _snapshot;
    return Scaffold(
      appBar: AppBar(title: const Text('Insights')),
      body: _loading || s == null
          ? const Center(child: CircularProgressIndicator())
          : RefreshIndicator(
              onRefresh: _load,
              child: ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  _score(s),
                  const SizedBox(height: 12),
                  _trend(s),
                  const SizedBox(height: 12),
                  _pathCard(_path!),
                  const SizedBox(height: 12),
                  const Text(
                    'Challenges',
                    style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800),
                  ),
                  const SizedBox(height: 8),
                  ..._ch.map(_challenge),
                ],
              ),
            ),
    );
  }

  Widget _score(PerformanceSnapshot s) => Card(
        child: Padding(
          padding: const EdgeInsets.all(18),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('Performance', style: TextStyle(color: Colors.grey)),
              const SizedBox(height: 6),
              Text(
                s.consistencyScore.toStringAsFixed(0),
                style: const TextStyle(fontSize: 42, fontWeight: FontWeight.w900),
              ),
              const Text('current performance score'),
              const SizedBox(height: 16),
              Row(
                children: [
                  _stat(s.activeDays.toString(), 'Active days'),
                  _stat(s.totalSteps.toString(), 'Steps'),
                  _stat('${s.totalDistanceKm.toStringAsFixed(1)} km', 'Distance'),
                ],
              ),
            ],
          ),
        ),
      );

  Widget _trend(PerformanceSnapshot s) => Card(
        child: ListTile(
          leading: const Icon(Icons.trending_up),
          title: const Text('Recent trend'),
          subtitle: Text(
            'Distance ${s.distanceChangePercent.toStringAsFixed(0)}% • Active time ${s.activeMinutesChangePercent.toStringAsFixed(0)}%',
          ),
        ),
      );

  Widget _pathCard(PathSuggestion p) => Card(
        child: ListTile(
          title: Text(p.title, style: const TextStyle(fontWeight: FontWeight.w800)),
          subtitle: Text('${p.reason} ${p.action}'),
        ),
      );

  Widget _challenge(Challenge c) => Card(
        child: ListTile(
          title: Text(c.title, style: const TextStyle(fontWeight: FontWeight.w700)),
          subtitle: Text(c.description),
          trailing: Text(c.target.toStringAsFixed(0)),
        ),
      );

  Widget _stat(String value, String label) => Expanded(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(value, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
            Text(label, style: const TextStyle(fontSize: 11, color: Colors.grey)),
          ],
        ),
      );
}
