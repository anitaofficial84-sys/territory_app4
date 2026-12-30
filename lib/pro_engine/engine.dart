import 'dart:math';

import 'baseline.dart';
import 'learning.dart';
import 'models.dart';

// ------------------------------------------------------------------ LOAD
enum LoadZone { insufficientData, low, optimal, caution, high }

class LoadReport {
  final double acute; // avg daily load, last 7 days
  final double chronic; // avg daily load, last 28 days
  final double? ratio; // acute / chronic
  final LoadZone zone;
  const LoadReport(this.acute, this.chronic, this.ratio, this.zone);
}

class TrainingLoadEngine {
  final List<WorkoutRecord> workouts;
  TrainingLoadEngine(this.workouts);

  double _avgDaily(DateTime today, int days) {
    final t = dayOnly(today);
    final end = DateTime(t.year, t.month, t.day + 1);
    final start = DateTime(end.year, end.month, end.day - days);
    var sum = 0.0;
    for (final w in workouts) {
      if (!w.date.isBefore(start) && w.date.isBefore(end)) sum += w.load;
    }
    return sum / days;
  }

  int historyDays(DateTime today) {
    if (workouts.isEmpty) return 0;
    var first = dayOnly(workouts.first.date);
    for (final w in workouts) {
      final d = dayOnly(w.date);
      if (d.isBefore(first)) first = d;
    }
    return dayOnly(today).difference(first).inDays + 1;
  }

  LoadReport report(DateTime today, LearningState learn) {
    final acute = _avgDaily(today, 7);
    final chronic = _avgDaily(today, 28);
    if (historyDays(today) < 14 || chronic == 0) {
      return LoadReport(acute, chronic, null, LoadZone.insufficientData);
    }
    final r = acute / chronic;
    final caution = 1.3 * learn.loadTolerance;
    final high = 1.5 * learn.loadTolerance;
    final zone = r < 0.8
        ? LoadZone.low
        : r <= caution
            ? LoadZone.optimal
            : r <= high
                ? LoadZone.caution
                : LoadZone.high;
    return LoadReport(acute, chronic, r, zone);
  }
}

// -------------------------------------------------------------- RECOVERY
enum RecoveryState { normalSession, modifiedSession, recoveryFocus }

class RecoveryEngine {
  final BaselineEngine baselines;
  RecoveryEngine(this.baselines);

  Explained<RecoveryState> assess(DateTime today, DailyRecovery? todayData) {
    if (todayData == null) {
      return const Explained(RecoveryState.normalSession,
          ['No recovery data logged today - assuming normal.'], 0.2);
    }
    final reasons = <String>[];
    var strain = 0.0;
    var signals = 0;

    final sb = baselines.sleep(today);
    if (todayData.sleepHours != null && sb != null && sb.reliable) {
      signals++;
      final z = sb.z(todayData.sleepHours!);
      if (z <= -2) {
        strain += 2;
        reasons.add(
            'Sleep ${todayData.sleepHours!.toStringAsFixed(1)}h is well below your usual ${sb.median.toStringAsFixed(1)}h.');
      } else if (z <= -1) {
        strain += 1;
        reasons.add(
            'Sleep a bit below your usual ${sb.median.toStringAsFixed(1)}h.');
      }
    }

    final hb = baselines.restingHr(today);
    if (todayData.restingHr != null && hb != null && hb.reliable) {
      signals++;
      final z = hb.z(todayData.restingHr!);
      if (z >= 2) {
        strain += 2;
        reasons.add(
            'Resting HR ${todayData.restingHr!.round()} is well above your usual ${hb.median.round()}.');
      } else if (z >= 1) {
        strain += 1;
        reasons.add(
            'Resting HR slightly above your usual ${hb.median.round()}.');
      }
    }

    if (todayData.soreness != null) {
      signals++;
      if (todayData.soreness! >= 4) {
        strain += 2;
        reasons.add('You reported high soreness (${todayData.soreness}/5).');
      } else if (todayData.soreness! == 3) {
        strain += 1;
        reasons.add('Moderate soreness reported.');
      }
    }

    final state = strain >= 4
        ? RecoveryState.recoveryFocus
        : strain >= 2
            ? RecoveryState.modifiedSession
            : RecoveryState.normalSession;
    if (reasons.isEmpty) reasons.add('Recovery signals look normal for you.');
    return Explained(state, reasons, min(1.0, signals / 3));
  }
}

// ---------------------------------------------------------- DATA QUALITY
/// How much real data stands behind a decision. Uses only what the app
/// actually recorded - nothing is invented.
class DataQuality {
  final int sessions28; // recorded days in the last 28 days
  final int? daysSinceLast; // null = nothing recorded yet
  const DataQuality(this.sessions28, this.daysSinceLast);

  bool get sparse => sessions28 < 4;
  bool get longBreak => daysSinceLast != null && daysSinceLast! >= 10;

  static DataQuality assess(List<WorkoutRecord> workouts, DateTime today) {
    final t = dayOnly(today);
    final end = DateTime(t.year, t.month, t.day + 1);
    final start = DateTime(end.year, end.month, end.day - 28);
    final activeDays = <DateTime>{};
    DateTime? last;
    for (final w in workouts) {
      final d = dayOnly(w.date);
      if (!d.isBefore(end)) continue; // ignore future-dated records
      if (!d.isBefore(start)) activeDays.add(d);
      if (last == null || d.isAfter(last)) last = d;
    }
    return DataQuality(
        activeDays.length, last == null ? null : t.difference(last).inDays);
  }
}

// --------------------------------------------------------- DAILY DECISION
enum DailyMode { push, maintain, recover }

class DailyDecision {
  final DailyMode mode;
  final List<String> reasons;
  final double confidence;
  final LoadReport load;
  final RecoveryState recovery;
  final GoalSnapshot? goal;
  final DataQuality quality;
  const DailyDecision(
      this.mode, this.reasons, this.confidence, this.load, this.recovery,
      {this.goal, this.quality = const DataQuality(0, null)});

  /// False while there is too little history to judge load (~14 days).
  bool get hasEnoughData => load.zone != LoadZone.insufficientData;
  String get disclaimer => proDisclaimer;
}

class PerformanceCoach {
  final List<WorkoutRecord> workouts;
  final List<DailyRecovery> recoveryHistory;
  final LearningState learning;

  PerformanceCoach(this.workouts, this.recoveryHistory, this.learning);

  DailyDecision decide(DateTime today, {GoalSnapshot? goal}) {
    final load = TrainingLoadEngine(workouts).report(today, learning);
    final quality = DataQuality.assess(workouts, today);
    DailyRecovery? todayRec;
    for (final r in recoveryHistory) {
      if (dayOnly(r.date) == dayOnly(today)) todayRec = r;
    }
    final rec =
        RecoveryEngine(BaselineEngine(recoveryHistory)).assess(today, todayRec);

    final reasons = <String>[...rec.reasons];
    DailyMode mode;

    if (rec.value == RecoveryState.recoveryFocus ||
        load.zone == LoadZone.high) {
      mode = DailyMode.recover;
      if (load.zone == LoadZone.high) {
        reasons.add(
            'Your recent load is much higher than your 4-week normal (x${load.ratio!.toStringAsFixed(2)}).');
      }
    } else if (rec.value == RecoveryState.modifiedSession ||
        load.zone == LoadZone.caution) {
      mode = DailyMode.maintain;
      if (load.zone == LoadZone.caution) {
        reasons.add(
            'Load is rising fast (x${load.ratio!.toStringAsFixed(2)}) - hold steady today.');
      }
    } else if (load.zone == LoadZone.low || load.zone == LoadZone.optimal) {
      mode = DailyMode.push;
      reasons.add(load.zone == LoadZone.low
          ? 'Recent load is below your normal - room to build.'
          : 'Load is in your sweet spot and recovery looks fine.');
    } else {
      mode = DailyMode.maintain;
      reasons.add(quality.longBreak
          ? 'No recent activity to compare with - start with an easy session.'
          : 'Not enough history yet (need ~14 days) - keeping it steady.');
    }

    // Coming back after a long break: ease in, never push.
    if (quality.longBreak && mode == DailyMode.push) {
      mode = DailyMode.maintain;
      reasons.add(
          'You have been away for ${quality.daysSinceLast} days - ease back in before building up.');
    }

    // Goal adds context and may hold back; it never raises intensity.
    if (goal != null) {
      switch (goal.status) {
        case GoalStatus.met:
          if (mode == DailyMode.push) {
            mode = DailyMode.maintain;
          }
          reasons.add(
              'Your ${goal.label.toLowerCase()} goal is reached (${goal.summary}) - no need to push harder.');
        case GoalStatus.onTrack:
          reasons.add('Goal on track: ${goal.summary}.');
        case GoalStatus.behind:
          reasons.add(mode == DailyMode.push
              ? 'Goal is behind (${goal.summary}) - a steady session today helps.'
              : 'Goal is behind (${goal.summary}), but recovery and load come first.');
      }
    }

    var conf = load.zone == LoadZone.insufficientData
        ? 0.3
        : (0.5 + 0.5 * rec.confidence);
    if (load.zone != LoadZone.insufficientData && quality.sparse) {
      conf = min(conf, 0.5);
      reasons.add(
          'Only ${quality.sessions28} recorded day${quality.sessions28 == 1 ? '' : 's'} in the last 4 weeks - treat this as a rough guide.');
    }
    return DailyDecision(mode, reasons, conf, load, rec.value,
        goal: goal, quality: quality);
  }
}

// ------------------------------------------------------ PERFORMANCE SCORE
class PerformanceScore {
  final double total;
  final double training, recovery, consistency, progress; // each 0..100
  const PerformanceScore(
      this.total, this.training, this.recovery, this.consistency, this.progress);
}

class PerformanceScoreEngine {
  static PerformanceScore compute(
      List<WorkoutRecord> w, DailyDecision d, DateTime today) {
    final t = dayOnly(today);
    final end = DateTime(t.year, t.month, t.day + 1);
    List<WorkoutRecord> span(int from, int to) => w
        .where((x) =>
            !x.date.isBefore(DateTime(end.year, end.month, end.day - from)) &&
            x.date.isBefore(DateTime(end.year, end.month, end.day - to)))
        .toList();

    final last28 = span(28, 0);
    final activeDays = last28.map((x) => dayOnly(x.date)).toSet().length;
    final double consistency = min(100.0, activeDays / 12 * 100);

    final double training = switch (d.load.zone) {
      LoadZone.optimal => 100.0,
      LoadZone.low => 65.0,
      LoadZone.caution => 60.0,
      LoadZone.high => 30.0,
      LoadZone.insufficientData => 50.0,
    };

    final double recovery = switch (d.recovery) {
      RecoveryState.normalSession => 100.0,
      RecoveryState.modifiedSession => 60.0,
      RecoveryState.recoveryFocus => 25.0,
    };

    double sum(List<WorkoutRecord> l) {
      var s = 0.0;
      for (final x in l) {
        s += x.load;
      }
      return s;
    }

    final recent = sum(span(14, 0)), prev = sum(span(28, 14));
    final double progress =
        prev == 0 ? 50.0 : (50 + (recent - prev) / prev * 50).clamp(0.0, 100.0).toDouble();

    final total =
        training * 0.30 + recovery * 0.25 + consistency * 0.25 + progress * 0.20;
    return PerformanceScore(total, training, recovery, consistency, progress);
  }
}
