import 'dart:io';

import 'package:google_mlkit_pose_detection/google_mlkit_pose_detection.dart';

import 'exercise_counter.dart';

// salveaza un fisier csv pentru fiecare sesiune in Documents/logs pe telefon
// il putem lua de pe telefon cu cablul (devicectl) sau din aplicatia Files
class SessionLogger {
  SessionLogger._(this._sink, this.path);

  final IOSink _sink;
  final String path;
  int _loggedAttempts = 0;

  // punctele pe care le salvam (ca sa putem rula sesiunea din nou pe calculator)
  static const joints = [
    PoseLandmarkType.leftShoulder, PoseLandmarkType.rightShoulder,
    PoseLandmarkType.leftElbow, PoseLandmarkType.rightElbow,
    PoseLandmarkType.leftWrist, PoseLandmarkType.rightWrist,
    PoseLandmarkType.leftHip, PoseLandmarkType.rightHip,
    PoseLandmarkType.leftKnee, PoseLandmarkType.rightKnee,
    PoseLandmarkType.leftAnkle, PoseLandmarkType.rightAnkle,
  ];

  // folderul Documents al aplicatiei (pe ios tmp e in acelasi container)
  static String documentsPath() {
    if (Platform.isIOS) return '${Directory.systemTemp.parent.path}/Documents';
    return Directory.systemTemp.path;
  }

  static Directory logsDir() => Directory('${documentsPath()}/logs');

  static Future<SessionLogger?> open(ExerciseType type, int target) async {
    try {
      final dir = logsDir();
      await dir.create(recursive: true);
      final now = DateTime.now();
      String two(int v) => v.toString().padLeft(2, '0');
      final name = '${now.year}-${two(now.month)}-${two(now.day)}_${two(now.hour)}-${two(now.minute)}-${two(now.second)}'
          '_${type.name}.csv';
      final file = File('${dir.path}/$name');
      final sink = file.openWrite();
      sink.writeln('# exercitiu=${type.name} tinta=$target platforma=${Platform.operatingSystem} '
          '${Platform.operatingSystemVersion}');
      final jointCols = joints.map((j) => '${j.name}_x,${j.name}_y,${j.name}_p').join(',');
      sink.writeln('timp_ms,img_w,img_h,${ExerciseCounter.debugHeader},$jointCols');
      return SessionLogger._(sink, file.path);
    } catch (_) {
      return null;
    }
  }

  void frame(Duration t, Pose? pose, int imgW, int imgH, ExerciseCounter counter) {
    final points = joints.map((j) {
      final l = pose?.landmarks[j];
      return l == null ? ',,' : '${l.x.toStringAsFixed(1)},${l.y.toStringAsFixed(1)},${l.likelihood.toStringAsFixed(2)}';
    }).join(',');
    _sink.writeln('${t.inMilliseconds},$imgW,$imgH,${counter.debugState()},$points');

    // fiecare repetare terminata (buna sau respinsa) ca linie separata
    while (_loggedAttempts < counter.attempts.length) {
      final a = counter.attempts[_loggedAttempts++];
      _sink.writeln('# ${t.inMilliseconds} REPETARE ${a.accepted ? 'VALIDA' : 'RESPINSA: ${a.reason}'} | ${a.details}');
    }
  }

  void note(String text) => _sink.writeln('# $text');

  Future<void> close() async {
    try {
      await _sink.flush();
      await _sink.close();
    } catch (_) {}
  }
}
