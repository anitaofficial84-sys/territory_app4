import 'dart:math';

import 'engine.dart';
import 'models.dart';

// ----------------------------------------------- PERSONAL RECORDS
class PersonalRecord {
  final String label;
  final double value;
  final String unit;
  final DateTime date;
  final bool isNew; // set in the last 7 days
  const PersonalRecord(this.label, this.value, this.unit, this.date, this.isNew);
}

class PRIntelligence {
  static List<PersonalRecord> find(List<WorkoutRecord> all, DateTime today) {
    final weekAgo = dayOnly(today).subtract(const Duration(days: 6));
    final out = <PersonalRecord>[];

    for (final type in all.map((w) => w.type).toSet()) {
      final ws = all.where((w) => w.type == type).toList();

      final withDist = ws.where((w) => w.distanceKm > 0).toList();
      if (withDist.isNotEmpty) {
        final best =
            withDist.reduce((a, b) => a.distanceKm >= b.distanceKm ? a : b);
        out.add(PersonalRecord('Longest $type', best.distanceKm, 'km', best.date,
            !dayOnly(best.date).isBefore(weekAgo)));
      }

      // fastest pace (min/km); ignore tiny sessions < 1 km (GPS noise)
      final paced =
          ws.where((w) => w.distanceKm >= 1 && w.durationMin > 0).toList();
      if (paced.isNotEmpty) {
        double pace(WorkoutRecord w) => w.durationMin / w.distanceKm;
        final best = paced.reduce((a, b) => pace(a) <= pace(b) ? a : b);
        out.add(PersonalRecord('Fastest $type pace', pace(best), 'min/km',
            best.date, !dayOnly(best.date).isBefore(weekAgo)));
      }
    }
    return out;
  }
}

// ------------------------------------------------------------ PLATEAU
class PlateauReport {
  final bool plateau;
  final List<String> possibleContributors;
  final double confidence;
  const PlateauReport(this.plateau, this.possibleContributors, this.confidence);
}

class PlateauDetector {
  /// Needs ~5 weeks of history. Compares last 2 weeks vs the 2 before.
  static PlateauReport detect(List<WorkoutRecord> w, DateTime today) {
    final end = dayOnly(today).add(const Duration(days: 1));
    List<WorkoutRecord> span(int from, int to) => w
        .where((x) =>
            !x.date.isBefore(end.subtract(Duration(days: from))) &&
            x.date.isBefore(end.subtract(Duration(days: to))))
        .toList();
    double load(List<WorkoutRecord> l) {
      var s = 0.0;
      for (final x in l) {
        s += x.load;
      }
      return s;
    }

    if (w.isEmpty) {
      return const PlateauReport(false, ['Not enough data yet.'], 0.1);
    }
    var first = dayOnly(w.first.date);
    for (final x in w) {
      final d = dayOnly(x.date);
      if (d.isBefore(first)) first = d;
    }
    if (dayOnly(today).difference(first).inDays < 35) {
      return const PlateauReport(
          false, ['Need about 5 weeks of history to judge progress.'], 0.2);
    }

    final recent = span(14, 0), prev = span(28, 14);
    final rl = load(recent), pl = load(prev);
    final change = pl == 0 ? 0.0 : (rl - pl) / pl;
    if (change.abs() >= 0.05) return const PlateauReport(false, [], 0.6);

    final why = <String>[];
    final activeDays = recent.map((x) => dayOnly(x.date)).toSet().length;
    if (activeDays < 4) {
      why.add('Low consistency: only $activeDays active days in the last 2 weeks.');
    }
    final types = <String, int>{};
    for (final x in recent) {
      types[x.type] = (types[x.type] ?? 0) + 1;
    }
    if (types.isNotEmpty && recent.length >= 4) {
      final top = types.values.reduce(max) / recent.length;
      if (top > 0.9) why.add('Very repetitive training (almost all one activity).');
    }
    if (recent.isNotEmpty) {
      final loads = recent.map((x) => x.load).toList();
      final mean = loads.reduce((a, b) => a + b) / loads.length;
      final spread = loads.map((l) => (l - mean).abs()).reduce(max);
      if (mean > 0 && spread / mean < 0.15) {
        why.add('Sessions are almost identical - no progression.');
      }
    }
    if (why.isEmpty) {
      why.add('Load is flat vs the previous 2 weeks; try a small, gradual progression.');
    }
    return PlateauReport(true, why, 0.6);
  }
}

// ---------------------------------------------------- ADAPTIVE SESSION
class SessionSuggestion {
  final String title;
  final double durationMin;
  final String intensity;
  final List<String> reasons;
  const SessionSuggestion(this.title, this.durationMin, this.intensity, this.reasons);
}

class AdaptivePlan {
  static SessionSuggestion next(
      List<WorkoutRecord> w, DailyDecision d, DateTime today) {
    final end = dayOnly(today).add(const Duration(days: 1));
    final recent = w
        .where((x) => !x.date.isBefore(end.subtract(const Duration(days: 28))))
        .toList();
    final double avg = recent.isEmpty
        ? 20.0
        : recent.map((x) => x.durationMin).reduce((a, b) => a + b) /
            recent.length;

    switch (d.mode) {
      case DailyMode.push:
        return SessionSuggestion(
            'Progression session', (avg * 1.08).roundToDouble(), 'moderate', [
          'Recovery and load allow it: +8% vs your usual ${avg.round()} min (kept under 10%).'
        ]);
      case DailyMode.maintain:
        return SessionSuggestion('Steady session', avg.roundToDouble(), 'easy',
            ['Hold your usual ${avg.round()} min at a comfortable effort.']);
      case DailyMode.recover:
        return SessionSuggestion(
            'Recovery walk / mobility',
            max(10.0, (avg * 0.5).roundToDouble()),
            'easy',
            ['Take it light today; rest is also a valid choice.']);
    }
  }
}

// ------------------------------------------------------- WEEKLY REVIEW
class WeeklyReview {
  final int sessions, activeDays;
  final double distanceKm, loadChangePct;
  final List<PersonalRecord> newPRs;
  final String weakArea, nextWeekFocus;
  const WeeklyReview(this.sessions, this.activeDays, this.distanceKm,
      this.loadChangePct, this.newPRs, this.weakArea, this.nextWeekFocus);

  static WeeklyReview build(
      List<WorkoutRecord> w, DailyDecision d, DateTime today) {
    final end = dayOnly(today).add(const Duration(days: 1));
    List<WorkoutRecord> span(int from, int to) => w
        .where((x) =>
            !x.date.isBefore(end.subtract(Duration(days: from))) &&
            x.date.isBefore(end.subtract(Duration(days: to))))
        .toList();
    double load(List<WorkoutRecord> l) {
      var s = 0.0;
      for (final x in l) {
        s += x.load;
      }
      return s;
    }

    final thisWeek = span(7, 0), lastWeek = span(14, 7);
    final change = load(lastWeek) == 0
        ? 0.0
        : (load(thisWeek) - load(lastWeek)) / load(lastWeek) * 100;
    final score = PerformanceScoreEngine.compute(w, d, today);

    final subs = <String, double>{
      'Consistency': score.consistency,
      'Recovery': score.recovery,
      'Training load': score.training,
      'Progress': score.progress,
    };
    final weak = subs.entries.reduce((a, b) => a.value <= b.value ? a : b).key;
    const focus = <String, String>{
      'Consistency': 'Aim for a regular schedule: 3 short sessions beat 1 long one.',
      'Recovery': 'Prioritise sleep and one full easy day.',
      'Training load': 'Keep weekly load close to your 4-week normal.',
      'Progress': 'Add a small progression (about 5-8%) to one session.',
    };

    var dist = 0.0;
    for (final x in thisWeek) {
      dist += x.distanceKm;
    }
    return WeeklyReview(
      thisWeek.length,
      thisWeek.map((x) => dayOnly(x.date)).toSet().length,
      dist,
      change,
      PRIntelligence.find(w, today).where((p) => p.isNew).toList(),
      weak,
      focus[weak]!,
    );
  }
}
