import 'dart:math' as math;
import 'package:latlong2/latlong.dart';
class GpsPathGuard {
 LatLng? _last; DateTime? _lastTime;
 void reset(){_last=null;_lastTime=null;}
 bool accept({required LatLng point,required double accuracyM,required double speedMps,required DateTime timestamp}){
  if(!accuracyM.isFinite||accuracyM>30)return false;
  if(_last==null||_lastTime==null){_last=point;_lastTime=timestamp;return true;}
  final meters=const Distance().as(LengthUnit.Meter,_last!,point);
  final seconds=timestamp.difference(_lastTime!).inMilliseconds/1000.0;
  if(seconds<=0)return false;
  final implied=meters/seconds;final allowed=math.max(12.5,speedMps.isFinite&&speedMps>=0?speedMps+8:20);
  if(implied>allowed&&meters>math.max(20,accuracyM*1.5))return false;
  _last=point;_lastTime=timestamp;return true;
 }
}
