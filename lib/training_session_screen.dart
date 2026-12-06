import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'exercise_catalog.dart';
import 'exercise_figure.dart';
import 'training_log.dart';

String _amountLabel(Exercise e, int amount) =>
    e.mode == ExerciseMode.reps ? '$amount reps' : '$amount sec';

String _mmss(int seconds) {
  final m = (seconds ~/ 60).toString().padLeft(2, '0');
  final s = (seconds % 60).toString().padLeft(2, '0');
  return '$m:$s';
}

/// Entry screen: progress, ready-made sessions and the exercise library.
class TrainingHomeScreen extends StatefulWidget {
  const TrainingHomeScreen({super.key});

  @override
  State<TrainingHomeScreen> createState() => _TrainingHomeScreenState();
}

class _TrainingHomeScreenState extends State<TrainingHomeScreen> {
  List<TrainingLogEntry> _log = const [];

  @override
  void initState() {
    super.initState();
    _reload();
  }

  Future<void> _reload() async {
    final all = await TrainingLog.load();
    if (!mounted) return;
    setState(() {
      _log = all;
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final recent = _log.reversed.take(8).toList();
    return Scaffold(
      appBar: AppBar(title: const Text('Training sessions')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          _ProgressCard(
            streak: TrainingLog.currentStreak(_log),
            best: TrainingLog.bestStreak(_log),
            week: TrainingLog.thisWeekCount(_log),
            total: _log.length,
          ),
          const SizedBox(height: 12),
          for (final s in kSessions) _SessionCard(session: s, onReturn: _reload),
          if (recent.isNotEmpty) ...[
            const SizedBox(height: 8),
            Text(
              'Recent sessions',
              style: theme.textTheme.titleMedium
                  ?.copyWith(fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 4),
            for (final e in recent)
              ListTile(
                contentPadding: EdgeInsets.zero,
                dense: true,
                leading: const Icon(Icons.check_circle_outline),
                title: Text(e.sessionName),
                subtitle: Text(
                  '${_dateLabel(e.doneAt)} - ${_mmss(e.seconds)} - ${e.exercises} exercises',
                ),
              ),
          ],
          const SizedBox(height: 8),
          Text(
            'Exercises',
            style: theme.textTheme.titleMedium
                ?.copyWith(fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 4),
          for (final e in kExercises)
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: SizedBox(
                width: 56,
                height: 56,
                child: AnimatedExerciseFigure(exercise: e),
              ),
              title: Text(e.name),
              subtitle: Text(e.focus),
              onTap: () => Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => ExerciseDetailScreen(exercise: e),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

const List<String> _months = [
  'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
  'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
];

String _dateLabel(DateTime d) => '${d.day} ${_months[d.month - 1]}';

class _ProgressCard extends StatelessWidget {
  const _ProgressCard({
    required this.streak,
    required this.best,
    required this.week,
    required this.total,
  });

  final int streak;
  final int best;
  final int week;
  final int total;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          children: [
            Row(
              children: [
                Expanded(
                  child: _Stat(
                    icon: Icons.local_fire_department,
                    value: '$streak',
                    label: 'day streak',
                  ),
                ),
                Expanded(child: _Stat(value: '$week', label: 'this week')),
                Expanded(child: _Stat(value: '$total', label: 'sessions')),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              streak == 0
                  ? 'Finish a session to start your streak.'
                  : 'Best streak: $best',
              style: theme.textTheme.bodySmall,
            ),
          ],
        ),
      ),
    );
  }
}

class _Stat extends StatelessWidget {
  const _Stat({required this.value, required this.label, this.icon});

  final String value;
  final String label;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            if (icon != null)
              Icon(icon, size: 26, color: theme.colorScheme.tertiary),
            Text(
              value,
              style: theme.textTheme.headlineSmall
                  ?.copyWith(fontWeight: FontWeight.w900),
            ),
          ],
        ),
        Text(label, style: theme.textTheme.bodySmall),
      ],
    );
  }
}

class _SessionCard extends StatelessWidget {
  const _SessionCard({required this.session, required this.onReturn});

  final TrainingSession session;
  final VoidCallback onReturn;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: () async {
          await Navigator.of(context).push(
            MaterialPageRoute<void>(
              builder: (_) => SessionPreviewScreen(session: session),
            ),
          );
          onReturn();
        },
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Row(
            children: [
              SizedBox(
                width: 72,
                height: 72,
                child: AnimatedExerciseFigure(
                  exercise: exerciseById(session.steps.first.exerciseId),
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      session.name,
                      style: theme.textTheme.titleMedium
                          ?.copyWith(fontWeight: FontWeight.w800),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '${session.level} - ${session.minutes} min - ${session.steps.length} exercises',
                      style: theme.textTheme.bodySmall,
                    ),
                    const SizedBox(height: 4),
                    Text(session.blurb, style: theme.textTheme.bodyMedium),
                  ],
                ),
              ),
              const Icon(Icons.chevron_right),
            ],
          ),
        ),
      ),
    );
  }
}

class ExerciseDetailScreen extends StatelessWidget {
  const ExerciseDetailScreen({super.key, required this.exercise});

  final Exercise exercise;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(title: Text(exercise.name)),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          AspectRatio(
            aspectRatio: 1,
            child: AnimatedExerciseFigure(exercise: exercise),
          ),
          const SizedBox(height: 16),
          Text('Works: ${exercise.focus}', style: theme.textTheme.titleSmall),
          const SizedBox(height: 4),
          Text(
            'Highlighted in the animation: ${exercise.muscles.map((m) => m.name).join(', ')}',
            style: theme.textTheme.bodySmall,
          ),
          const SizedBox(height: 8),
          Text(exercise.how, style: theme.textTheme.bodyLarge),
          const SizedBox(height: 12),
          Text('Tip: ${exercise.tip}', style: theme.textTheme.bodyMedium),
        ],
      ),
    );
  }
}

class SessionPreviewScreen extends StatelessWidget {
  const SessionPreviewScreen({super.key, required this.session});

  final TrainingSession session;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(title: Text(session.name)),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Text(
            '${session.minutes} min - ${session.steps.length} exercises - ${session.restSeconds}s rest between',
            style: theme.textTheme.bodyMedium,
          ),
          const SizedBox(height: 8),
          for (final st in session.steps)
            Builder(builder: (context) {
              final e = exerciseById(st.exerciseId);
              return ListTile(
                contentPadding: EdgeInsets.zero,
                leading: SizedBox(
                  width: 56,
                  height: 56,
                  child: AnimatedExerciseFigure(exercise: e),
                ),
                title: Text(e.name),
                trailing: Text(
                  _amountLabel(e, st.amount),
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
              );
            }),
        ],
      ),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
          child: SizedBox(
            height: 52,
            child: FilledButton.icon(
              icon: const Icon(Icons.play_arrow),
              label: const Text('Start session'),
              onPressed: () => Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => SessionPlayerScreen(session: session),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

enum _Phase { getReady, work, rest, done }

/// Runs a session: get ready, work, rest, next exercise, summary.
class SessionPlayerScreen extends StatefulWidget {
  const SessionPlayerScreen({super.key, required this.session});

  final TrainingSession session;

  @override
  State<SessionPlayerScreen> createState() => _SessionPlayerScreenState();
}

class _SessionPlayerScreenState extends State<SessionPlayerScreen> {
  static const int _readySeconds = 5;

  Timer? _timer;
  _Phase _phase = _Phase.getReady;
  int _index = 0;
  int _left = _readySeconds;
  int _elapsed = 0;
  bool _paused = false;
  int? _streak;

  TrainingSession get _s => widget.session;
  SessionStep get _step => _s.steps[_index];
  Exercise get _exercise => exerciseById(_step.exerciseId);

  @override
  void initState() {
    super.initState();
    _timer = Timer.periodic(const Duration(seconds: 1), (_) => _tick());
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  void _tick() {
    if (!mounted || _paused || _phase == _Phase.done) return;
    var advance = false;
    var warn = false;
    setState(() {
      _elapsed++;
      if (_phase == _Phase.work && _exercise.mode == ExerciseMode.reps) return;
      _left--;
      if (_left <= 0) {
        advance = true;
      } else if (_left <= 3) {
        warn = true;
      }
    });
    if (warn) HapticFeedback.selectionClick();
    if (advance) _next();
  }

  void _startWork() {
    setState(() {
      _phase = _Phase.work;
      _left = _exercise.mode == ExerciseMode.timed ? _step.amount : 0;
    });
    HapticFeedback.mediumImpact();
  }

  void _finish() {
    _timer?.cancel();
    setState(() {
      _phase = _Phase.done;
    });
    HapticFeedback.heavyImpact();
    _saveToLog();
  }

  Future<void> _saveToLog() async {
    final now = DateTime.now();
    await TrainingLog.add(
      TrainingLogEntry(
        id: now.microsecondsSinceEpoch.toString(),
        sessionId: _s.id,
        sessionName: _s.name,
        doneAt: now,
        seconds: _elapsed,
        exercises: _s.steps.length,
      ),
    );
    final all = await TrainingLog.load();
    if (!mounted) return;
    setState(() {
      _streak = TrainingLog.currentStreak(all);
    });
  }

  void _next() {
    switch (_phase) {
      case _Phase.getReady:
        _startWork();
      case _Phase.work:
        if (_index >= _s.steps.length - 1) {
          _finish();
        } else {
          setState(() {
            _phase = _Phase.rest;
            _left = _s.restSeconds;
          });
          HapticFeedback.mediumImpact();
        }
      case _Phase.rest:
        setState(() {
          _index++;
        });
        _startWork();
      case _Phase.done:
        break;
    }
  }

  Future<bool> _confirmQuit() async {
    final wasPaused = _paused;
    setState(() {
      _paused = true;
    });
    final quit = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Quit this session?'),
        content: const Text('Your progress in this session will not be saved.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(c).pop(false),
            child: const Text('Keep going'),
          ),
          TextButton(
            onPressed: () => Navigator.of(c).pop(true),
            child: const Text('Quit'),
          ),
        ],
      ),
    );
    if (!mounted) return false;
    if (quit != true) {
      setState(() {
        _paused = wasPaused;
      });
      return false;
    }
    return true;
  }

  String get _label {
    if (_paused) return 'PAUSED';
    switch (_phase) {
      case _Phase.getReady:
        return 'GET READY';
      case _Phase.rest:
        return 'REST - UP NEXT';
      case _Phase.work:
        return 'GO';
      case _Phase.done:
        return '';
    }
  }

  @override
  Widget build(BuildContext context) {
    final done = _phase == _Phase.done;
    final progress = done ? 1.0 : _index / _s.steps.length;
    return PopScope(
      canPop: done,
      onPopInvokedWithResult: (didPop, result) async {
        if (didPop) return;
        final quit = await _confirmQuit();
        if (quit && mounted) Navigator.of(context).pop();
      },
      child: Scaffold(
        appBar: AppBar(
          title: Text(
            done ? _s.name : 'Exercise ${_index + 1} of ${_s.steps.length}',
          ),
          actions: [
            if (!done)
              IconButton(
                tooltip: _paused ? 'Resume' : 'Pause',
                icon: Icon(_paused ? Icons.play_arrow : Icons.pause),
                onPressed: () => setState(() {
                  _paused = !_paused;
                }),
              ),
          ],
          bottom: PreferredSize(
            preferredSize: const Size.fromHeight(4),
            child: LinearProgressIndicator(value: progress),
          ),
        ),
        body: done ? _summary(context) : _active(context),
      ),
    );
  }

  Widget _active(BuildContext context) {
    final theme = Theme.of(context);
    final isRest = _phase == _Phase.rest;
    final isReady = _phase == _Phase.getReady;
    final upcoming = isRest ? _s.steps[_index + 1] : _step;
    final shown = exerciseById(upcoming.exerciseId);
    final isWork = _phase == _Phase.work;

    String big;
    if (isWork) {
      big = shown.mode == ExerciseMode.reps
          ? '${_step.amount} reps'
          : '$_left s';
    } else {
      big = '$_left';
    }

    Widget controls;
    if (isWork && shown.mode == ExerciseMode.reps) {
      controls = SizedBox(
        width: double.infinity,
        height: 52,
        child: FilledButton(onPressed: _next, child: const Text('Done')),
      );
    } else if (isWork) {
      controls = TextButton(onPressed: _next, child: const Text('Skip'));
    } else if (isRest) {
      controls = Row(
        children: [
          Expanded(
            child: OutlinedButton(
              onPressed: () => setState(() {
                _left += 10;
              }),
              child: const Text('+10 s'),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: FilledButton(
              onPressed: _next,
              child: const Text('Skip rest'),
            ),
          ),
        ],
      );
    } else {
      controls = SizedBox(
        width: double.infinity,
        height: 52,
        child: FilledButton(onPressed: _next, child: const Text('Start now')),
      );
    }

    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 20),
      child: Column(
        children: [
          Text(
            _label,
            style: theme.textTheme.labelLarge?.copyWith(
              fontWeight: FontWeight.w800,
              letterSpacing: 1.2,
              color: theme.colorScheme.primary,
            ),
          ),
          Expanded(
            child: Center(
              child: AspectRatio(
                aspectRatio: 1,
                child: AnimatedExerciseFigure(
                  exercise: shown,
                  animate: !_paused,
                ),
              ),
            ),
          ),
          Text(
            shown.name,
            textAlign: TextAlign.center,
            style: theme.textTheme.headlineSmall
                ?.copyWith(fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 6),
          Text(
            shown.how,
            textAlign: TextAlign.center,
            style: theme.textTheme.bodyMedium,
          ),
          const SizedBox(height: 12),
          Text(
            big,
            style: theme.textTheme.displaySmall
                ?.copyWith(fontWeight: FontWeight.w900),
          ),
          if (isReady || isRest)
            Text(
              'Target: ${_amountLabel(shown, upcoming.amount)}',
              style: theme.textTheme.bodyMedium,
            ),
          const SizedBox(height: 16),
          controls,
        ],
      ),
    );
  }

  Widget _summary(BuildContext context) {
    final theme = Theme.of(context);
    return ListView(
      padding: const EdgeInsets.all(20),
      children: [
        Icon(Icons.check_circle, size: 72, color: theme.colorScheme.primary),
        const SizedBox(height: 8),
        Text(
          'Session complete',
          textAlign: TextAlign.center,
          style: theme.textTheme.headlineSmall
              ?.copyWith(fontWeight: FontWeight.w800),
        ),
        const SizedBox(height: 4),
        Text(
          '${_mmss(_elapsed)} - ${_s.steps.length} exercises',
          textAlign: TextAlign.center,
          style: theme.textTheme.titleMedium,
        ),
        if (_streak != null) ...[
          const SizedBox(height: 4),
          Text(
            'Saved to your history - $_streak-day streak',
            textAlign: TextAlign.center,
            style: theme.textTheme.bodyMedium,
          ),
        ],
        const SizedBox(height: 16),
        for (final st in _s.steps)
          Builder(builder: (context) {
            final e = exerciseById(st.exerciseId);
            return ListTile(
              dense: true,
              title: Text(e.name),
              trailing: Text(_amountLabel(e, st.amount)),
            );
          }),
        const SizedBox(height: 16),
        SizedBox(
          height: 52,
          child: FilledButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('Finish'),
          ),
        ),
      ],
    );
  }
}
