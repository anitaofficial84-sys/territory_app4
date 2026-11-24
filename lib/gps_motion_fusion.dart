import 'dart:async';
import 'dart:math' as math;
import 'package:sensors_plus/sensors_plus.dart';
class MotionSnapshot {
 final double linearAccelerationMps2; final double rotationRateRadS; final DateTime timestamp;
 const MotionSnapshot({required this.linearAccelerationMps2,required this.rotationRateRadS,required this.timestamp});
 bool get isFresh=>DateTime.now().difference(timestamp)<=const Duration(seconds:2);
 bool get supportsStillness=>isFresh&&linearAccelerationMps2<0.18;
 bool get supportsMovement=>isFresh&&linearAccelerationMps2>=0.35;
}
class GpsMotionFusion {
 StreamSubscription<UserAccelerometerEvent>? _accel; StreamSubscription<GyroscopeEvent>? _gyro;
 double _accelMps2=0,_rotationRadS=0; DateTime _updatedAt=DateTime.fromMillisecondsSinceEpoch(0);
 MotionSnapshot get snapshot=>MotionSnapshot(linearAccelerationMps2:_accelMps2,rotationRateRadS:_rotationRadS,timestamp:_updatedAt);
 Future<void> start() async{await stop();_accel=userAccelerometerEventStream(samplingPeriod:SensorInterval.normalInterval).listen((e){_accelMps2=math.sqrt(e.x*e.x+e.y*e.y+e.z*e.z);_updatedAt=e.timestamp;},onError:(_){});
 _gyro=gyroscopeEventStream(samplingPeriod:SensorInterval.normalInterval).listen((e){_rotationRadS=math.sqrt(e.x*e.x+e.y*e.y+e.z*e.z);_updatedAt=e.timestamp;},onError:(_){});
 }
 Future<void> stop() async{await _accel?.cancel();await _gyro?.cancel();_accel=null;_gyro=null;}
}
