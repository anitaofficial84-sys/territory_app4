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
  final Duration stationaryTimeout,maxGap,maxBridgeGap;
  const GpsEngineConfig({this.maxSpeedMps=12.5,this.maxAccuracyM=15,this.stationarySpeedMps=.8,
    this.stationaryTimeout=const Duration(seconds:12),this.resumeSpeedMps=1.5,
    this.maxGap=const Duration(seconds:15),this.maxBridgeGap=const Duration(seconds:60),
    this.slowResumeDistanceM=8,this.minimumMovementM=1.5});
}
class GpsEngineResult {
  final GpsSampleDecision decision; final bool moving,autoPaused; final double distanceM;
  final int movingSeconds; final String reason;
  const GpsEngineResult({required this.decision,required this.moving,required this.autoPaused,
    required this.distanceM,required this.movingSeconds,required this.reason});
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
  /// Where the current auto-pause began. A slow walker is judged against this, not against the last fix.
  LatLng? _pauseOrigin;
  GpsEngineResult process(GpsSample sample) {
    if(!_valid(sample))return _result(GpsSampleDecision.rejectedInvalid,0,'invalid sample');
    final previous=_lastAccepted;
    if(previous==null){_lastAccepted=sample;_anchor=sample.position;_lastMovingAt=null;_hasMovement=false;return _result(GpsSampleDecision.accepted,0,'first fix');}
    final elapsed=sample.timestamp.difference(previous.timestamp);
    if(elapsed<=Duration.zero)return _result(GpsSampleDecision.rejectedInvalid,0,'timestamp moved backwards');
    if(elapsed>_config.maxGap){
      final bridged=_tryBridgeGap(sample,elapsed);
      if(bridged!=null)return bridged;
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
    if(derivedSpeed>_config.maxSpeedMps||(hasReported&&reported>_config.maxSpeedMps))
      return _result(GpsSampleDecision.rejectedSpeed,0,'unrealistic speed');
    // Resume needs real evidence of walking/running: Doppler speed (position-derived speed is mostly noise while
    // standing still) or a displacement from where the pause began, which also catches slow walkers.
    final resumeSpeed=hasReported?reported:derivedSpeed;
    final fromPause=_pauseOrigin==null?0.0:_distance.as(LengthUnit.Meter,_pauseOrigin!,sample.position);
    final slowResume=_autoPaused&&fromPause>=math.max(_config.slowResumeDistanceM,sample.accuracyM*1.5);
    if(effective<=_config.stationarySpeedMps||unsupported){
      _lastMovingAt=null;_hasMovement=false;_recentSpeedMps=0;
      _stationarySince??=previous.timestamp;
      if(sample.timestamp.difference(_stationarySince!)>=_config.stationaryTimeout){_autoPaused=true;_pauseOrigin??=sample.position;}
    }else if(_autoPaused&&(resumeSpeed>=_config.resumeSpeedMps||slowResume)){
      _autoPaused=false;_pauseOrigin=null;_recentSpeedMps=effective;_stationarySince=null;_lastMovingAt=sample.timestamp;_lastAccepted=sample;_anchor=sample.position;_hasMovement=true;
      return _result(GpsSampleDecision.accepted,0,'resumed');
    }else if(!_autoPaused){_stationarySince=null;}
    final movingNow=!_autoPaused&&!unsupported&&effective>_config.stationarySpeedMps;
    var acceptedDistance=0.0;
    if(movingNow){
      if(_lastMovingAt!=null){final ms=sample.timestamp.difference(_lastMovingAt!).inMilliseconds;if(ms>0)_movingMs+=ms;}
      _lastMovingAt=sample.timestamp;_hasMovement=true;_maxSpeedMps=math.max(_maxSpeedMps,effective);
      _recentSpeedMps=_recentSpeedMps<=0?effective:_recentSpeedMps*0.8+effective*0.2;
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
    if(_autoPaused||!_hasMovement||_anchor==null||_recentSpeedMps<=0||elapsed>_config.maxBridgeGap)return null;
    final meters=_distance.as(LengthUnit.Meter,_anchor!,sample.position);
    final speed=meters/elapsed.inMilliseconds*1000;
    if(speed<=_config.stationarySpeedMps||speed>_config.maxSpeedMps)return null;
    if(speed<_recentSpeedMps*0.4||speed>_recentSpeedMps*1.5)return null;
    _distanceM+=meters;_movingMs+=elapsed.inMilliseconds;_maxSpeedMps=math.max(_maxSpeedMps,speed);
    _anchor=sample.position;_lastMovingAt=sample.timestamp;_stationarySince=null;_hasMovement=true;
    _lastAccepted=sample;
    return _result(GpsSampleDecision.accepted,meters,'bridged signal gap');
  }
  /// Starts a fresh segment without clearing accumulated activity totals.
  void breakSegment(){_lastAccepted=null;_anchor=null;_lastMovingAt=null;_stationarySince=null;_autoPaused=false;_hasMovement=false;_pauseOrigin=null;_recentSpeedMps=0;}
  void reset(){breakSegment();_distanceM=0;_maxSpeedMps=0;_movingMs=0;}
  double get maxAccuracyM=>_config.maxAccuracyM; bool get isAutoPaused=>_autoPaused; bool get isMoving=>!_autoPaused&&_hasMovement;
  double get distanceM=>_distanceM; double get maxSpeedMps=>_maxSpeedMps; int get movingSeconds=>(_movingMs/1000).round();
  bool _valid(GpsSample s)=>s.position.latitude.isFinite&&s.position.longitude.isFinite&&
    s.position.latitude>=-90&&s.position.latitude<=90&&s.position.longitude>=-180&&s.position.longitude<=180&&
    s.accuracyM.isFinite&&s.accuracyM>0&&s.accuracyM<=_config.maxAccuracyM;
  GpsEngineResult _result(GpsSampleDecision d,double distance,String reason)=>GpsEngineResult(
    decision:d,moving:isMoving,autoPaused:_autoPaused,distanceM:distance,movingSeconds:movingSeconds,reason:reason);
}
