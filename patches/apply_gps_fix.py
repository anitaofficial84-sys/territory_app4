from pathlib import Path
import sys

main_path = Path(sys.argv[1])
pubspec_path = Path(sys.argv[2])
source = main_path.read_text()

field_old = "bool _recording=false,_paused=false,_mapReady=false,_loading=true;"
field_new = field_old + "LatLng? _lastRawFix;DateTime? _lastRawTimestamp;"
if "LatLng? _lastRawFix;" not in source:
    assert field_old in source
    source = source.replace(field_old, field_new, 1)

start_old = "_candidate=null;_candidateHits=0;_smoother.reset();_status='Recording activity';"
start_new = "_candidate=null;_candidateHits=0;_lastRawFix=null;_lastRawTimestamp=null;_smoother.reset();_status='Recording activity';"
if "_lastRawFix=null;" not in source:
    assert start_old in source
    source = source.replace(start_old, start_new, 1)

resume_old = "_paused=false;_lastTimestamp=DateTime.now();_lastMoveAt=DateTime.now();_status='Recording activity';"
resume_new = "_paused=false;_lastTimestamp=DateTime.now();_lastMoveAt=DateTime.now();_lastRawFix=null;_lastRawTimestamp=null;_smoother.reset();_status='Recording activity';"
if "resumeRecording(){" in source and "_lastRawFix=null;" not in source[source.find("resumeRecording(){"):source.find("Future<void> finishRecording")]:
    assert resume_old in source
    source = source.replace(resume_old, resume_new, 1)

old_gate = "final t=p.timestamp??DateTime.now();if(_route.isNotEmpty){final sec=_lastTimestamp==null?0:t.difference(_lastTimestamp!).inMilliseconds/1000;if(sec<=0)return;final raw=LatLng(p.latitude,p.longitude);final rawMeters=const Distance().as(LengthUnit.Meter,_route.last.latLng,raw);if(rawMeters/sec>12){setState(()=>_rejected++);return;}}final sm=_smoother.update(p.latitude,p.longitude,p.accuracy,t);"
new_gate = "final t=p.timestamp??DateTime.now();final raw=LatLng(p.latitude,p.longitude);if(_lastRawTimestamp!=null&&_lastRawFix!=null){final sec=t.difference(_lastRawTimestamp!).inMilliseconds/1000;if(sec<=0){setState(()=>_rejected++);return;}final rawMeters=const Distance().as(LengthUnit.Meter,_lastRawFix!,raw);if(rawMeters/sec>12){setState(()=>_rejected++);return;}}_lastRawFix=raw;_lastRawTimestamp=t;final sm=_smoother.update(p.latitude,p.longitude,p.accuracy,t);"
if "final _lastRawFix" not in source and "_lastRawFix=raw;" not in source:
    assert old_gate in source
    source = source.replace(old_gate, new_gate, 1)

source = source.replace("if(meters/sec>12){setState(()=>_rejected++);return;}", "")
main_path.write_text(source)

pubspec = pubspec_path.read_text()
pubspec_path.write_text(pubspec.replace("version: 0.4.0+9", "version: 0.4.1+10"))
