import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:territory_app/gps_engine.dart';
GpsSample sample(double lat,double lng,int seconds,{double accuracy=5,double? speed})=>
  GpsSample(position:LatLng(lat,lng),timestamp:DateTime.fromMillisecondsSinceEpoch(seconds*1000),accuracyM:accuracy,speedMps:speed);
void main(){
 test('rejects unrealistic GPS jump without changing distance',(){
  final e=GpsEngine();e.process(sample(28,77,0));final r=e.process(sample(28.01,77,1));
  expect(r.decision,GpsSampleDecision.rejectedSpeed);expect(e.distanceM,0);
 });
 test('rejects poor, zero, and invalid-coordinate fixes',(){
  final e=GpsEngine();
  expect(e.process(sample(28,77,0,accuracy:80)).decision,GpsSampleDecision.rejectedInvalid);
  expect(e.process(sample(28,77,1,accuracy:0)).decision,GpsSampleDecision.rejectedInvalid);
  expect(e.process(sample(91,77,2)).decision,GpsSampleDecision.rejectedInvalid);
 });
 test('rejects impossible reported speed',(){
  final e=GpsEngine();e.process(sample(28,77,0));final r=e.process(sample(28,77.00001,1,speed:30));
  expect(r.decision,GpsSampleDecision.rejectedSpeed);expect(e.distanceM,0);
 });
 test('auto pauses after sustained stationary period',(){
  final e=GpsEngine();e.process(sample(28,77,0));e.process(sample(28,77.00001,5,speed:.2));
  final r=e.process(sample(28,77.00001,13,speed:.2));
  expect(r.decision,GpsSampleDecision.acceptedStationary);expect(e.isAutoPaused,isTrue);
 });
 test('resumes from new baseline without counting pause jump',(){
  final e=GpsEngine();e.process(sample(28,77,0));e.process(sample(28,77.00001,5,speed:.2));
  e.process(sample(28,77.00001,13,speed:.2));final r=e.process(sample(28,77.00002,14,speed:2));
  expect(e.isAutoPaused,isFalse);expect(e.isMoving,isTrue);expect(r.distanceM,0);
 });
 test('signal gap breaks segment and never bridges distance',(){
  final e=GpsEngine();e.process(sample(28,77,0));final gap=e.process(sample(28,77.001,30,speed:2));
  expect(gap.decision,GpsSampleDecision.ignoredSignalGap);expect(e.distanceM,0);
  expect(e.process(sample(28,77.001,31,speed:2)).distanceM,0);
  expect(e.process(sample(28,77.00102,32,speed:2)).distanceM,greaterThan(0));
 });
 test('accuracy-scaled movement threshold suppresses GPS jitter',(){
  final e=GpsEngine();
  e.process(sample(28,77,0,accuracy:10));
  final r=e.process(sample(28,77.00002,1,accuracy:10,speed:1.0));
  expect(r.decision,GpsSampleDecision.accepted);
  expect(e.distanceM,0);
 });
 test('moving time counts accepted moving intervals',(){
  final e=GpsEngine();e.process(sample(28,77,0));e.process(sample(28,77.00002,5,speed:2));
  e.process(sample(28,77.00004,10,speed:2));expect(e.movingSeconds,5);
 });
 test('manual segment break preserves totals and prevents pause bridging',(){
  final e=GpsEngine();e.process(sample(28,77,0));e.process(sample(28,77.00002,5,speed:2));
  final d=e.distanceM,t=e.movingSeconds;e.breakSegment();
  expect(e.process(sample(28,77.01,100,speed:2)).distanceM,0);
  expect(e.distanceM,d);expect(e.movingSeconds,t);
  expect(e.process(sample(28,77.01002,101,speed:2)).distanceM,greaterThan(0));
 });
 test('reported speed alone does not mark a near-stationary fix as moving',(){
  final e=GpsEngine();e.process(sample(28,77,0,accuracy:10));
  for(var i=1;i<=8;i++){
   e.process(sample(28,i.isEven?77:77.00002,i,accuracy:10,speed:1.0));
  }
  expect(e.isMoving,isFalse);expect(e.movingSeconds,0);expect(e.distanceM,0);expect(e.isAutoPaused,isFalse);
 });
 test('slow walking steps still accumulate distance and moving time',(){
  final e=GpsEngine();
  for(var i=0;i<=10;i++){
   e.process(sample(28+i*0.0000117,77,i,speed:1.3));
  }
  expect(e.isMoving,isTrue);expect(e.distanceM,closeTo(13,1.5));expect(e.movingSeconds,greaterThanOrEqualTo(7));
 });

 test('single stationary sample does not trigger slow sampling',(){
  final e=GpsEngine();e.process(sample(28,77,0));
  final r=e.process(sample(28,77,1,speed:.2));
  expect(r.suggestSlowSampling,isFalse);
 });
 test('sustained stationary samples trigger slow sampling at three',(){
  final e=GpsEngine();e.process(sample(28,77,0));
  final a=e.process(sample(28,77,1,speed:.2));
  final b=e.process(sample(28,77,2,speed:.2));
  final c=e.process(sample(28,77,3,speed:.2));
  expect(a.suggestSlowSampling,isFalse);
  expect(b.suggestSlowSampling,isFalse);
  expect(c.suggestSlowSampling,isTrue);
 });
 test('moving sample resets consecutive stationary counter',(){
  final e=GpsEngine();e.process(sample(28,77,0));
  final a=e.process(sample(28,77,1,speed:.2));
  final b=e.process(sample(28,77,2,speed:.2));
  final c=e.process(sample(28,77.00006,3,speed:2));
  expect(a.suggestSlowSampling,isFalse);
  expect(b.suggestSlowSampling,isFalse);
  expect(c.moving,isTrue);
  expect(c.suggestSlowSampling,isFalse);
 });
 test('auto-pause immediately suggests slow sampling',(){
  final e=GpsEngine();e.process(sample(28,77,0));
  e.process(sample(28,77.00001,5,speed:.2));
  final r=e.process(sample(28,77.00001,13,speed:.2));
  expect(r.autoPaused,isTrue);
  expect(r.suggestSlowSampling,isTrue);
 });
 test('resuming from auto-pause clears slow-sampling suggestion',(){
  final e=GpsEngine();e.process(sample(28,77,0));
  e.process(sample(28,77.00001,5,speed:.2));
  final paused=e.process(sample(28,77.00001,13,speed:.2));
  expect(paused.suggestSlowSampling,isTrue);
  final resumed=e.process(sample(28,77.00002,14,speed:2));
  expect(resumed.autoPaused,isFalse);
  expect(resumed.moving,isTrue);
  expect(resumed.suggestSlowSampling,isFalse);
 });
 test('rejected invalid sample does not increment stationary counter',(){
  final e=GpsEngine();e.process(sample(28,77,0));
  e.process(sample(28,77,1,speed:.2));
  e.process(sample(28,77,2,speed:.2));
  final r=e.process(sample(28,77,3,accuracy:80,speed:.2));
  expect(r.decision,GpsSampleDecision.rejectedInvalid);
  expect(r.suggestSlowSampling,isFalse);
 });
 test('rejected speed sample does not increment stationary counter',(){
  final e=GpsEngine();e.process(sample(28,77,0));
  e.process(sample(28,77,1,speed:.2));
  e.process(sample(28,77,2,speed:.2));
  final r=e.process(sample(28.01,77,3));
  expect(r.decision,GpsSampleDecision.rejectedSpeed);
  expect(r.suggestSlowSampling,isFalse);
 });
 test('rejected invalid sample does not reset stationary counter',(){
  final e=GpsEngine();e.process(sample(28,77,0));
  e.process(sample(28,77,1,speed:.2));
  e.process(sample(28,77,2,speed:.2));
  final rejected=e.process(sample(28,77,3,accuracy:80,speed:.2));
  final next=e.process(sample(28,77,4,speed:.2));
  expect(rejected.decision,GpsSampleDecision.rejectedInvalid);
  expect(next.suggestSlowSampling,isTrue);
 });
 test('rejected speed sample does not reset stationary counter',(){
  final e=GpsEngine();e.process(sample(28,77,0));
  e.process(sample(28,77,1,speed:.2));
  e.process(sample(28,77,2,speed:.2));
  final rejected=e.process(sample(28.01,77,3));
  final next=e.process(sample(28,77,4,speed:.2));
  expect(rejected.decision,GpsSampleDecision.rejectedSpeed);
  expect(next.suggestSlowSampling,isTrue);
 });
 test('signal gap resets stationary counter and next baseline starts fresh',(){
  final e=GpsEngine();e.process(sample(28,77,0));
  e.process(sample(28,77,1,speed:.2));
  e.process(sample(28,77,2,speed:.2));
  final gap=e.process(sample(28,77,30,speed:.2));
  expect(gap.decision,GpsSampleDecision.ignoredSignalGap);
  expect(gap.suggestSlowSampling,isFalse);
  final baseline=e.process(sample(28,77,31,speed:.2));
  final firstStationary=e.process(sample(28,77,32,speed:.2));
  expect(baseline.suggestSlowSampling,isFalse);
  expect(firstStationary.suggestSlowSampling,isFalse);
 });
 test('sampling slowdown threshold can be configured to two points',(){
  final e=GpsEngine(config:const GpsEngineConfig(samplingSlowdownPoints:2));
  e.process(sample(28,77,0));
  final a=e.process(sample(28,77,1,speed:.2));
  final b=e.process(sample(28,77,2,speed:.2));
  expect(a.suggestSlowSampling,isFalse);
  expect(b.suggestSlowSampling,isTrue);
 });
 test('breakSegment resets stationary counter and skips new first fix',(){
  final e=GpsEngine();e.process(sample(28,77,0));
  e.process(sample(28,77,1,speed:.2));
  e.process(sample(28,77,2,speed:.2));
  e.breakSegment();
  final baseline=e.process(sample(28,77,100));
  final a=e.process(sample(28,77,101,speed:.2));
  final b=e.process(sample(28,77,102,speed:.2));
  final c=e.process(sample(28,77,103,speed:.2));
  expect(baseline.suggestSlowSampling,isFalse);
  expect(a.suggestSlowSampling,isFalse);
  expect(b.suggestSlowSampling,isFalse);
  expect(c.suggestSlowSampling,isTrue);
 });
 test('backwards timestamp is a no-op for stationary counter',(){
  final e=GpsEngine();e.process(sample(28,77,0));
  e.process(sample(28,77,1,speed:.2));
  e.process(sample(28,77,2,speed:.2));
  final backwards=e.process(sample(28,77,1,speed:.2));
  final next=e.process(sample(28,77,3,speed:.2));
  expect(backwards.decision,GpsSampleDecision.rejectedInvalid);
  expect(backwards.suggestSlowSampling,isFalse);
  expect(next.suggestSlowSampling,isTrue);
 });

 test('slow jog at 5m accuracy stays moving without slowdown',(){
  final e=GpsEngine();
  e.process(sample(28,77,0,accuracy:5,speed:2.38));
  var movingAt=-1;
  for(var i=1;i<=10;i++){
   final lat=28+i*(2.38/111195);
   final r=e.process(sample(lat,77,i,accuracy:5,speed:2.38));
   if(r.moving&&movingAt<0)movingAt=i;
   expect(r.suggestSlowSampling,isFalse,reason:'slowdown at sample $i');
  }
  expect(movingAt,1);
  expect(e.isMoving,isTrue);
 });
 test('slow jog at 15m accuracy and 7min pace establishes movement by sample three',(){
  final e=GpsEngine();
  e.process(sample(28,77,0,accuracy:15,speed:2.38));
  var movingAt=-1;
  for(var i=1;i<=10;i++){
   final lat=28+i*(2.38/111195);
   final r=e.process(sample(lat,77,i,accuracy:15,speed:2.38));
   if(r.moving&&movingAt<0)movingAt=i;
   expect(r.suggestSlowSampling,isFalse,reason:'slowdown at sample $i');
  }
  expect(movingAt,3);
  expect(e.isMoving,isTrue);
 });
 test('slow jog at 15m accuracy and 8min pace establishes movement by sample three',(){
  final e=GpsEngine();
  e.process(sample(28,77,0,accuracy:15,speed:2.08));
  var movingAt=-1;
  for(var i=1;i<=10;i++){
   final lat=28+i*(2.08/111195);
   final r=e.process(sample(lat,77,i,accuracy:15,speed:2.08));
   if(r.moving&&movingAt<0)movingAt=i;
   expect(r.suggestSlowSampling,isFalse,reason:'slowdown at sample $i');
  }
  expect(movingAt,3);
  expect(e.isMoving,isTrue);
 });
}
