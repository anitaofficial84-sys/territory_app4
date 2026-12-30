import 'dart:convert';
import 'dart:typed_data';

import 'package:share_plus/share_plus.dart';

import 'activity_model.dart';
import 'daily_activity.dart';

/// Pure builders for exported files (easy to test).
class ExportBuilder {
  ExportBuilder._();

  static String _csv(String v) {
    var safe = v;
    if (safe.isNotEmpty &&
        (safe.startsWith('=') ||
            safe.startsWith('+') ||
            safe.startsWith('-') ||
            safe.startsWith('@') ||
            safe.startsWith('\t') ||
            safe.startsWith('\r'))) {
      safe = "'$safe";
    }
    final needsQuotes =
        safe.contains(',') || safe.contains('"') || safe.contains('\n') || safe.contains('\r');
    if (!needsQuotes) return safe;
    final escaped = safe.replaceAll('"', '""');
    return '"$escaped"';
  }

  static String _xml(String v) => v
      .replaceAll('&', '&amp;')
      .replaceAll('<', '&lt;')
      .replaceAll('>', '&gt;')
      .replaceAll('"', '&quot;')
      .replaceAll("'", '&apos;');

  static String _date(DateTime d) =>
      '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

  static String activitiesCsv(List<Activity> activities) {
    final b = StringBuffer(
        'id,sport,started,ended,distance_km,moving_seconds,elapsed_seconds,elevation_gain_m,max_speed_kmh,avg_pace_min_per_km\n');
    for (final a in activities) {
      b.writeln(<Object>[
        _csv(a.id),
        _csv(a.sport),
        a.started.toUtc().toIso8601String(),
        a.ended.toUtc().toIso8601String(),
        a.distanceKm.toStringAsFixed(3),
        a.movingSeconds,
        a.elapsedSeconds,
        a.elevationGainM.toStringAsFixed(1),
        a.maxSpeedKmh.toStringAsFixed(1),
        a.avgPaceMinPerKm.toStringAsFixed(2),
      ].join(','));
    }
    return b.toString();
  }

  static String dailyCsv(List<DailyActivity> days) {
    final sorted = List<DailyActivity>.of(days)
      ..sort((a, b) => a.date.compareTo(b.date));
    final b = StringBuffer(
        'date,steps,distance_km,active_minutes,sessions,active_calories\n');
    for (final d in sorted) {
      b.writeln(<Object>[
        _date(d.date),
        d.steps,
        d.distanceKm.toStringAsFixed(3),
        d.activeMinutes,
        d.sessions,
        d.activeCalories.toStringAsFixed(0),
      ].join(','));
    }
    return b.toString();
  }

  static String gpx(List<Activity> activities) {
    final b = StringBuffer()
      ..writeln('<?xml version="1.0" encoding="UTF-8"?>')
      ..writeln(
          '<gpx version="1.1" creator="Territory" xmlns="http://www.topografix.com/GPX/1/1">');
    for (final a in activities) {
      if (a.points.isEmpty) continue;
      b.writeln('<trk><name>${_xml('${a.sport} ${_date(a.started)} ${a.id}')}</name><trkseg>');
      for (final p in a.points) {
        if (!p.lat.isFinite || !p.lng.isFinite || !p.altitude.isFinite) continue;
        b.writeln(
            '<trkpt lat="${p.lat.toStringAsFixed(6)}" lon="${p.lng.toStringAsFixed(6)}"><ele>${p.altitude.toStringAsFixed(1)}</ele><time>${p.time.toUtc().toIso8601String()}</time></trkpt>');
      }
      b.writeln('</trkseg></trk>');
    }
    b.writeln('</gpx>');
    return b.toString();
  }
}

class ExportService {
  ExportService._();

  static Future<void> shareFile({
    required String fileName,
    required String content,
    required String mimeType,
  }) async {
    final bytes = Uint8List.fromList(utf8.encode(content));
    await SharePlus.instance.share(ShareParams(
      files: <XFile>[XFile.fromData(bytes, mimeType: mimeType, name: fileName)],
      fileNameOverrides: <String>[fileName],
    ));
  }

  static Future<void> shareText(String text) async {
    await SharePlus.instance.share(ShareParams(text: text));
  }
}
