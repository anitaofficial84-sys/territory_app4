import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;
import 'package:flutter/foundation.dart' show defaultTargetPlatform;
import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:geolocator/geolocator.dart';
import 'package:latlong2/latlong.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'activity_model.dart';
import 'gps_smoother.dart';
import 'gps_engine.dart';
import 'hex_grid.dart';
import 'home_screen.dart';
import 'progression.dart';
import 'activity_history_screen.dart';
import 'territory_engine.dart';

const _cellsKey='territory_hex_cells', _captureHistoryKey='territory_capture_history', _activitiesKey='territory_activities_v2', _coinsKey='territory_coins', _xpKey='territory_king_xp', _carryKey='territory_coin_carry_m';
void main(){WidgetsFlutterBinding.ensureInitialized();runApp(const TerritoryApp());}
class TerritoryApp extends StatelessWidget{const TerritoryApp({super.key});@override Widget build(BuildContext c)=>MaterialApp(title:'TERRITORY',debugShowCheckedModeBanner:false,theme:ThemeData(useMaterial3:true,colorScheme:ColorScheme.fromSeed(seedColor:const Color(0xFF12A150)),scaffoldBackgroundColor:const Color(0xFFF4F5F7)),home:const RootShell());}
ThemeData _dark()=>ThemeData(brightness:Brightness.dark,scaffoldBackgroundColor:const Color(0xFF090D12),colorScheme:const ColorScheme.dark(primary:Color(0xFFB8F36B),secondary:Color(0xFF72D6C5),surface:Color(0xFF121922)),useMaterial3:true);
class RootShell extends StatefulWidget{const RootShell({super.key});@override State<RootShell> createState()=>_RootShellState();}
class _RootShellState extends State<RootShell>{int _tab=0;final _tracker=GlobalKey<TrackerScreenState>();int _homeVersion=0;
 void _record(){setState(()=>_tab=1);WidgetsBinding.instance.addPostFrameCallback((_)=>_tracker.currentState?.startRecording());}
 void _select(int i){if(i==2){_record();return;}setState((){_tab=i;if(i==0)_homeVersion++;});}
 void _openActivity(Activity a)=>Navigator.of(context).push(MaterialPageRoute(builder:(_)=>ActivityDetailScreen(activity:a)));
 void _openActivityHistory(List<Activity> activities)=>Navigator.of(context).push(MaterialPageRoute(builder:(_)=>ActivityHistoryScreen(activities:activities,onOpen:_openActivity)));
 @override Widget build(BuildContext c)=>Scaffold(body:IndexedStack(index:_tab,children:[HomeScreen(key:ValueKey(_homeVersion),onRecord:_record,onOpenMap:()=>setState(()=>_tab=1),onOpenActivity:_openActivity,onOpenHistory:_openActivityHistory),Theme(data:_dark(),child:TrackerScreen(key:_tracker)),const SizedBox.shrink(),const _Soon('Groups',Icons.groups),ProfileScreen()]),bottomNavigationBar:NavigationBar(selectedIndex:_tab,onDestinationSelected:_select,destinations:const[NavigationDestination(icon:Icon(Icons.home_outlined),selectedIcon:Icon(Icons.home),label:'Home'),NavigationDestination(icon:Icon(Icons.hexagon_outlined),selectedIcon:Icon(Icons.hexagon),label:'Territory'),NavigationDestination(icon:Icon(Icons.radio_button_checked),label:'Record'),NavigationDestination(icon:Icon(Icons.groups_outlined),selectedIcon:Icon(Icons.groups),label:'Groups'),NavigationDestination(icon:Icon(Icons.person_outline),selectedIcon:Icon(Icons.person),label:'You')]));}
class _Soon extends StatelessWidget{const _Soon(this.title,this.icon);final String title;final IconData icon;@override Widget build(BuildContext c)=>Scaffold(body:Center(child:Column(mainAxisSize:MainAxisSize.min,children:[Icon(icon,size:56,color:Colors.grey),const SizedBox(height:12),Text(title,style:const TextStyle(fontSize:20,fontWeight:FontWeight.w800)),const Text('Coming soon',style:TextStyle(color:Colors.grey))])));}

class TrackerScreen extends StatefulWidget{const TrackerScreen({super.key});@override State<TrackerScreen> createState()=>TrackerScreenState();}
class TrackerScreenState extends State<TrackerScreen>{final MapController _map=MapController();StreamSubscription<Position>? _gps;final _route=<ActivityPoint>[];final _territory=TerritoryEngine();final List<TerritoryCaptureRecord> _captureHistory=<TerritoryCaptureRecord>[];final _smoother=GpsSmoother(processNoiseMps: 1.8);
  final _gpsEngine = GpsEngine(config: const GpsEngineConfig(maxAccuracyM: 15, minimumMovementM: 1.5));List<Polygon> _polys=[];LatLng _center=const LatLng(28.4595,77.0266);bool _recording=false,_paused=false,_autoPaused=false,_mapReady=false,_loading=true;bool _resumeGap=false;String _status='Getting location…';double _distanceKm=0,_lastAccuracy=0,_carryM=0,_elevationGain=0,_lastAltitude=0,_maxSpeed=0;int _xp=0;DateTime? _started;int _movingSeconds=0,_rejected=0,_newCells=0;
 @override void initState(){super.initState();_load();_locate();}
 Future<void> _load()async{final p=await SharedPreferences.getInstance();if(!mounted)return;setState((){_territory.claimedCells.addAll(p.getStringList(_cellsKey)??[]);final rawHistory=p.getString(_captureHistoryKey);if(rawHistory!=null){try{final decoded=jsonDecode(rawHistory);if(decoded is List){_captureHistory.addAll(decoded.map(TerritoryCaptureRecord.fromJson).whereType<TerritoryCaptureRecord>());}}catch(_){_captureHistory.clear();}}_carryM=p.getDouble(_carryKey)??0;_xp=p.getInt(_xpKey)??0;_polys=_buildPolys();_loading=false;});}
 Future<void> _locate()async{if(!await Geolocator.isLocationServiceEnabled()){_set('Location is off');return;}var q=await Geolocator.checkPermission();if(q==LocationPermission.denied)q=await Geolocator.requestPermission();if(q==LocationPermission.deniedForever){_set('Location blocked');await Geolocator.openAppSettings();return;}if(q==LocationPermission.denied){_set('Location permission required');return;}try{final p=await Geolocator.getCurrentPosition(locationSettings:const LocationSettings(accuracy:LocationAccuracy.high));if(!mounted)return;setState((){_center=LatLng(p.latitude,p.longitude);_lastAccuracy=p.accuracy;_status='Ready';});_move(_center,16);}catch(_){_set('Could not get GPS fix');}}
 Future<void> startRecording()async{if(!_recording){final q=await Geolocator.checkPermission();if(q!=LocationPermission.always&&q!=LocationPermission.whileInUse){await _locate();return;}setState((){_recording=true;_paused=false;_autoPaused=false;_started=DateTime.now();_route.clear();_distanceKm=0;_movingSeconds=0;_elevationGain=0;_lastAltitude=0;_maxSpeed=0;_newCells=0;_rejected=0;_territory.resetCandidate();_resumeGap=false;_smoother.reset();_gpsEngine.reset();_status='Recording activity';});_subscribe();}}
 void _subscribe(){final LocationSettings s=defaultTargetPlatform==TargetPlatform.android?AndroidSettings(accuracy:LocationAccuracy.best,distanceFilter:1,intervalDuration:const Duration(seconds:1),foregroundNotificationConfig:const ForegroundNotificationConfig(notificationTitle:'TERRITORY',notificationText:'Recording your activity',notificationChannelName:'Activity recording',enableWakeLock:true,setOngoing:true)):const LocationSettings(accuracy:LocationAccuracy.best,distanceFilter:1);_gps=Geolocator.getPositionStream(locationSettings:s).listen(_onPosition,onError:(_)=>_set('GPS stream interrupted'));}
 void _set(String s){if(mounted)setState(()=>_status=s);}
 Future<void> pauseRecording({bool automatic=false})async{if(!_recording||_paused)return;if(automatic){if(mounted)setState((){_paused=true;_autoPaused=true;_status='Auto-paused • standing still';});return;}await _gps?.cancel();_gps=null;if(mounted)setState((){_paused=true;_autoPaused=false;_status='Paused';});}
 void resumeRecording(){if(!_recording||!_paused)return;_gpsEngine.breakSegment();_territory.resetCandidate();setState((){_paused=false;_autoPaused=false;_resumeGap=true;_smoother.reset();_status='Recording activity';});_subscribe();}
 Future<void> finishRecording()async{if(!_recording)return;await _gps?.cancel();_gps=null;final a=_buildActivity();if(a!=null)await _saveActivity(a);await _saveCells();await _saveProgress();if(mounted){final p=await SharedPreferences.getInstance();setState((){_recording=false;_paused=false;_autoPaused=false;_xp=p.getInt(_xpKey)??_xp;_status='Activity saved';});}if(a!=null&&mounted){ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content:Text('Activity saved to your phone')));}}
 Activity? _buildActivity(){if(_route.length<2)return null;return Activity(id:DateTime.now().microsecondsSinceEpoch.toString(),sport:'Run',started:_started??DateTime.now(),ended:DateTime.now(),distanceKm:_distanceKm,elapsedSeconds:DateTime.now().difference(_started??DateTime.now()).inSeconds,movingSeconds:_movingSeconds,elevationGainM:_elevationGain,maxSpeedKmh:_maxSpeed,newCells:_newCells,points:List.unmodifiable(_route));}
  void _onPosition(Position p) {
    if (!mounted || !_recording) return;
    final timestamp = p.timestamp ?? DateTime.now();
    final rawPoint = LatLng(p.latitude, p.longitude);
    if (mounted) setState(() => _lastAccuracy = p.accuracy);
    final result = _gpsEngine.process(GpsSample(
      position: rawPoint, timestamp: timestamp, accuracyM: p.accuracy, speedMps: p.speed,
    ));
    if (result.decision == GpsSampleDecision.rejectedInvalid ||
        result.decision == GpsSampleDecision.rejectedSpeed) {
      setState(() => _rejected++);
      return;
    }
    if (result.decision == GpsSampleDecision.ignoredSignalGap) {
      _territory.resetCandidate();
      _smoother.reset();
      setState(() { _rejected++; _resumeGap = true; });
      return;
    }
    if (result.autoPaused) {
      _territory.resetCandidate();
      _smoother.reset();
      if (!_paused) unawaited(pauseRecording(automatic: true));
      return;
    }
    final smoothed = _smoother.update(p.latitude, p.longitude, p.accuracy, timestamp);
    final point = LatLng(smoothed.$1, smoothed.$2);
    if (_paused && _autoPaused) {
      setState(() {
        _paused = false; _autoPaused = false; _resumeGap = true;
        _status = 'Recording activity';
      });
    }
    if (_route.isEmpty || _resumeGap) {
      _resumeGap = false;
      _lastAltitude = p.altitude.isFinite ? p.altitude : 0;
      _route.add(ActivityPoint(lat: point.latitude, lng: point.longitude,
        time: timestamp, accuracy: p.accuracy, altitude: p.altitude));
      setState(() {
        _center = point; _lastAccuracy = p.accuracy;
        _status = 'Recording • ${_route.length} GPS points';
      });
      _move(point, null);
      return;
    }
    final meters = result.distanceM;
    _movingSeconds = result.movingSeconds;
    _distanceKm = _gpsEngine.distanceM / 1000;
    _maxSpeed = math.max(_maxSpeed, _gpsEngine.maxSpeedMps * 3.6);
    if (meters <= 0) {
      setState(() {
        _lastAccuracy = p.accuracy;
        _status = 'Recording • ${_route.length} GPS points';
      });
      return;
    }
    _carryM += meters;
    final earned = _carryM ~/ 100;
    _carryM -= earned * 100;
    if (earned > 0) unawaited(_saveProgress());
    if (p.altitude.isFinite && _lastAltitude != 0 && p.accuracy <= 15) {
      final elevationDelta = p.altitude - _lastAltitude;
      if (elevationDelta > 3) _elevationGain += elevationDelta;
    }
    if (p.altitude.isFinite) _lastAltitude = p.altitude;
    _route.add(ActivityPoint(lat: point.latitude, lng: point.longitude,
      time: timestamp, accuracy: p.accuracy, altitude: p.altitude));
    final capture = _territory.capture(point);
    if (capture.newlyClaimed) {
      _newCells++;
      _captureHistory.add(TerritoryCaptureRecord(cellKey:capture.cellKey,capturedAt:timestamp.toUtc()));
      _polys = _buildPolys();
      unawaited(_saveCells());
      unawaited(_saveCaptureHistory());
    }
    setState(() {
      _center = point; _lastAccuracy = p.accuracy;
      _status = 'Recording • ${_route.length} GPS points';
    });
    _move(point, null);
  }
Future<void> _saveProgress()async{final p=await SharedPreferences.getInstance();await p.setInt(_coinsKey,(p.getInt(_coinsKey)??0)+0);await p.setDouble(_carryKey,_carryM);}
 Future<void> _saveCells()async{final p=await SharedPreferences.getInstance();await p.setStringList(_cellsKey,_territory.claimedCells.toList());}
 Future<void> _saveCaptureHistory()async{final p=await SharedPreferences.getInstance();await p.setString(_captureHistoryKey,jsonEncode(_captureHistory.map((event)=>event.toJson()).toList()));}
 Future<void> _saveActivity(Activity a)async{final p=await SharedPreferences.getInstance();final list=decodeActivities(p.getString(_activitiesKey));list.add(a);await p.setString(_activitiesKey,encodeActivities(list));final old=p.getInt(_coinsKey)??0;final earned=(a.distanceKm*100).floor();await p.setInt(_coinsKey,old+earned);final newXp=(p.getInt(_xpKey)??0)+earned+a.movingSeconds~/60+a.newCells*10;await p.setInt(_xpKey,newXp);if(mounted)setState((){_xp=newXp;});}
 void _move(LatLng p,double? z){if(!_mapReady)return;try{_map.move(p,z??_map.camera.zoom);}catch(_){}}
 List<Polygon> _buildPolys()=>_territory.claimedCells.map((k){final pts=HexGrid.boundary(k);return pts==null?null:Polygon(points:pts,color:const Color(0x557ED957),borderColor:const Color(0xFFB8F36B),borderStrokeWidth:1);}).whereType<Polygon>().toList();
 List<Polygon> _buildNearbyPolys(){
  final currentKey=HexGrid.keyFor(_center);
  final keys=<String>{currentKey,...HexGrid.neighbors(currentKey)};
  return keys.where((key)=>!_territory.claimedCells.contains(key)).map((key){
   final current=key==currentKey;
   final points=HexGrid.boundary(key);
   if(points==null)return null;
   return Polygon(points:points,color:current?const Color(0x227ED957):Colors.transparent,
    borderColor:current?const Color(0xFFB8F36B):const Color(0x66FFFFFF),
    borderStrokeWidth:current?1.8:0.8);
  }).whereType<Polygon>().toList(growable:false);
 }
 @override void dispose(){_gps?.cancel();super.dispose();}
 @override Widget build(BuildContext c){
  return Scaffold(
    body:SafeArea(
      child:Stack(
        children:[
          FlutterMap(
            mapController:_map,
            options:MapOptions(initialCenter:_center,initialZoom:15,onMapReady:()=>_mapReady=true),
            children:[
              TileLayer(urlTemplate:'https://tile.openstreetmap.org/{z}/{x}/{y}.png',userAgentPackageName:'com.territory.app'),
              PolygonLayer(polygons:[..._polys,..._buildNearbyPolys()]),
              if(_route.length>1) PolylineLayer(polylines:[Polyline(points:_route.map((e)=>e.latLng).toList(),strokeWidth:5,color:const Color(0xFFB8F36B))]),
              MarkerLayer(markers:[Marker(point:_center,width:20,height:20,child:Container(decoration:BoxDecoration(color:const Color(0xFFB8F36B),shape:BoxShape.circle,border:Border.all(color:Colors.white,width:3))))]),
              RichAttributionWidget(attributions:[TextSourceAttribution('© OpenStreetMap contributors')]),
            ],
          ),
          Positioned(left:16,right:16,top:14,child:_top()),
          Positioned(left:16,right:16,bottom:16,child:_bottom()),
          if(_loading) const Center(child:CircularProgressIndicator()),
        ],
      ),
    ),
  );
}

 Widget _top(){final xp=_xp;return Container(padding:const EdgeInsets.all(16),decoration:BoxDecoration(color:const Color(0xEE0B1118),borderRadius:BorderRadius.circular(20)),child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[const Text('TERRITORY',style:TextStyle(letterSpacing:3,fontWeight:FontWeight.w900,color:Color(0xFFB8F36B))),const SizedBox(height:12),Row(children:[_s('TERRITORY','${_territory.claimedCells.length} cells'),const SizedBox(width:18),_s('DISTANCE','${_distanceKm.toStringAsFixed(2)} km'),const Spacer(),_s('XP','$xp') ]),const SizedBox(height:6),Align(alignment:Alignment.centerLeft,child:Text('CONTROLLED AREA • ${_territory.areaHectares.toStringAsFixed(2)} ha',style:const TextStyle(fontSize:11,color:Colors.white70,fontWeight:FontWeight.w700,letterSpacing:.4))),const SizedBox(height:8),LinearProgressIndicator(value:(_distanceKm*10)%1,minHeight:6)]));}
 Widget _s(String a,String b)=>Column(crossAxisAlignment:CrossAxisAlignment.start,children:[Text(a,style:const TextStyle(fontSize:9,color:Colors.white54,letterSpacing:1.1)),const SizedBox(height:3),Text(b,style:const TextStyle(fontSize:15,fontWeight:FontWeight.w800))]);
 String _gpsAccuracyLabel(){if(_lastAccuracy<=0)return 'GPS signal waiting';final value='±${_lastAccuracy.toStringAsFixed(0)}m';return _lastAccuracy<=15?'GPS $value':'GPS Signal Weak • $value';}
 String _pace(){if(_distanceKm<=0||_movingSeconds<=0)return '--:--';final m=_movingSeconds/60/_distanceKm;return '${m.floor()}:${((m-m.floor())*60).round().toString().padLeft(2,'0')}';}
 Widget _bottom()=>Container(padding:const EdgeInsets.all(14),decoration:BoxDecoration(color:const Color(0xF20B1118),borderRadius:BorderRadius.circular(22)),child:Column(children:[Row(children:[Icon(_recording?Icons.radio_button_checked:Icons.gps_fixed,color:_recording?Colors.redAccent:const Color(0xFFB8F36B)),const SizedBox(width:8),Expanded(child:Text(_status,overflow:TextOverflow.ellipsis)),Text('${_lastAccuracy.toStringAsFixed(0)}m',style:const TextStyle(color:Colors.white54))]),const SizedBox(height:10),if(_recording)Row(children:[Expanded(child:FilledButton.icon(onPressed:_paused?resumeRecording:pauseRecording,icon:Icon(_paused?Icons.play_arrow:Icons.pause),label:Text(_paused?'RESUME':'PAUSE'),style:FilledButton.styleFrom(backgroundColor:const Color(0xFFFF8A00),foregroundColor:Colors.white))),const SizedBox(width:8),Expanded(child:FilledButton.icon(onPressed:finishRecording,icon:const Icon(Icons.stop),label:const Text('FINISH'),style:FilledButton.styleFrom(backgroundColor:const Color(0xFFB84242),foregroundColor:Colors.white)))] ) else FilledButton.icon(onPressed:startRecording,icon:const Icon(Icons.play_arrow),label:const Text('START RUN'),style:FilledButton.styleFrom(backgroundColor:const Color(0xFFB8F36B),foregroundColor:const Color(0xFF10160C))),const SizedBox(height:5),Text('${_gpsAccuracyLabel()} • route saved locally • ${_route.length} points',style:const TextStyle(color:Colors.white38,fontSize:10))]));
}

class ActivityDetailScreen extends StatelessWidget{const ActivityDetailScreen({super.key,required this.activity});final Activity activity;String _dur(int s)=>'${(s~/3600).toString().padLeft(2,'0')}:${((s%3600)~/60).toString().padLeft(2,'0')}:${(s%60).toString().padLeft(2,'0')}';String _pace(){final m=activity.avgPaceMinPerKm;if(m<=0)return'--:--';return'${m.floor()}:${((m-m.floor())*60).round().toString().padLeft(2,'0')}';}
 @override Widget build(BuildContext c)=>Theme(data:_dark(),child:Scaffold(appBar:AppBar(title:Text('${activity.sport} • ${activity.distanceKm.toStringAsFixed(2)} km')),body:ListView(padding:const EdgeInsets.all(16),children:[Container(height:260,decoration:BoxDecoration(color:const Color(0xFF121922),borderRadius:BorderRadius.circular(20)),child:activity.points.length<2?const Center(child:Text('No route')):FlutterMap(options:MapOptions(initialCenter:activity.points[activity.points.length~/2].latLng,initialZoom:15,interactionOptions:const InteractionOptions(flags:InteractiveFlag.all)),children:[TileLayer(urlTemplate:'https://tile.openstreetmap.org/{z}/{x}/{y}.png',userAgentPackageName:'com.territory.app'),PolylineLayer(polylines:[Polyline(points:activity.points.map((p)=>p.latLng).toList(),strokeWidth:5,color:const Color(0xFFB8F36B))])])),const SizedBox(height:12),_grid([_m('Distance','${activity.distanceKm.toStringAsFixed(2)} km'),_m('Pace','${_pace()}/km'),_m('Moving time',_dur(activity.movingSeconds)),_m('Elapsed',_dur(activity.elapsedSeconds)),_m('Avg speed','${activity.avgSpeedKmh.toStringAsFixed(1)} km/h'),_m('Max speed','${activity.maxSpeedKmh.toStringAsFixed(1)} km/h'),_m('Elevation','${activity.elevationGainM.round()} m'),_m('Territory','+${activity.newCells} cells')]),const SizedBox(height:12),Card(child:ListTile(title:const Text('Route points'),trailing:Text('${activity.points.length}')))])));
 Widget _grid(List<Widget> x)=>GridView.count(crossAxisCount:2,shrinkWrap:true,physics:const NeverScrollableScrollPhysics(),childAspectRatio:2.5,children:x);Widget _m(String a,String b)=>Card(color:const Color(0xFF121922),child:Padding(padding:const EdgeInsets.all(12),child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[Text(a,style:const TextStyle(color:Colors.white54,fontSize:11)),Text(b,style:const TextStyle(color:Colors.white,fontSize:17,fontWeight:FontWeight.w800))])));
}

class ProfileScreen extends StatefulWidget{const ProfileScreen({super.key});@override State<ProfileScreen> createState()=>_ProfileScreenState();}
class _ProfileScreenState extends State<ProfileScreen>{List<Activity> a=[];int cells=0;@override void initState(){super.initState();_load();}Future<void>_load()async{final p=await SharedPreferences.getInstance();if(!mounted)return;setState((){a=decodeActivities(p.getString(_activitiesKey));cells=(p.getStringList(_cellsKey)??[]).length;});}double get km=>a.fold(0,(s,x)=>s+x.distanceKm);@override Widget build(BuildContext c)=>Scaffold(appBar:AppBar(title:const Text('You')),body:RefreshIndicator(onRefresh:_load,child:ListView(padding:const EdgeInsets.all(16),children:[const CircleAvatar(radius:34,child:Icon(Icons.person,size:36)),const SizedBox(height:12),const Center(child:Text('Territory Runner',style:TextStyle(fontSize:22,fontWeight:FontWeight.w900))),const SizedBox(height:18),Card(child:Padding(padding:const EdgeInsets.all(16),child:Row(children:[_v('Activities','${a.length}'),_v('Distance','${km.toStringAsFixed(1)} km'),_v('Territory','$cells')]))) ])));Widget _v(String a,String b)=>Expanded(child:Column(children:[Text(b,style:const TextStyle(fontSize:19,fontWeight:FontWeight.w900)),Text(a,style:const TextStyle(color:Colors.grey))]));}
