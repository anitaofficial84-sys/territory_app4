import 'dart:math' as math;
import 'package:latlong2/latlong.dart';
class GpsSample {
  final LatLng position; final DateTime timestamp; final double accuracyM; final double? speedMps;
  const GpsSample({required this.position,required this.timestamp,required this.accuracyM,this.speedMps});
}
enum GpsSampleDecision { accepted, rejectedInvalid, rejectedSpeed, ignoredSignalGap, acceptedStationary }
class GpsEngineConfig {
  final double maxSpeedMps,maxAccuracyM,stationarySpeedMps,resumeSpeedMps,minimumMovementM;
  final double slowResumeDistanceM;
  final Duration stationaryTimeout,maxGap,maxBridgeGap,movingGrace;
  const GpsEngineConfig({this.maxSpeedMps=12.5,this.maxAccuracyM=15,this.stationarySpeedMps=.8,
    this.stationaryTimeout=const Duration(seconds:12),this.resumeSpeedMps=1.5,
    this.maxGap=const Duration(seconds:15),this.maxBridgeGap=const Duration(seconds:60),
    this.slowResumeDistanceM=8,this.minimumMovementM=1.5,
    this.movingGrace=const Duration(seconds:6)});
}
class GpsEngineResult {
  final GpsSampleDecision decision; final bool moving,autoPaused; final double distanceM;
  final int movingSeconds; final String reason;
  const GpsEngineResult({required this.decision,required this.moving,required this.autoPaused,
    required this.distanceM,required this.movingSeconds,required this.reason});
}
/// Counters that show why distance or time went missing on a run (weak accuracy, unrealistic jumps, no-fix gaps).
class GpsDiagnostics {
  final int rejectedAccuracy,rejectedSpeed,gapsBridged,gapsLost,lostGapSeconds; final double bridgedMeters;
  const GpsDiagnostics({this.rejectedAccuracy=0,this.rejectedSpeed=0,this.gapsBridged=0,this.gapsLost=0,this.lostGapSeconds=0,this.bridgedMeters=0});
  String get label=>'rej ${rejectedAccuracy}a/${rejectedSpeed}s \u2022 gaps $gapsBridged ok/$gapsLost lost (${lostGapSeconds}s)';
}
class GpsEngine {
  GpsEngine({GpsEngineConfig config=const GpsEngineConfig()}):_config=config;
  // roundResult:false is essential: latlong2 rounds to whole metres by default, which turns a
  // 1.3 m walking step into 1 m (and 2.6 m into 3 m) and corrupts both distance and speed.
  final GpsEngineConfig _config; final Distance _distance=const Distance(roundResult:false);
  GpsSample? _lastAccepted; DateTime? _lastMovingAt,_stationarySince;
  /// Last position that was counted towards distance. Distance is measured from here, so slow
  /// steps (below the movement threshold) add up instead of being thrown away one by one.
  LatLng? _anchor;
  bool _autoPaused=false,_hasMovement=false;
  double _distanceM=0,_maxSpeedMps=0,_recentSpeedMps=0; int _movingMs=0;
  int _rejectedAccuracy=0,_rejectedSpeed=0,_gapsBridged=0,_gapsLost=0,_lostGapMs=0; double _bridgedM=0;
  /// Last few moving speeds. Max speed is the median of these, so one GPS spike cannot set it.
  final List<double> _speedWin=<double>[];
  /// Where the current auto-pause began. A slow walker is judged against this, not against the last fix.
  LatLng? _pauseOrigin;
  GpsEngineResult process(GpsSample sample) {
    if(!_valid(sample)){
      if(sample.accuracyM.isFinite&&sample.accuracyM>_config.maxAccuracyM)_rejectedAccuracy++;
      return _result(GpsSampleDecision.rejectedInvalid,0,'invalid sample');
    }
    final previous=_lastAccepted;
    if(previous==null){_lastAccepted=sample;_anchor=sample.position;_lastMovingAt=null;_hasMovement=false;return _result(GpsSampleDecision.accepted,0,'first fix');}
    final elapsed=sample.timestamp.difference(previous.timestamp);
    if(elapsed<=Duration.zero)return _result(GpsSampleDecision.rejectedInvalid,0,'timestamp moved backwards');
    if(elapsed>_config.maxGap){
      final bridged=_tryBridgeGap(sample,elapsed);
      if(bridged!=null)return bridged;
      _gapsLost++;_lostGapMs+=elapsed.inMilliseconds;_speedWin.clear();
      _pauseOrigin=null;_recentSpeedMps=0;
      _lastAccepted=null;_anchor=null;_lastMovingAt=null;_stationarySince=null;_hasMovement=false;
      return _result(GpsSampleDecision.ignoredSignalGap,0,'signal gap');
    }
    final meters=_distance.as(LengthUnit.Meter,previous.position,sample.position);
    final fromAnchor=_distance.as(LengthUnit.Meter,_anchor??previous.position,sample.position);
    final derivedSpeed=meters/elapsed.inMilliseconds*1000;
    final reported=sample.speedMps;
    final hasReported=reported!=null&&reported.isFinite&&reported>=0;
    final effective=hasReported?math.max(derivedSpeed,reported):derivedSpeed;
    // Moving needs positional evidence: the fix moved past the accuracy-scaled threshold since the last counted
    // position, or we are already moving and the positions themselves still imply more than stationary speed.
    // A reported speed alone (noisy sensor while standing still) must not flip the state to "moving".
    final movementThreshold=math.max(_config.minimumMovementM,sample.accuracyM*0.35);
    final hasEvidence=fromAnchor>=movementThreshold||(_hasMovement&&derivedSpeed>_config.stationarySpeedMps);
    final unsupported=!_autoPaused&&!hasEvidence&&effective>_config.stationarySpeedMps;
    if(derivedSpeed>_config.maxSpeedMps||(hasReported&&reported>_config.maxSpeedMps)){
      _rejectedSpeed++;
      return _result(GpsSampleDecision.rejectedSpeed,0,'unrealistic speed');
    }
    // Resume needs real evidence of walking/running: Doppler speed (position-derived speed is mostly noise while
    // standing still) or a displacement from where the pause began, which also catches slow walkers.
    final resumeSpeed=hasReported?reported:derivedSpeed;
    final fromPause=_pauseOrigin==null?0.0:_distance.as(LengthUnit.Meter,_pauseOrigin!,sample.position);
    final slowResume=_autoPaused&&fromPause>=math.max(_config.slowResumeDistanceM,sample.accuracyM*1.5);
    if(effective<=_config.stationarySpeedMps||unsupported){
      // A noisy or stop-start fix must not wipe the moving state: _lastMovingAt and _recentSpeedMps are kept, so a
      // short flicker is credited once movement is confirmed again (see movingGrace). A real pause clears them.
      _hasMovement=false;
      _stationarySince??=previous.timestamp;
      // Weak fixes (accuracy > 15 m) jitter a lot, so wait longer before declaring a real pause.
      final timeout=sample.accuracyM>15?_config.stationaryTimeout*2.5:_config.stationaryTimeout;
      if(sample.timestamp.difference(_stationarySince!)>=timeout){_autoPaused=true;_pauseOrigin??=sample.position;_lastMovingAt=null;_recentSpeedMps=0;}
    }else if(_autoPaused&&(resumeSpeed>=_config.resumeSpeedMps||slowResume)){
      // A slow walker is only recognised after moving past the pause threshold. That walk is real movement, so credit it.
      final credit=slowResume?fromPause:0.0;
      _autoPaused=false;_pauseOrigin=null;_recentSpeedMps=effective;_stationarySince=null;_lastMovingAt=sample.timestamp;_lastAccepted=sample;_anchor=sample.position;_hasMovement=true;
      _distanceM+=credit;return _result(GpsSampleDecision.accepted,credit,'resumed');
    }else if(!_autoPaused){_stationarySince=null;}
    final movingNow=!_autoPaused&&!unsupported&&effective>_config.stationarySpeedMps;
    var acceptedDistance=0.0;
    if(movingNow){
      if(_lastMovingAt!=null){
        final ms=sample.timestamp.difference(_lastMovingAt!).inMilliseconds;
        // Back-to-back moving fixes always count. After a flicker the gap is credited only if it was short.
        final contiguous=_lastMovingAt==previous.timestamp;
        if(ms>0&&(contiguous||ms<=_config.movingGrace.inMilliseconds))_movingMs+=ms;
      }
      _lastMovingAt=sample.timestamp;_hasMovement=true;_trackMaxSpeed(effective);
      // Doppler speed is not distorted by the smoothing filter catching up, so prefer it for the recent-speed estimate.
      final trusted=hasReported&&reported>_config.stationarySpeedMps?reported:effective;
      _recentSpeedMps=_recentSpeedMps<=0?trusted:_recentSpeedMps*0.8+trusted*0.2;
      if(fromAnchor>=movementThreshold){acceptedDistance=fromAnchor;_distanceM+=fromAnchor;_anchor=sample.position;}
    }
    // While stationary or auto-paused the anchor follows the position, so a pause is never bridged.
    // An "unsupported" sample (reported speed without positional evidence) keeps the anchor in place, so slow
    // steps can still add up to the movement threshold instead of being reset on every sample.
    if(!movingNow&&!unsupported)_anchor=sample.position;
    _lastAccepted=sample;
    return _result(_autoPaused?GpsSampleDecision.acceptedStationary:GpsSampleDecision.accepted,
      acceptedDistance,_autoPaused?'auto-paused: stationary':'accepted');
  }
  /// A short signal gap (trees, tall buildings) while running used to throw the whole stretch away.
  /// Bridge it with a straight line from the last counted position, but only when the implied speed still
  /// matches how fast the person was just moving. Never bridges an auto-pause, a manual segment break,
  /// a gap with no prior movement, or a gap longer than maxBridgeGap.
  GpsEngineResult? _tryBridgeGap(GpsSample sample,Duration elapsed){
    if(_autoPaused||!_movedRecently()||_anchor==null||_recentSpeedMps<=0||elapsed>_config.maxBridgeGap)return null;
    final meters=_distance.as(LengthUnit.Meter,_anchor!,sample.position);
    final speed=meters/elapsed.inMilliseconds*1000;
    if(speed<=_config.stationarySpeedMps||speed>_config.maxSpeedMps)return null;
    if(speed<_recentSpeedMps*0.4||speed>_recentSpeedMps*1.5)return null;
    _distanceM+=meters;_movingMs+=elapsed.inMilliseconds;_maxSpeedMps=math.max(_maxSpeedMps,speed);_gapsBridged++;_bridgedM+=meters;
    _anchor=sample.position;_lastMovingAt=sample.timestamp;_stationarySince=null;_hasMovement=true;
    _lastAccepted=sample;
    return _result(GpsSampleDecision.accepted,meters,'bridged signal gap');
  }
  /// Starts a fresh segment without clearing accumulated activity totals.
  void breakSegment(){_lastAccepted=null;_anchor=null;_lastMovingAt=null;_stationarySince=null;_autoPaused=false;_hasMovement=false;_pauseOrigin=null;_recentSpeedMps=0;_speedWin.clear();}
  void reset(){breakSegment();_distanceM=0;_maxSpeedMps=0;_movingMs=0;_rejectedAccuracy=0;_rejectedSpeed=0;_gapsBridged=0;_gapsLost=0;_lostGapMs=0;_bridgedM=0;}
  GpsDiagnostics get diagnostics=>GpsDiagnostics(rejectedAccuracy:_rejectedAccuracy,rejectedSpeed:_rejectedSpeed,gapsBridged:_gapsBridged,
    gapsLost:_gapsLost,lostGapSeconds:(_lostGapMs/1000).round(),bridgedMeters:_bridgedM);
  /// True while the person was moving just before the last accepted fix, also across a short stop-start flicker.
  bool _movedRecently(){
    if(_hasMovement)return true;
    final m=_lastMovingAt,l=_lastAccepted;
    return m!=null&&l!=null&&l.timestamp.difference(m)<=_config.movingGrace;
  }
  void _trackMaxSpeed(double v){
    _speedWin.add(v);if(_speedWin.length>5)_speedWin.removeAt(0);
    if(_speedWin.length<3)return;
    final s=[..._speedWin]..sort();
    _maxSpeedMps=math.max(_maxSpeedMps,s[s.length~/2]);
  }
  double get maxAccuracyM=>_config.maxAccuracyM; bool get isAutoPaused=>_autoPaused; bool get isMoving=>!_autoPaused&&_hasMovement;
  double get distanceM=>_distanceM; double get maxSpeedMps=>_maxSpeedMps; int get movingSeconds=>(_movingMs/1000).round();
  bool _valid(GpsSample s)=>s.position.latitude.isFinite&&s.position.longitude.isFinite&&
    s.position.latitude>=-90&&s.position.latitude<=90&&s.position.longitude>=-180&&s.position.longitude<=180&&
    s.accuracyM.isFinite&&s.accuracyM>0&&s.accuracyM<=_config.maxAccuracyM;
  GpsEngineResult _result(GpsSampleDecision d,double distance,String reason)=>GpsEngineResult(
    decision:d,moving:isMoving,autoPaused:_autoPaused,distanceM:distance,movingSeconds:movingSeconds,reason:reason);
}
