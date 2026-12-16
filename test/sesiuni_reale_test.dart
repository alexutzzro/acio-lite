import 'dart:io';

import 'package:fitlingo/services/exercise_counter.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_mlkit_pose_detection/google_mlkit_pose_detection.dart';

// redam sesiuni reale inregistrate pe iphone (punctele brute de la ml kit, cadru cu cadru)
// si verificam ce ar numara versiunea curenta a detectiei

ExerciseCounter replay(String path, ExerciseType type, {void Function(String)? log, void Function(String)? trace}) {
  final lines = File(path).readAsLinesSync().where((l) => !l.startsWith('#')).toList();
  final header = lines.first.split(',');
  final counter = ExerciseCounter(type: type, target: 100);
  var seen = 0;
  var calibrated = false;
  for (final line in lines.skip(1)) {
    // mesajul e intre ghilimele si poate contine virgule, il scoatem
    final clean = line.replaceAll(RegExp(r'"[^"]*"'), '');
    final v = clean.split(',');
    final t = Duration(milliseconds: int.parse(v[0]));
    final landmarks = <PoseLandmarkType, PoseLandmark>{};
    for (final type in PoseLandmarkType.values) {
      final i = header.indexOf('${type.name}_x');
      if (i < 0 || v[i].isEmpty) continue;
      landmarks[type] = PoseLandmark(
        type: type,
        x: double.parse(v[i]),
        y: double.parse(v[i + 1]),
        z: 0,
        likelihood: double.parse(v[i + 2]),
      );
    }
    counter.processPose(landmarks.isEmpty ? null : Pose(landmarks: landmarks), t);
    trace?.call('${(t.inMilliseconds / 1000).toStringAsFixed(2)} ${counter.debugState()}');
    if (!calibrated && counter.phase != CounterPhase.calibrating) {
      calibrated = true;
      log?.call('${(t.inMilliseconds / 1000).toStringAsFixed(1)}s calibrat');
    }
    while (seen < counter.attempts.length) {
      final a = counter.attempts[seen++];
      log?.call('${(t.inMilliseconds / 1000).toStringAsFixed(1)}s ${a.accepted ? 'VALIDA' : 'respinsa: ${a.reason}'}');
    }
  }
  return counter;
}

void main() {
  test('sesiune reala: 3 genoflexiuni reale + ridicat piciorul (fake) + iesit din cadru', () {
    final out = <String>[];
    final c = replay('test/sesiuni_reale/squat_3_reale_apoi_picior_ridicat.csv', ExerciseType.squat, log: out.add);
    // ignore: avoid_print
    print(out.join('\n'));
    expect(c.repCount, 3);
    // fake-urile cu piciorul ridicat sunt respinse, iar iesitul din cadru la final nu se numara
    expect(c.attempts.where((a) => !a.accepted && a.reason == 'corpul a ieșit din cadru'), isEmpty);
  });

  test('sesiune reala: clip cu flotari filmat din diagonala (mixkit 24306), pe repeat', () {
    final out = <String>[];
    final c = replay('test/sesiuni_reale/pushup_clip_mixkit_diagonala.csv', ExerciseType.pushup, log: out.add);
    // ignore: avoid_print
    print(out.join('\n'));
    expect(c.repCount, greaterThanOrEqualTo(10));
  });

  test('sesiune reala: clip cu flotari filmat din fata (mixkit 11544, parc)', () {
    final out = <String>[];
    final c = replay('test/sesiuni_reale/pushup_clip_mixkit_parc.csv', ExerciseType.pushup, log: out.add);
    // ignore: avoid_print
    print(out.join('\n'));
    expect(c.repCount, greaterThanOrEqualTo(5));
  });

  test('sesiune reala: clip din parc filmat pe diagonala, cu telefonul de sus', () {
    final out = <String>[];
    final c = replay('test/sesiuni_reale/pushup_clip_parc_diagonala.csv', ExerciseType.pushup, log: out.add);
    // ignore: avoid_print
    print(out.join('\n'));
    expect(c.repCount, greaterThanOrEqualTo(3));
  });
}
