import 'dart:async';

import 'package:flutter/material.dart';

import '../strength_models.dart';
import '../workout_store.dart';
import '../workout_sync.dart';

import 'player_widgets/active_view.dart';
import 'player_widgets/paused_view.dart';
import 'player_widgets/resting_view.dart';
import 'player_widgets/summary_view.dart';
import 'session_controller.dart';
import 'session_state.dart';
import 'session_workout_mapper.dart';
import 'timer_service.dart';

typedef WorkoutWrite = Future<void> Function(Workout workout);

class PlayerScreen extends StatefulWidget {
  const PlayerScreen({
    super.key,
    required this.controller,
    this.timerService,
    this.saveWorkout,
    this.syncWorkout,
  });

  final WorkoutSessionController controller;
  final TimerService? timerService;
  final WorkoutWrite? saveWorkout;
  final WorkoutWrite? syncWorkout;

  @override
  State<PlayerScreen> createState() => _PlayerScreenState();
}

class _PlayerScreenState extends State<PlayerScreen> {
  bool _allowPop = false;
  bool _isHandlingBack = false;
  bool _disposed = false;
  bool _lastResting = false;
  bool _saveInFlight = false;
  Future<void>? _saveFuture;
  late final TimerService _timerService;

  @override
  void initState() {
    super.initState();
    _timerService = widget.timerService ??
        TimerService(controller: widget.controller);
    widget.controller.addListener(_onControllerChanged);
    _onControllerChanged();
  }

  void _onControllerChanged() {
    _syncTimer();
    if (widget.controller.status == PlayerState.summary) {
      unawaited(_saveSummary());
    }
  }

  void _syncTimer() {
    final resting = widget.controller.status == PlayerState.resting;
    if (resting && !_lastResting) _timerService.start();
    if (!resting && _lastResting) _timerService.stop();
    _lastResting = resting;
  }

  @override
  void dispose() {
    widget.controller.removeListener(_onControllerChanged);
    _timerService.dispose();
    if (!_disposed) {
      _disposed = true;
      widget.controller.dispose();
    }
    super.dispose();
  }

  Future<void> _handleBack(BuildContext context) async {
    if (_isHandlingBack) return;
    _isHandlingBack = true;

    try {
      final status = widget.controller.status;

      if (status == PlayerState.summary) {
        final pendingSave = _saveFuture;
        if (pendingSave != null) await pendingSave;
        await widget.controller.safeExitFromError();
      } else {
        final confirmed = await showDialog<bool>(
          context: context,
          builder: (ctx) => AlertDialog(
            title: const Text('Discard this workout?'),
            content:
                const Text('Progress will be lost. No data will be saved.'),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx, false),
                child: const Text('Cancel'),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(ctx, true),
                child: const Text('Discard'),
              ),
            ],
          ),
        );

        if (confirmed != true) return;
        await widget.controller.safeExitFromError();
      }

      if (!mounted) return;
      setState(() => _allowPop = true);

      await WidgetsBinding.instance.endOfFrame;

      if (!mounted) return;
      await Navigator.maybePop(context);
    } finally {
      _isHandlingBack = false;
    }
  }

  Future<void> _saveSummary() {
    if (!mounted ||
        _disposed ||
        widget.controller.status != PlayerState.summary ||
        widget.controller.saveState == SaveState.saved) {
      return Future<void>.value();
    }
    if (_saveInFlight) return _saveFuture ?? Future<void>.value();

    final workout = WorkoutSessionMapper.toWorkout(widget.controller.session);
    if (workout == null) return Future<void>.value();

    _saveInFlight = true;
    widget.controller.markSaving();
    final future = _persistWorkout(workout);
    _saveFuture = future;
    return future;
  }

  Future<void> _persistWorkout(Workout workout) async {
    try {
      await (widget.saveWorkout ?? WorkoutStore.save)(workout);
      if (mounted) widget.controller.markSaved();
      // Cloud backup is a separate best-effort operation. Local history is
      // already committed and must remain successful if cloud sync fails.
      unawaited(_syncSavedWorkout(workout));
    } catch (error, stack) {
      debugPrint('Workout Player local save failed: $error\n$stack');
      if (mounted) {
        widget.controller.markNotSaved(
          error: 'Could not save workout. Please retry.',
        );
      }
    } finally {
      _saveInFlight = false;
      if (widget.controller.saveState != SaveState.saved) {
        _saveFuture = null;
      }
    }
  }

  Future<void> _syncSavedWorkout(Workout workout) async {
    try {
      await (widget.syncWorkout ?? WorkoutSync.pushWorkout)(workout);
    } catch (error, stack) {
      debugPrint('Workout Player cloud sync handoff failed: $error\n$stack');
    }
  }

  String _titleForState(PlayerState state) {
    switch (state) {
      case PlayerState.active:
        final session = widget.controller.session;
        final idx = session.progressExerciseIndex;
        if (idx >= 0 && idx < session.exercises.length) {
          return session.exercises[idx].displayName;
        }
        return 'Workout';
      case PlayerState.resting:
        return 'Resting';
      case PlayerState.paused:
        return 'Paused';
      case PlayerState.summary:
        return 'Workout Complete';
      case PlayerState.idle:
        return 'Workout';
    }
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: _allowPop,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) return;
        unawaited(_handleBack(context));
      },
      child: ListenableBuilder(
        listenable: widget.controller,
        builder: (context, _) {
          final status = widget.controller.status;
          return Scaffold(
            appBar: AppBar(
              leading: IconButton(
                icon: const Icon(Icons.arrow_back),
                tooltip: 'Back to Strength',
                onPressed: () => _handleBack(context),
              ),
              title: Text(_titleForState(status)),
            ),
            body: _buildBody(status),
          );
        },
      ),
    );
  }

  Widget _buildBody(PlayerState status) {
    switch (status) {
      case PlayerState.active:
        return ActiveView(
          key: ValueKey(
            'active_${widget.controller.session.progressExerciseIndex}_'
            '${widget.controller.session.progressSetIndex}',
          ),
          controller: widget.controller,
          onDiscard: () => _handleBack(context),
        );
      case PlayerState.resting:
        return RestingView(
          controller: widget.controller,
          onDiscard: () => _handleBack(context),
        );
      case PlayerState.paused:
        return PausedView(
          controller: widget.controller,
          onDiscard: () => _handleBack(context),
        );
      case PlayerState.summary:
        return SummaryView(
          controller: widget.controller,
          onRetrySave: () => unawaited(_saveSummary()),
          onExit: () => _handleBack(context),
        );
      case PlayerState.idle:
        return const Center(child: Text('No active session'));
    }
  }
}