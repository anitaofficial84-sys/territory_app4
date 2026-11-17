from pathlib import Path
import sys

main_path = Path(sys.argv[1])
pubspec_path = Path(sys.argv[2])
source = main_path.read_text()

field_old = "bool _recording=false,_paused=false,_mapReady=false,_loading=true;"
if "LatLng? _lastRawFix;" not in source:
    assert field_old in source, "GPS state declaration not found"
    source = source.replace(field_old, field_old + "LatLng? _lastRawFix;DateTime? _lastRawTimestamp;", 1)

start_old = "_candidate=null;_candidateHits=0;_smoother.reset();_status='Recording activity';"
if "_lastRawFix=null;" not in source:
    assert start_old in source, "recording reset point not found"
    source = source.replace(start_old, "_candidate=null;_candidateHits=0;_lastRawFix=null;_lastRawTimestamp=null;_smoother.reset();_status='Recording activity';", 1)

resume_old = "_paused=false;_lastTimestamp=DateTime.now();_lastMoveAt=DateTime.now();_status='Recording activity';"
resume_start = source.find("resumeRecording(){")
resume_end = source.find("Future<void> finishRecording", resume_start)
resume_block = source[resume_start:resume_end]
if "_lastRawFix=null;" not in resume_block:
    assert resume_old in resume_block, "resume reset point not found"
    source = source.replace(resume_old, "_paused=false;_lastTimestamp=DateTime.now();_lastMoveAt=DateTime.now();_lastRawFix=null;_lastRawTimestamp=null;_smoother.reset();_status='Recording activity';", 1)

if "_lastRawFix=raw;" not in source:
    start = source.index("final t=p.timestamp??DateTime.now();")
    end = source.index("final sm=_smoother.update(p.latitude,p.longitude,p.accuracy,t);", start)
    end += len("final sm=_smoother.update(p.latitude,p.longitude,p.accuracy,t);")
    replacement = "final t=p.timestamp??DateTime.now();final raw=LatLng(p.latitude,p.longitude);if(_lastRawTimestamp!=null&&_lastRawFix!=null){final sec=t.difference(_lastRawTimestamp!).inMilliseconds/1000;if(sec<=0){setState(()=>_rejected++);return;}final rawMeters=const Distance().as(LengthUnit.Meter,_lastRawFix!,raw);if(rawMeters/sec>12){setState(()=>_rejected++);return;}}_lastRawFix=raw;_lastRawTimestamp=t;final sm=_smoother.update(p.latitude,p.longitude,p.accuracy,t);"
    source = source[:start] + replacement + source[end:]

source = source.replace("if(meters/sec>12){setState(()=>_rejected++);return;}", "")
main_path.write_text(source)

pubspec = pubspec_path.read_text()
pubspec_path.write_text(pubspec.replace("version: 0.4.0+9", "version: 0.4.1+10"))
