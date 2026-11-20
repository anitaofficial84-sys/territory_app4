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
import 'progression_rewards.dart';
import 'activity_history_screen.dart';
import 'territory_engine.dart';

const _cellsKey='territory_hex_cells', _captureHistoryKey='territory_capture_history', _activitiesKey='territory_activities_v2', _coinsKey='territory_coins', _xpKey='territory_king_xp', _carryKey='territory_coin_carry_m', _milestonesKey='territory_milestones_claimed';
void main(){WidgetsFlutterBinding.ensureInitialized();runApp(const TerritoryApp());}
class TerritoryApp extends StatelessWidget{const TerritoryApp({super.key});@override Widget build(BuildContext c)=>MaterialApp(title:'TERRITORY',debugShowCheckedModeBanner:false,theme:ThemeData(useMaterial3:true,colorScheme:ColorScheme.fromSeed(seedColor:const Color(0xFF12A150)),scaffoldBackgroundColor:const Color(0xFFF4F5F7)),home:const RootShell());}
ThemeData _dark()=>ThemeData(brightness:Brightness.dark,scaffoldBackgroundColor:const Color(0xFF090D12),colorScheme:const ColorScheme.dark(primary:Color(0xFFB8F36B),secondary:Color(0xFF72D6C5),surface:Color(0xFF121922)),useMaterial3:true);
class RootShell extends StatefulWidget{const RootShell({super.key});@override State<RootShell> createState()=>_RootShellState();}
class _RootShellState extends State<RootShell>{
  int _tab=0;
  final _tracker=GlobalKey<TrackerScreenState>();
  int _homeVersion=0;
  TrackerView _trackerView=TrackerView.territory;

  void _record(){
    setState((){_trackerView=TrackerView.record;_tab=1;});
    WidgetsBinding.instance.addPostFrameCallback((_)=>_tracker.currentState?.startRecording());
  }

  void _select(int i){
    if(i==1||i==2){
      setState((){_trackerView=i==2?TrackerView.record:TrackerView.territory;_tab=1;});
      return;
    }
    setState((){_tab=i;if(i==0)_homeVersion++;});
  }

  void _openActivity(Activity a)=>Navigator.of(context).push(MaterialPageRoute(builder:(_)=>ActivityDetailScreen(activity:a)));
  void _openActivityHistory(List<Activity> activities)=>Navigator.of(context).push(MaterialPageRoute(builder:(_)=>ActivityHistoryScreen(activities:activities,onOpen:_openActivity)));

  @override Widget build(BuildContext c){
    final selectedNav=_tab==1?(_trackerView==TrackerView.record?2:1):_tab;
    return Scaffold(
      body:IndexedStack(index:_tab,children:[
        HomeScreen(key:ValueKey(_homeVersion),onRecord:_record,onOpenMap:()=>setState((){_trackerView=TrackerView.territory;_tab=1;}),onOpenActivity:_openActivity,onOpenHistory:_openActivityHistory),
        Theme(data:_dark(),child:TrackerScreen(key:_tracker,view:_trackerView)),
        const SizedBox.shrink(),const _Soon('Groups',Icons.groups),ProfileScreen()
      ]),
      bottomNavigationBar:NavigationBar(selectedIndex:selectedNav,onDestinationSelected:_select,destinations:const[
        NavigationDestination(icon:Icon(Icons.home_outlined),selectedIcon:Icon(Icons.home),label:'Home'),
        NavigationDestination(icon:Icon(Icons.hexagon_outlined),selectedIcon:Icon(Icons.hexagon),label:'Territory'),
        NavigationDestination(icon:Icon(Icons.radio_button_checked),label:'Record'),
        NavigationDestination(icon:Icon(Icons.groups_outlined),selectedIcon:Icon(Icons.groups),label:'Groups'),
        NavigationDestination(icon:Icon(Icons.person_outline),selectedIcon:Icon(Icons.person),label:'You')
      ])
    );
  }
}

class _Soon extends StatelessWidget{const _Soon(this.title,this.icon);final String title;final IconData icon;@override Widget build(BuildContext c)=>Scaffold(body:Center(child:Column(mainAxisSize:MainAxisSize.min,children:[Icon(icon,size:56,color:Colors.grey),const SizedBox(height:12),Text(title,style:const TextStyle(fontSize:20,fontWeight:FontWeight.w800)),const Text('Coming soon',style:TextStyle(color:Colors.grey))])));}

enum TrackerView { territory, record }

class TrackerScreen extends StatefulWidget {
  const TrackerScreen({super.key, required this.view});

  final TrackerView view;

  @override
  State<TrackerScreen> createState() => TrackerScreenState();
}

class TrackerScreenState extends State<TrackerScreen> {
  final MapController _map = MapController();
  StreamSubscription<Position>? _gps;
  final _route = <ActivityPoint>[];
  final _territory = TerritoryEngine();
  final List<TerritoryCaptureRecord> _captureHistory = <TerritoryCaptureRecord>[];
  final _smoother = GpsSmoother(processNoiseMps: 1.8);
  final _gpsEngine = GpsEngine(
    config: const GpsEngineConfig(maxAccuracyM: 15, minimumMovementM: 1.5),
  );

  List<Polygon> _polys = [];
  LatLng _center = const LatLng(28.4595, 77.0266);
  bool _recording = false;
  bool _paused = false;
  bool _autoPaused = false;
  bool _mapReady = false;
  bool _loading = true;
  bool _resumeGap = false;
  String _status = 'Getting location…';
  double _distanceKm = 0;
  double _lastAccuracy = 0;
  double _carryM = 0;
  double _elevationGain = 0;
  double _lastAltitude = 0;
  double _maxSpeed = 0;
  int _xp = 0;
  int _coins = 0;
  final Set<int> _awardedMilestones = <int>{};
  DateTime? _started;
  int _movingSeconds = 0;
  int _rejected = 0;
  int _newCells = 0;
  String? _selectedCellKey;

  @override
  void initState() {
    super.initState();
    _load();
    _locate();
  }

  Future<void> _load() async {
    final prefs = await SharedPreferences.getInstance();
    if (!mounted) return;
    setState(() {
      _territory.claimedCells.addAll(prefs.getStringList(_cellsKey) ?? []);
      final rawHistory = prefs.getString(_captureHistoryKey);
      if (rawHistory != null) {
        try {
          final decoded = jsonDecode(rawHistory);
          if (decoded is List) {
            _captureHistory.addAll(
              decoded.map(TerritoryCaptureRecord.fromJson).whereType<TerritoryCaptureRecord>(),
            );
          }
        } catch (_) {
          _captureHistory.clear();
        }
      }
      _carryM = prefs.getDouble(_carryKey) ?? 0;
      _xp = prefs.getInt(_xpKey) ?? 0;
      _coins = prefs.getInt(_coinsKey) ?? 0;
      _awardedMilestones
        ..clear()
        ..addAll((prefs.getStringList(_milestonesKey) ?? const <String>[])
            .map(int.tryParse)
            .whereType<int>());
      _polys = _buildPolys();
      _loading = false;
    });
  }

  Future<void> _locate() async {
    if (!await Geolocator.isLocationServiceEnabled()) {
      _set('Location is off');
      return;
    }
    var permission = await Geolocator.checkPermission();
    if (permission == LocationPermission.denied) {
      permission = await Geolocator.requestPermission();
    }
    if (permission == LocationPermission.deniedForever) {
      _set('Location blocked');
      await Geolocator.openAppSettings();
      return;
    }
    if (permission == LocationPermission.denied) {
      _set('Location permission required');
      return;
    }
    try {
      final position = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(accuracy: LocationAccuracy.high),
      );
      if (!mounted) return;
      setState(() {
        _center = LatLng(position.latitude, position.longitude);
        _lastAccuracy = position.accuracy;
        _status = 'Ready';
      });
      _move(_center, 16);
    } catch (_) {
      _set('Could not get GPS fix');
    }
  }

  Future<void> startRecording() async {
    if (_recording) return;
    final permission = await Geolocator.checkPermission();
    if (permission != LocationPermission.always &&
        permission != LocationPermission.whileInUse) {
      await _locate();
      return;
    }
    setState(() {
      _recording = true;
      _paused = false;
      _autoPaused = false;
      _started = DateTime.now();
      _route.clear();
      _distanceKm = 0;
      _movingSeconds = 0;
      _elevationGain = 0;
      _lastAltitude = 0;
      _maxSpeed = 0;
      _newCells = 0;
      _rejected = 0;
      _territory.resetCandidate();
      _resumeGap = false;
      _smoother.reset();
      _gpsEngine.reset();
      _status = 'Recording activity';
    });
    _subscribe();
  }

  void _subscribe() {
    final LocationSettings settings = defaultTargetPlatform == TargetPlatform.android
        ? AndroidSettings(
            accuracy: LocationAccuracy.best,
            distanceFilter: 1,
            intervalDuration: const Duration(seconds: 1),
            foregroundNotificationConfig: const ForegroundNotificationConfig(
              notificationTitle: 'TERRITORY',
              notificationText: 'Recording your activity',
              notificationChannelName: 'Activity recording',
              enableWakeLock: true,
              setOngoing: true,
            ),
          )
        : const LocationSettings(accuracy: LocationAccuracy.best, distanceFilter: 1);
    _gps = Geolocator.getPositionStream(locationSettings: settings)
        .listen(_onPosition, onError: (_) => _set('GPS stream interrupted'));
  }

  void _set(String status) {
    if (mounted) setState(() => _status = status);
  }

  Future<void> pauseRecording({bool automatic = false}) async {
    if (!_recording || _paused) return;
    if (automatic) {
      if (mounted) {
        setState(() {
          _paused = true;
          _autoPaused = true;
          _status = 'Auto-paused • standing still';
        });
      }
      return;
    }
    await _gps?.cancel();
    _gps = null;
    if (mounted) {
      setState(() {
        _paused = true;
        _autoPaused = false;
        _status = 'Paused';
      });
    }
  }

  void resumeRecording() {
    if (!_recording || !_paused) return;
    _gpsEngine.breakSegment();
    _territory.resetCandidate();
    setState(() {
      _paused = false;
      _autoPaused = false;
      _resumeGap = true;
      _smoother.reset();
      _status = 'Recording activity';
    });
    _subscribe();
  }

  Future<void> finishRecording() async {
    if (!_recording) return;
    await _gps?.cancel();
    _gps = null;
    final activity = _buildActivity();
    if (activity != null) await _saveActivity(activity);
    await _saveCells();
    await _saveProgress();
    if (mounted) {
      final prefs = await SharedPreferences.getInstance();
      setState(() {
        _recording = false;
        _paused = false;
        _autoPaused = false;
        _xp = prefs.getInt(_xpKey) ?? _xp;
        _status = 'Activity saved';
      });
    }
    if (activity != null && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Activity saved to your phone')),
      );
    }
  }

  Activity? _buildActivity() {
    if (_route.length < 2) return null;
    return Activity(
      id: DateTime.now().microsecondsSinceEpoch.toString(),
      sport: 'Run',
      started: _started ?? DateTime.now(),
      ended: DateTime.now(),
      distanceKm: _distanceKm,
      elapsedSeconds: DateTime.now().difference(_started ?? DateTime.now()).inSeconds,
      movingSeconds: _movingSeconds,
      elevationGainM: _elevationGain,
      maxSpeedKmh: _maxSpeed,
      newCells: _newCells,
      points: List.unmodifiable(_route),
    );
  }

  void _onPosition(Position position) {
    if (!mounted || !_recording) return;
    final timestamp = position.timestamp ?? DateTime.now();
    final rawPoint = LatLng(position.latitude, position.longitude);
    setState(() => _lastAccuracy = position.accuracy);
    final result = _gpsEngine.process(GpsSample(
      position: rawPoint,
      timestamp: timestamp,
      accuracyM: position.accuracy,
      speedMps: position.speed,
    ));
    if (result.decision == GpsSampleDecision.rejectedInvalid ||
        result.decision == GpsSampleDecision.rejectedSpeed) {
      setState(() => _rejected++);
      return;
    }
    if (result.decision == GpsSampleDecision.ignoredSignalGap) {
      _territory.resetCandidate();
      _smoother.reset();
      setState(() {
        _rejected++;
        _resumeGap = true;
      });
      return;
    }
    if (result.autoPaused) {
      _territory.resetCandidate();
      _smoother.reset();
      if (!_paused) unawaited(pauseRecording(automatic: true));
      return;
    }
    final smoothed = _smoother.update(
      position.latitude,
      position.longitude,
      position.accuracy,
      timestamp,
    );
    final point = LatLng(smoothed.$1, smoothed.$2);
    if (_paused && _autoPaused) {
      setState(() {
        _paused = false;
        _autoPaused = false;
        _resumeGap = true;
        _status = 'Recording activity';
      });
    }
    if (_route.isEmpty || _resumeGap) {
      _resumeGap = false;
      _lastAltitude = position.altitude.isFinite ? position.altitude : 0;
      _route.add(ActivityPoint(
        lat: point.latitude,
        lng: point.longitude,
        time: timestamp,
        accuracy: position.accuracy,
        altitude: position.altitude,
      ));
      setState(() {
        _center = point;
        _lastAccuracy = position.accuracy;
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
        _lastAccuracy = position.accuracy;
        _status = 'Recording • ${_route.length} GPS points';
      });
      return;
    }
    _carryM += meters;
    final earned = _carryM ~/ 100;
    _carryM -= earned * 100;
    if (earned > 0) unawaited(_saveProgress());
    if (position.altitude.isFinite && _lastAltitude != 0 && position.accuracy <= 15) {
      final elevationDelta = position.altitude - _lastAltitude;
      if (elevationDelta > 3) _elevationGain += elevationDelta;
    }
    if (position.altitude.isFinite) _lastAltitude = position.altitude;
    _route.add(ActivityPoint(
      lat: point.latitude,
      lng: point.longitude,
      time: timestamp,
      accuracy: position.accuracy,
      altitude: position.altitude,
    ));
    final capture = _territory.captureAt(point, timestamp);
    if (capture.newlyClaimed) {
      _newCells++;
      _captureHistory.add(TerritoryCaptureRecord(
        cellKey: capture.cellKey,
        capturedAt: timestamp.toUtc(),
      ));
      _polys = _buildPolys();
      unawaited(_saveCells());
      unawaited(_saveCaptureHistory());
      unawaited(_saveProgress(coinsDelta: capture.coinsEarned, xpDelta: capture.xpEarned));
    }
    setState(() {
      _center = point;
      _lastAccuracy = position.accuracy;
      _status = 'Recording • ${_route.length} GPS points';
    });
    _move(point, null);
  }

  Future<void> _saveProgress({int coinsDelta = 0, int xpDelta = 0}) async {
    final prefs = await SharedPreferences.getInstance();
    final oldXp = prefs.getInt(_xpKey) ?? _xp;
    final newXp = oldXp + xpDelta;
    final levelReward = ProgressionRewards.levelUpReward(oldXp, newXp);
    final milestoneRewards = ProgressionRewards.newlyReachedMilestones(
      _territory.claimedCells.length,
      _awardedMilestones,
    );
    final milestoneCoins = milestoneRewards.fold<int>(
      0,
      (total, reward) => total + reward.coins,
    );
    _awardedMilestones.addAll(
      milestoneRewards.map((reward) => reward.threshold),
    );
    final totalCoinsDelta =
        coinsDelta + (levelReward?.coins ?? 0) + milestoneCoins;
    final newCoins = (prefs.getInt(_coinsKey) ?? _coins) + totalCoinsDelta;

    await prefs.setInt(_coinsKey, newCoins);
    await prefs.setInt(_xpKey, newXp);
    await prefs.setStringList(
      _milestonesKey,
      _awardedMilestones.map((value) => value.toString()).toList(),
    );
    await prefs.setDouble(_carryKey, _carryM);

    if (mounted) {
      setState(() {
        _coins = newCoins;
        _xp = newXp;
      });
      final messages = <String>[];
      if (levelReward != null) {
        messages.add(
          'KINGDOM LEVEL ' +
              levelReward.newLevel.toString() +
              '! +' +
              levelReward.coins.toString() +
              ' coins',
        );
      }
      for (final reward in milestoneRewards) {
        messages.add(
          reward.threshold.toString() +
              ' CELLS MILESTONE! +' +
              reward.coins.toString() +
              ' coins',
        );
      }
      if (messages.isNotEmpty) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(messages.join(' • '))),
        );
      }
    }
  }

  Future<void> _saveCells() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setStringList(_cellsKey, _territory.claimedCells.toList());
  }

  Future<void> _saveCaptureHistory() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      _captureHistoryKey,
      jsonEncode(_captureHistory.map((event) => event.toJson()).toList()),
    );
  }

  Future<void> _saveActivity(Activity activity) async {
    final prefs = await SharedPreferences.getInstance();
    final activities = decodeActivities(prefs.getString(_activitiesKey));
    activities.add(activity);
    await prefs.setString(_activitiesKey, encodeActivities(activities));
    final earned = (activity.distanceKm * 100).floor();
    await _saveProgress(
      coinsDelta: earned,
      xpDelta: earned + activity.movingSeconds ~/ 60,
    );
  }

  void _move(LatLng point, double? zoom) {
    if (!_mapReady) return;
    try {
      _map.move(point, zoom ?? _map.camera.zoom);
    } catch (_) {}
  }

  List<Polygon> _buildPolys() => _territory.claimedCells.map((key) {
        final points = HexGrid.boundary(key);
        return points == null
            ? null
            : Polygon(
                points: points,
                color: const Color(0x557ED957),
                borderColor: const Color(0xFFB8F36B),
                borderStrokeWidth: 1,
              );
      }).whereType<Polygon>().toList();

  List<Polygon> _buildNearbyPolys() {
    final currentKey = HexGrid.keyFor(_center);
    final keys = <String>{currentKey, ...HexGrid.neighbors(currentKey)};
    return keys.where((key) => !_territory.claimedCells.contains(key)).map((key) {
      final current = key == currentKey;
      final points = HexGrid.boundary(key);
      if (points == null) return null;
      return Polygon(
        points: points,
        color: current ? const Color(0x227ED957) : Colors.transparent,
        borderColor: current ? const Color(0xFFB8F36B) : const Color(0x66FFFFFF),
        borderStrokeWidth: current ? 1.8 : 0.8,
      );
    }).whereType<Polygon>().toList(growable: false);
  }

  String _gpsAccuracyLabel() {
    if (_lastAccuracy <= 0) return 'GPS signal waiting';
    final value = '±${_lastAccuracy.toStringAsFixed(0)} m';
    return _lastAccuracy <= 15 ? 'GPS $value' : 'Weak GPS • $value';
  }

  Color get _gpsColor => _lastAccuracy <= 0
      ? Colors.white54
      : _lastAccuracy <= 15
          ? const Color(0xFF9BE36D)
          : const Color(0xFFFFB45C);

  String _captureDate(DateTime date) {
    final local = date.toLocal();
    final day = local.day.toString().padLeft(2, '0');
    final month = local.month.toString().padLeft(2, '0');
    final hour = local.hour.toString().padLeft(2, '0');
    final minute = local.minute.toString().padLeft(2, '0');
    return '$day/$month/${local.year} • $hour:$minute';
  }

  @override
  void dispose() {
    _gps?.cancel();
    super.dispose();
  }

  Widget _cellDetailsCard(String key) {
    final center = HexGrid.center(key);
    final owned = _territory.claimedCells.contains(key);
    final neighbors = HexGrid.neighbors(key);
    final ownedNeighbors = neighbors.where(_territory.claimedCells.contains).length;
    final capture = _captureHistory.where((event) => event.cellKey == key).toList();
    final lastCaptured = capture.isEmpty ? null : capture.last.capturedAt;
    final area = owned ? _territory.cellAreaSquareMeters(key) / 10000 : 0.0;
    return Container(
      padding: const EdgeInsets.all(15),
      decoration: BoxDecoration(
        color: const Color(0xFF121922),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: owned ? const Color(0x667ED957) : Colors.white12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.hexagon_outlined, color: Color(0xFFB8F36B), size: 19),
              const SizedBox(width: 8),
              const Expanded(child: Text('CELL DETAILS', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w900, letterSpacing: 1.1))),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
                decoration: BoxDecoration(
                  color: owned ? const Color(0xFF26351F) : const Color(0xFF252B33),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Text(owned ? 'OWNED' : 'UNCLAIMED', style: TextStyle(color: owned ? const Color(0xFFB8F36B) : Colors.white70, fontSize: 9, fontWeight: FontWeight.w900)),
              ),
            ],
          ),
          const SizedBox(height: 13),
          SelectableText(key, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w900, letterSpacing: 0.5)),
          const SizedBox(height: 10),
          Row(children: [
            Expanded(child: _detailValue('CENTER LAT', center?.latitude.toStringAsFixed(6) ?? 'Unavailable')),
            Expanded(child: _detailValue('CENTER LNG', center?.longitude.toStringAsFixed(6) ?? 'Unavailable')),
          ]),
          const SizedBox(height: 12),
          Row(children: [
            Expanded(child: _detailValue('CELL AREA', owned ? '${area.toStringAsFixed(3)} ha' : 'Not owned')),
            Expanded(child: _detailValue('OWNED NEIGHBOURS', '$ownedNeighbors / 6')),
          ]),
          if (lastCaptured != null) ...[
            const SizedBox(height: 12),
            _detailValue('CAPTURED', _captureDate(lastCaptured)),
          ],
          const SizedBox(height: 13),
          const Text('NEIGHBOUR CELLS', style: TextStyle(color: Colors.white54, fontSize: 9, fontWeight: FontWeight.w900, letterSpacing: 1)),
          const SizedBox(height: 8),
          Wrap(
            spacing: 7,
            runSpacing: 7,
            children: [
              for (final neighbour in neighbors)
                InkWell(
                  borderRadius: BorderRadius.circular(20),
                  onTap: () => setState(() => _selectedCellKey = neighbour),
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
                    decoration: BoxDecoration(
                      color: _territory.claimedCells.contains(neighbour) ? const Color(0xFF26351F) : const Color(0xFF202832),
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(color: _territory.claimedCells.contains(neighbour) ? const Color(0x667ED957) : Colors.white12),
                    ),
                    child: Text(neighbour, style: TextStyle(fontSize: 10, color: _territory.claimedCells.contains(neighbour) ? const Color(0xFFB8F36B) : Colors.white70, fontWeight: FontWeight.w700)),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 9),
          Text('Area is an estimate based on the hex grid and latitude.', style: TextStyle(color: Colors.white38, fontSize: 10)),
        ],
      ),
    );
  }

  Widget _detailValue(String label, String value) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: const TextStyle(color: Colors.white38, fontSize: 9, fontWeight: FontWeight.w800, letterSpacing: 0.6)),
          const SizedBox(height: 4),
          Text(value, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700), maxLines: 2, overflow: TextOverflow.ellipsis),
        ],
      );

  String _formatMovingTime(int seconds) {
    final hours = seconds ~/ 3600;
    final minutes = (seconds % 3600) ~/ 60;
    final remainder = seconds % 60;
    return hours > 0
        ? '${hours.toString().padLeft(2, '0')}:${minutes.toString().padLeft(2, '0')}:${remainder.toString().padLeft(2, '0')}'
        : '${minutes.toString().padLeft(2, '0')}:${remainder.toString().padLeft(2, '0')}';
  }

  String _currentPace() {
    if (_distanceKm <= 0 || _movingSeconds <= 0) return '--:--';
    final totalSeconds = (_movingSeconds / _distanceKm).round();
    return '${(totalSeconds ~/ 60).toString()}:${(totalSeconds % 60).toString().padLeft(2, '0')}';
  }

  @override
  Widget build(BuildContext context) {
    final recentCaptures = _captureHistory.reversed.take(5).toList();
    final isRecord = widget.view == TrackerView.record;
    return Scaffold(
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 18, 16, 28),
          children: [
            Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        isRecord ? 'RECORD' : 'TERRITORY',
                        style: const TextStyle(
                          color: Color(0xFFB8F36B),
                          fontSize: 12,
                          fontWeight: FontWeight.w900,
                          letterSpacing: 2.4,
                        ),
                      ),
                      const SizedBox(height: 5),
                      Text(
                        isRecord ? 'Track your activity.' : 'Your ground. Your progress.',
                        style: TextStyle(fontSize: 21, fontWeight: FontWeight.w800),
                      ),
                    ],
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 8),
                  decoration: BoxDecoration(
                    color: const Color(0xFF17221B),
                    borderRadius: BorderRadius.circular(30),
                    border: Border.all(color: _gpsColor),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.gps_fixed, size: 15, color: _gpsColor),
                      const SizedBox(width: 6),
                      Text(
                        _lastAccuracy > 0 ? '±${_lastAccuracy.toStringAsFixed(0)}m' : 'GPS…',
                        style: TextStyle(color: _gpsColor, fontSize: 12, fontWeight: FontWeight.w800),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 18),
            if (isRecord)
              GridView.count(
                crossAxisCount: 2,
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                crossAxisSpacing: 10,
                mainAxisSpacing: 10,
                childAspectRatio: 1.75,
                children: [
                  _metricCard(Icons.route, 'DISTANCE', '${_distanceKm.toStringAsFixed(2)} km', 'Current activity'),
                  _metricCard(Icons.timer_outlined, 'MOVING TIME', _formatMovingTime(_movingSeconds), _paused ? 'Paused' : (_recording ? 'Recording' : 'Ready to record')),
                  _metricCard(Icons.speed, 'AVG PACE', _currentPace(), 'Per kilometre'),
                  _metricCard(Icons.terrain, 'ELEVATION', '${_elevationGain.round()} m', 'Elevation gained'),
                ],
              ),
            if (!isRecord)
              GridView.count(
              crossAxisCount: 2,
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              crossAxisSpacing: 10,
              mainAxisSpacing: 10,
              childAspectRatio: 1.75,
              children: [
                _metricCard(Icons.hexagon_outlined, 'CAPTURED CELLS', '${_territory.claimedCells.length}', 'Owned hexagons'),
                _metricCard(Icons.public, 'CONTROLLED AREA', '${_territory.areaHectares.toStringAsFixed(2)} ha', 'Approx. ground area'),
                _metricCard(Icons.route, 'SESSION DISTANCE', '${_distanceKm.toStringAsFixed(2)} km', _recording ? 'Live activity' : 'Current session'),
                _metricCard(Icons.bolt, 'EXPERIENCE', '$_xp XP', 'Territory progress'),
              ],
            ),
            if (!isRecord) ...[
              const SizedBox(height: 10),
              Row(children: [
                Expanded(child: _metricCard(Icons.monetization_on_outlined, 'COINS', '$_coins', 'Kingdom treasury')),
              ]),
              const SizedBox(height: 10),
              _buildKingdomProgress(),
            ],
            const SizedBox(height: 22),
            _sectionTitle(isRecord ? 'LIVE ROUTE' : 'LIVE TERRITORY MAP', isRecord ? 'GPS route in progress' : 'Real map + nearby hexagons'),
            const SizedBox(height: 10),
            ClipRRect(
              borderRadius: BorderRadius.circular(22),
              child: SizedBox(
                height: isRecord ? 360 : 330,
                child: Stack(
                  children: [
                    FlutterMap(
                      mapController: _map,
                      options: MapOptions(
                        initialCenter: _center,
                        initialZoom: 15,
                        onMapReady: () {
                          _mapReady = true;
                          _move(_center, 16);
                        },
                      ),
                      children: [
                        TileLayer(
                          urlTemplate: 'https://services.arcgisonline.com/ArcGIS/rest/services/World_Street_Map/MapServer/tile/{z}/{y}/{x}',
                          userAgentPackageName: 'com.territory.app',
                        ),
                        if (!isRecord) PolygonLayer(polygons: [..._polys, ..._buildNearbyPolys()]),
                        if (isRecord && _route.length > 1)
                          PolylineLayer(
                            polylines: [
                              Polyline(
                                points: _route.map((point) => point.latLng).toList(),
                                strokeWidth: 4,
                                color: const Color(0xFFB8F36B),
                              ),
                            ],
                          ),
                        MarkerLayer(
                          markers: [
                            Marker(
                              point: _center,
                              width: 20,
                              height: 20,
                              child: Container(
                                decoration: BoxDecoration(
                                  color: const Color(0xFFB8F36B),
                                  shape: BoxShape.circle,
                                  border: Border.all(color: Colors.white, width: 3),
                                ),
                              ),
                            ),
                          ],
                        ),
                        RichAttributionWidget(
                          attributions: [TextSourceAttribution('Sources: Esri, DeLorme, HERE, USGS, Intermap, iPC, NRCAN, Esri Japan, METI, Esri China (Hong Kong), Esri (Thailand), MapmyIndia, TomTom')],
                        ),
                      ],
                    ),
                    if (!isRecord) Positioned(
                      left: 12,
                      top: 12,
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
                        decoration: BoxDecoration(
                          color: const Color(0xE610171F),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Text(
                          'CELL  ${HexGrid.keyFor(_center)}',
                          style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w800),
                        ),
                      ),
                    ),
                    Positioned(
                      right: 12,
                      bottom: 12,
                      child: FloatingActionButton.small(
                        heroTag: 'territory_recenter',
                        onPressed: () => _move(_center, 16),
                        backgroundColor: const Color(0xFF17221B),
                        foregroundColor: const Color(0xFFB8F36B),
                        child: const Icon(Icons.my_location),
                      ),
                    ),
                    if (_loading)
                      const Center(child: CircularProgressIndicator()),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 10),
            if (!isRecord) Row(
              children: [
                Icon(Icons.circle, size: 9, color: const Color(0xFFB8F36B)),
                const SizedBox(width: 5),
                const Text('Current cell', style: TextStyle(fontSize: 11, color: Colors.white70)),
                const SizedBox(width: 14),
                Icon(Icons.hexagon_outlined, size: 13, color: Colors.white54),
                const SizedBox(width: 5),
                const Text('Nearby cells', style: TextStyle(fontSize: 11, color: Colors.white70)),
                const Spacer(),
                Text(_gpsAccuracyLabel(), style: TextStyle(fontSize: 11, color: _gpsColor)),
              ],
            ),
            const SizedBox(height: 16),
            if (!isRecord) _cellDetailsCard(_selectedCellKey ?? HexGrid.keyFor(_center)),
            const SizedBox(height: 16),
            if (_recording)
              Row(
                children: [
                  Expanded(
                    child: FilledButton.icon(
                      onPressed: _paused ? resumeRecording : pauseRecording,
                      icon: Icon(_paused ? Icons.play_arrow : Icons.pause),
                      label: Text(_paused ? 'RESUME' : 'PAUSE'),
                      style: FilledButton.styleFrom(
                        backgroundColor: const Color(0xFFFF9A3D),
                        foregroundColor: const Color(0xFF17120C),
                        padding: const EdgeInsets.symmetric(vertical: 14),
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: FilledButton.icon(
                      onPressed: finishRecording,
                      icon: const Icon(Icons.stop),
                      label: const Text('FINISH'),
                      style: FilledButton.styleFrom(
                        backgroundColor: const Color(0xFFB84A4A),
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(vertical: 14),
                      ),
                    ),
                  ),
                ],
              )
            else if (isRecord)
              SizedBox(
                width: double.infinity,
                child: FilledButton.icon(
                  onPressed: startRecording,
                  icon: const Icon(Icons.play_arrow),
                  label: const Text('START ACTIVITY'),
                  style: FilledButton.styleFrom(
                    backgroundColor: const Color(0xFFB8F36B),
                    foregroundColor: const Color(0xFF10160C),
                    padding: const EdgeInsets.symmetric(vertical: 15),
                  ),
                ),
              ),
            if (!isRecord)
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: const Color(0xFF121922),
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: Colors.white10),
                ),
                child: const Row(
                  children: [
                    Icon(Icons.radio_button_checked, color: Color(0xFFB8F36B), size: 19),
                    SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        'Recording is kept on the Record tab. Territory stays focused on your map and kingdom progress.',
                        style: TextStyle(color: Colors.white70, fontSize: 11, height: 1.4),
                      ),
                    ),
                  ],
                ),
              ),
            const SizedBox(height: 8),
            Text(
              _status,
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 11, color: Colors.white54),
            ),
            if (!isRecord) ...[
            const SizedBox(height: 24),
            _sectionTitle('CAPTURE HISTORY', '${_captureHistory.length} total captures'),
            const SizedBox(height: 10),
            if (recentCaptures.isEmpty)
              Container(
                padding: const EdgeInsets.all(18),
                decoration: BoxDecoration(
                  color: const Color(0xFF121922),
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: Colors.white10),
                ),
                child: const Row(
                  children: [
                    Icon(Icons.history, color: Colors.white54),
                    SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        'No cells captured yet. Start an activity to claim your first cell.',
                        style: TextStyle(color: Colors.white70, height: 1.4),
                      ),
                    ),
                  ],
                ),
              )
            else
              Container(
                decoration: BoxDecoration(
                  color: const Color(0xFF121922),
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: Colors.white10),
                ),
                child: Column(
                  children: [
                    for (var index = 0; index < recentCaptures.length; index++) ...[
                      ListTile(
                        onTap: () => setState(() => _selectedCellKey = recentCaptures[index].cellKey),
                        dense: true,
                        leading: const CircleAvatar(
                          radius: 17,
                          backgroundColor: Color(0xFF26351F),
                          child: Icon(Icons.hexagon, size: 17, color: Color(0xFFB8F36B)),
                        ),
                        title: Text(
                          'Cell ${recentCaptures[index].cellKey}',
                          style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 13),
                        ),
                        subtitle: Text(
                          _captureDate(recentCaptures[index].capturedAt),
                          style: const TextStyle(color: Colors.white54, fontSize: 11),
                        ),
                        trailing: const Icon(Icons.check_circle, color: Color(0xFF9BE36D), size: 18),
                      ),
                      if (index != recentCaptures.length - 1)
                        const Divider(height: 1, indent: 58, color: Colors.white10),
                    ],
                  ],
                ),
              ),
            const SizedBox(height: 10),
            const Text(
              'Territory ownership and area are stored locally on this device.',
              textAlign: TextAlign.center,
              style: TextStyle(color: Colors.white38, fontSize: 10),
            ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildKingdomProgress() {
    final level = Progression.levelForXp(_xp);
    final currentXp = Progression.currentLevelXp(_xp);
    final nextLevelXp = Progression.xpForNextLevel(_xp);
    final progress = nextLevelXp <= 0 ? 0.0 : (currentXp / nextLevelXp).clamp(0.0, 1.0);
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: const Color(0xFF121922),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: Colors.white10),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          const Icon(Icons.castle_outlined, size: 20, color: Color(0xFFB8F36B)),
          const SizedBox(width: 8),
          Text('KINGDOM LEVEL $level', style: const TextStyle(fontWeight: FontWeight.w900, letterSpacing: 0.8)),
          const Spacer(),
          Text('$_xp XP', style: const TextStyle(color: Colors.white54, fontSize: 11, fontWeight: FontWeight.w700)),
        ]),
        const SizedBox(height: 10),
        ClipRRect(
          borderRadius: BorderRadius.circular(8),
          child: LinearProgressIndicator(
            value: progress,
            minHeight: 8,
            backgroundColor: Colors.white10,
            valueColor: const AlwaysStoppedAnimation<Color>(Color(0xFFB8F36B)),
          ),
        ),
        const SizedBox(height: 7),
        Text('$currentXp / $nextLevelXp XP to next level', style: const TextStyle(color: Colors.white38, fontSize: 10, fontWeight: FontWeight.w600)),
      ]),
    );
  }

  Widget _metricCard(IconData icon, String label, String value, String detail) {
    return Container(
      padding: const EdgeInsets.all(13),
      decoration: BoxDecoration(
        color: const Color(0xFF121922),
        borderRadius: BorderRadius.circular(17),
        border: Border.all(color: Colors.white10),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Row(
            children: [
              Icon(icon, size: 16, color: const Color(0xFFB8F36B)),
              const SizedBox(width: 7),
              Expanded(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: Colors.white54,
                    fontSize: 9,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 0.7,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            value,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w900),
          ),
          const SizedBox(height: 3),
          Text(detail, style: const TextStyle(color: Colors.white38, fontSize: 10)),
        ],
      ),
    );
  }

  Widget _sectionTitle(String title, String subtitle) => Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          Expanded(
            child: Text(
              title,
              style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w900, letterSpacing: 1.1),
            ),
          ),
          Text(subtitle, style: const TextStyle(color: Colors.white54, fontSize: 10)),
        ],
      );
}

class ActivityDetailScreen extends StatelessWidget{const ActivityDetailScreen({super.key,required this.activity});final Activity activity;String _dur(int s)=>'${(s~/3600).toString().padLeft(2,'0')}:${((s%3600)~/60).toString().padLeft(2,'0')}:${(s%60).toString().padLeft(2,'0')}';String _pace(){final m=activity.avgPaceMinPerKm;if(m<=0)return'--:--';return'${m.floor()}:${((m-m.floor())*60).round().toString().padLeft(2,'0')}';}
 @override Widget build(BuildContext c)=>Theme(data:_dark(),child:Scaffold(appBar:AppBar(title:Text('${activity.sport} • ${activity.distanceKm.toStringAsFixed(2)} km')),body:ListView(padding:const EdgeInsets.all(16),children:[Container(height:260,decoration:BoxDecoration(color:const Color(0xFF121922),borderRadius:BorderRadius.circular(20)),child:activity.points.length<2?const Center(child:Text('No route')):FlutterMap(options:MapOptions(initialCenter:activity.points[activity.points.length~/2].latLng,initialZoom:15,interactionOptions:const InteractionOptions(flags:InteractiveFlag.all)),children:[TileLayer(urlTemplate:'https://tile.openstreetmap.org/{z}/{x}/{y}.png',userAgentPackageName:'com.territory.app'),PolylineLayer(polylines:[Polyline(points:activity.points.map((p)=>p.latLng).toList(),strokeWidth:5,color:const Color(0xFFB8F36B))])])),const SizedBox(height:12),_grid([_m('Distance','${activity.distanceKm.toStringAsFixed(2)} km'),_m('Pace','${_pace()}/km'),_m('Moving time',_dur(activity.movingSeconds)),_m('Elapsed',_dur(activity.elapsedSeconds)),_m('Avg speed','${activity.avgSpeedKmh.toStringAsFixed(1)} km/h'),_m('Max speed','${activity.maxSpeedKmh.toStringAsFixed(1)} km/h'),_m('Elevation','${activity.elevationGainM.round()} m'),_m('Territory','+${activity.newCells} cells')]),const SizedBox(height:12),Card(child:ListTile(title:const Text('Route points'),trailing:Text('${activity.points.length}')))])));
 Widget _grid(List<Widget> x)=>GridView.count(crossAxisCount:2,shrinkWrap:true,physics:const NeverScrollableScrollPhysics(),childAspectRatio:2.5,children:x);Widget _m(String a,String b)=>Card(color:const Color(0xFF121922),child:Padding(padding:const EdgeInsets.all(12),child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[Text(a,style:const TextStyle(color:Colors.white54,fontSize:11)),Text(b,style:const TextStyle(color:Colors.white,fontSize:17,fontWeight:FontWeight.w800))])));
}

class ProfileScreen extends StatefulWidget{const ProfileScreen({super.key});@override State<ProfileScreen> createState()=>_ProfileScreenState();}
class _ProfileScreenState extends State<ProfileScreen>{List<Activity> a=[];int cells=0;@override void initState(){super.initState();_load();}Future<void>_load()async{final p=await SharedPreferences.getInstance();if(!mounted)return;setState((){a=decodeActivities(p.getString(_activitiesKey));cells=(p.getStringList(_cellsKey)??[]).length;});}double get km=>a.fold(0,(s,x)=>s+x.distanceKm);@override Widget build(BuildContext c)=>Scaffold(appBar:AppBar(title:const Text('You')),body:RefreshIndicator(onRefresh:_load,child:ListView(padding:const EdgeInsets.all(16),children:[const CircleAvatar(radius:34,child:Icon(Icons.person,size:36)),const SizedBox(height:12),const Center(child:Text('Territory Runner',style:TextStyle(fontSize:22,fontWeight:FontWeight.w900))),const SizedBox(height:18),Card(child:Padding(padding:const EdgeInsets.all(16),child:Row(children:[_v('Activities','${a.length}'),_v('Distance','${km.toStringAsFixed(1)} km'),_v('Territory','$cells')]))) ])));Widget _v(String a,String b)=>Expanded(child:Column(children:[Text(b,style:const TextStyle(fontSize:19,fontWeight:FontWeight.w900)),Text(a,style:const TextStyle(color:Colors.grey))]));}
