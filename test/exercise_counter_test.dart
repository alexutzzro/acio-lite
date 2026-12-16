import 'dart:math' as math;

import 'package:fitlingo/services/exercise_counter.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_mlkit_pose_detection/google_mlkit_pose_detection.dart';

// simulam scheletul de la ml kit si vedem ce numara cel nou vs cel vechi

const _fps = 15;
const _dt = Duration(microseconds: 1000000 ~/ _fps);

class _Sim {
  _Sim(ExerciseType type) : counter = ExerciseCounter(type: type, target: 100);

  final ExerciseCounter counter;
  Duration t = Duration.zero;
  final _rng = math.Random(7);

  // [frame] primeste progresul 0..1 si intoarce o postura.
  void run(double seconds, Pose? Function(double p) frame) {
    final n = (seconds * _fps).round();
    for (var i = 0; i < n; i++) {
      counter.processPose(frame(n == 1 ? 1 : i / (n - 1)), t);
      t += _dt;
    }
  }

  double noise(double amp) => (_rng.nextDouble() * 2 - 1) * amp;

  void dump() {
    // ignore: avoid_print
    print('  -> valide=${counter.repCount} respinse=${counter.attempts.where((a) => !a.accepted).map((a) => a.reason).toList()} baseline=${counter.baseline.repCount} faza=${counter.phase.name} mesaj="${counter.feedback}"');
  }
}

PoseLandmark _lm(PoseLandmarkType t, double x, double y, [double lik = 0.95]) =>
    PoseLandmark(type: t, x: x, y: y, z: 0, likelihood: lik);

double _lerp(double a, double b, double p) => a + (b - a) * p;

// persoana mai departe / mai aproape de telefon (k < 1 = mai mica in cadru)
Pose _zoom(Pose pose, double k) => Pose(
      landmarks: pose.landmarks.map((t, l) =>
          MapEntry(t, PoseLandmark(type: t, x: 360 + (l.x - 360) * k, y: 640 + (l.y - 640) * k, z: 0, likelihood: l.likelihood))),
    );

// curba unei repetari: 0 -> 1 -> 0 (coboara si urca).
double _down(double p) => math.sin(p * math.pi);


const _shin = 420.0, _thigh = 420.0, _torso = 500.0;

// genoflexiune. [knee] = unghiul genunchiului (180 = drept). [lateral] = vazut din profil.
Pose _squatPose(
  _Sim sim, {
  required double knee,
  bool lateral = true,
  double lean = 10,
  double hipGlitch = 0,
  double footLift = 0,
  double legLikelihood = 0.95,
  double wristWave = 0,
}) {
  final s = (180 - knee) / 2 * math.pi / 180;
  const ankleX = 500.0, ankleY = 1200.0;
  final kneeX = ankleX + _shin * math.sin(s), kneeY = ankleY - _shin * math.cos(s);
  final hipX = kneeX - _thigh * math.sin(s), hipY = kneeY - _thigh * math.cos(s) + hipGlitch;
  final l = (lean + (180 - knee) * 0.25) * math.pi / 180;
  final shX = hipX + _torso * math.sin(l), shY = hipY - hipGlitch - _torso * math.cos(l);
  final half = lateral ? 8.0 : 150.0;
  final n = sim.noise;
  final m = <PoseLandmarkType, PoseLandmark>{};
  void both(PoseLandmarkType lt, PoseLandmarkType rt, double x, double y, [double lik = 0.95, double extraY = 0]) {
    m[lt] = _lm(lt, x - half + n(2), y + n(2) - extraY, lik);
    m[rt] = _lm(rt, x + half + n(2), y + n(2), lik);
  }

  both(PoseLandmarkType.leftShoulder, PoseLandmarkType.rightShoulder, shX, shY);
  both(PoseLandmarkType.leftHip, PoseLandmarkType.rightHip, hipX, hipY);
  both(PoseLandmarkType.leftKnee, PoseLandmarkType.rightKnee, kneeX, kneeY - footLift * 0.5, legLikelihood);
  both(PoseLandmarkType.leftAnkle, PoseLandmarkType.rightAnkle, ankleX, ankleY, legLikelihood, footLift);
  both(PoseLandmarkType.leftWrist, PoseLandmarkType.rightWrist, shX + 60, shY + 450 - wristWave);
  both(PoseLandmarkType.leftElbow, PoseLandmarkType.rightElbow, shX + 30, shY + 250 - wristWave / 2);
  return Pose(landmarks: m);
}

// sta pe un scaun: coapsa orizontala, gamba verticala, misca bratele.
Pose _sittingPose(_Sim sim, double wave) {
  final n = sim.noise;
  const ankleX = 500.0, ankleY = 1200.0;
  const kneeX = ankleX, kneeY = ankleY - _shin;
  const hipX = kneeX - _thigh, hipY = kneeY;
  const shX = hipX, shY = hipY - _torso;
  final m = <PoseLandmarkType, PoseLandmark>{};
  void both(PoseLandmarkType lt, PoseLandmarkType rt, double x, double y) {
    m[lt] = _lm(lt, x + n(25), y + n(25), 0.8);
    m[rt] = _lm(rt, x + n(25), y + n(25), 0.8);
  }

  both(PoseLandmarkType.leftShoulder, PoseLandmarkType.rightShoulder, shX, shY);
  both(PoseLandmarkType.leftHip, PoseLandmarkType.rightHip, hipX, hipY);
  both(PoseLandmarkType.leftKnee, PoseLandmarkType.rightKnee, kneeX, kneeY);
  both(PoseLandmarkType.leftAnkle, PoseLandmarkType.rightAnkle, ankleX, ankleY);
  both(PoseLandmarkType.leftElbow, PoseLandmarkType.rightElbow, shX + 150, shY + 100 - wave);
  both(PoseLandmarkType.leftWrist, PoseLandmarkType.rightWrist, shX + 300, shY + 50 - 2 * wave);
  return Pose(landmarks: m);
}

void _calibrateSquat(_Sim sim, {bool lateral = true}) =>
    sim.run(1.2, (_) => _squatPose(sim, knee: 178, lateral: lateral));

void _squatReps(_Sim sim, int reps, {double bottomKnee = 90, bool lateral = true, double seconds = 2}) {
  for (var i = 0; i < reps; i++) {
    sim.run(seconds, (p) => _squatPose(sim, knee: _lerp(178, bottomKnee, _down(p)), lateral: lateral));
    sim.run(0.6, (_) => _squatPose(sim, knee: 178, lateral: lateral));
  }
}


const _upper = 280.0, _fore = 260.0;
const _wristX = 300.0, _wristY = 990.0, _feetX = 1300.0, _feetY = 960.0;

// flotare vazuta din profil. [h] = cat e umarul deasupra incheieturii.
Pose _pushupPose(
  _Sim sim, {
  required double h,
  double hipFraction = 0.45,
  double? hipY,
  double wristShift = 0,
  double feetY = _feetY,
}) {
  final n = sim.noise;
  final wx = _wristX + wristShift;
  final sx = _wristX, sy = _wristY - h;
  // calculam unde e cotul
  final d = math.sqrt(math.pow(wx - sx, 2) + math.pow(_wristY - sy, 2));
  final a = (_upper * _upper - _fore * _fore + d * d) / (2 * d);
  final hh = math.sqrt(math.max(0, _upper * _upper - a * a));
  final ux = (wx - sx) / d, uy = (_wristY - sy) / d;
  final ex = sx + a * ux - hh * uy, ey = sy + a * uy + hh * ux;
  final ex2 = sx + a * ux + hh * uy, ey2 = sy + a * uy - hh * ux;
  final elbowX = ex >= ex2 ? ex : ex2, elbowY = ex >= ex2 ? ey : ey2;
  final hx = sx + (_feetX - sx) * hipFraction;
  final hy = hipY ?? sy + (feetY - sy) * hipFraction;

  final m = <PoseLandmarkType, PoseLandmark>{};
  void side(PoseLandmarkType t, double x, double y, double lik) => m[t] = _lm(t, x + n(2), y + n(2), lik);
  // stanga se vede, dreapta e ascunsa
  for (final (l, r, x, y) in [
    (PoseLandmarkType.leftShoulder, PoseLandmarkType.rightShoulder, sx, sy),
    (PoseLandmarkType.leftElbow, PoseLandmarkType.rightElbow, elbowX, elbowY),
    (PoseLandmarkType.leftWrist, PoseLandmarkType.rightWrist, wx, _wristY),
    (PoseLandmarkType.leftHip, PoseLandmarkType.rightHip, hx, hy),
    (PoseLandmarkType.leftKnee, PoseLandmarkType.rightKnee, (hx + _feetX) / 2, (hy + feetY) / 2),
    (PoseLandmarkType.leftAnkle, PoseLandmarkType.rightAnkle, _feetX, feetY),
  ]) {
    side(l, x, y, 0.95);
    side(r, x + 10, y + 5, 0.4);
  }
  return Pose(landmarks: m);
}

void _calibratePushup(_Sim sim) => sim.run(1.2, (_) => _pushupPose(sim, h: 530));


void main() {
  group('Genoflexiuni', () {
    test('5 genoflexiuni reale din profil sunt numărate toate', () {
      final sim = _Sim(ExerciseType.squat);
      _calibrateSquat(sim);
      _squatReps(sim, 5);
      sim.dump();
      expect(sim.counter.repCount, 5);
      expect(sim.counter.rejectedCount, 0);
    });

    test('5 genoflexiuni reale din față sunt numărate toate', () {
      final sim = _Sim(ExerciseType.squat);
      _calibrateSquat(sim, lateral: false);
      _squatReps(sim, 5, lateral: false);
      sim.dump();
      expect(sim.counter.repCount, 5);
    });

    test('calibrat aproape de telefon, apoi un pas inapoi -> numara normal', () {
      final sim = _Sim(ExerciseType.squat);
      _calibrateSquat(sim);
      sim.run(1, (p) => _zoom(_squatPose(sim, knee: 178), 1 - 0.3 * p)); // merge inapoi
      for (var i = 0; i < 5; i++) {
        sim.run(2, (p) => _zoom(_squatPose(sim, knee: _lerp(178, 90, _down(p))), 0.7));
        sim.run(0.6, (_) => _zoom(_squatPose(sim, knee: 178), 0.7));
      }
      sim.dump();
      expect(sim.counter.repCount, 5);
    });

    test('calibrarea nu se face cat timp te misti spre / de la telefon', () {
      final sim = _Sim(ExerciseType.squat);
      sim.run(3, (p) => _zoom(_squatPose(sim, knee: 178), 1.3 - 0.6 * p));
      sim.dump();
      expect(sim.counter.phase, CounterPhase.calibrating);
    });

    test('stat pe scaun și mișcat brațele NU numără nimic', () {
      final sim = _Sim(ExerciseType.squat);
      sim.run(20, (p) => _sittingPose(sim, 200 * _down((p * 10) % 1)));
      sim.dump();
      expect(sim.counter.repCount, 0);
      expect(sim.counter.phase, CounterPhase.calibrating);
    });

    test('jumătăți de genoflexiune (doar îndoit ușor genunchii) NU sunt numărate', () {
      final sim = _Sim(ExerciseType.squat);
      _calibrateSquat(sim);
      _squatReps(sim, 5, bottomKnee: 150);
      sim.dump();
      expect(sim.counter.repCount, 0);
    });

    test('ridicat genunchiul pe loc (mers) NU e genoflexiune, dar baseline-ul îl numără', () {
      final sim = _Sim(ExerciseType.squat);
      _calibrateSquat(sim);
      for (var i = 0; i < 5; i++) {
        sim.run(1.5, (p) {
          final d = _down(p);
          return _squatPose(sim, knee: _lerp(178, 80, d), footLift: 300 * d, lean: 10);
        });
        sim.run(0.5, (_) => _squatPose(sim, knee: 178));
      }
      sim.dump();
      expect(sim.counter.repCount, 0);
      expect(sim.counter.baseline.repCount, greaterThan(0));
    });

    test('glitch ML Kit: doar șoldul „sare” în jos, umerii nu -> respins', () {
      final sim = _Sim(ExerciseType.squat);
      _calibrateSquat(sim);
      sim.run(2, (p) => _squatPose(sim, knee: 178, hipGlitch: 350 * _down(p)));
      sim.run(1, (_) => _squatPose(sim, knee: 178));
      sim.dump();
      expect(sim.counter.repCount, 0);
    });

    test('glitch din față: șoldul sare, umerii nu -> respins', () {
      final sim = _Sim(ExerciseType.squat);
      _calibrateSquat(sim, lateral: false);
      sim.run(2, (p) => _squatPose(sim, knee: 178, lateral: false, hipGlitch: 350 * _down(p)));
      sim.run(1, (_) => _squatPose(sim, knee: 178, lateral: false));
      sim.dump();
      expect(sim.counter.repCount, 0);
      expect(sim.counter.rejectedCount, 1);
    });

    test('picioarele nevăzute (sub birou) -> nu se calibrează', () {
      final sim = _Sim(ExerciseType.squat);
      sim.run(5, (p) => _squatPose(sim, knee: _lerp(178, 90, _down(p)), legLikelihood: 0.2));
      sim.dump();
      expect(sim.counter.repCount, 0);
      expect(sim.counter.phase, CounterPhase.calibrating);
    });

    test('o „cădere” de un singur cadru nu e numărată', () {
      final sim = _Sim(ExerciseType.squat);
      _calibrateSquat(sim);
      sim.run(0.2, (_) => _squatPose(sim, knee: 90));
      sim.run(1, (_) => _squatPose(sim, knee: 178));
      sim.dump();
      expect(sim.counter.repCount, 0);
    });

    test('statul jos prea mult (ex. te așezi pe scaun) e respins, apoi nu mai numără', () {
      final sim = _Sim(ExerciseType.squat);
      _calibrateSquat(sim);
      sim.run(1, (p) => _squatPose(sim, knee: _lerp(178, 90, p)));
      sim.run(12, (_) => _squatPose(sim, knee: 90));
      sim.dump();
      expect(sim.counter.repCount, 0);
      expect(sim.counter.rejectedCount, 1);
    });
  });

  group('Flotări', () {
    test('5 flotări reale din profil sunt numărate toate', () {
      final sim = _Sim(ExerciseType.pushup);
      _calibratePushup(sim);
      for (var i = 0; i < 5; i++) {
        sim.run(1.6, (p) => _pushupPose(sim, h: _lerp(530, 250, _down(p))));
        sim.run(0.5, (_) => _pushupPose(sim, h: 530));
      }
      sim.dump();
      expect(sim.counter.repCount, 5);
      expect(sim.counter.rejectedCount, 0);
    });

    test('în picioare / pe scaun, mișcând brațele -> nimic', () {
      final sim = _Sim(ExerciseType.pushup);
      sim.run(15, (p) => _sittingPose(sim, 200 * _down((p * 8) % 1)));
      sim.dump();
      expect(sim.counter.repCount, 0);
    });

    test('doar umerii coboară, șoldurile stau (flotare „din umeri”) -> respinsă', () {
      final sim = _Sim(ExerciseType.pushup);
      _calibratePushup(sim);
      for (var i = 0; i < 3; i++) {
        sim.run(1.6, (p) => _pushupPose(sim, h: _lerp(530, 250, _down(p)), hipY: _wristY - 305));
        sim.run(0.5, (_) => _pushupPose(sim, h: 530));
      }
      sim.dump();
      expect(sim.counter.repCount, 0);
      expect(sim.counter.rejectedCount, 3);
    });

    test('palmele se mișcă (fluturat din brațe) -> respinsă', () {
      final sim = _Sim(ExerciseType.pushup);
      _calibratePushup(sim);
      for (var i = 0; i < 3; i++) {
        sim.run(1.6, (p) => _pushupPose(sim, h: _lerp(530, 250, _down(p)), wristShift: 400 * _down(p)));
        sim.run(0.5, (_) => _pushupPose(sim, h: 530));
      }
      sim.dump();
      expect(sim.counter.repCount, 0);
    });

    test('întins pe jos, doar îndoit brațele în aer -> nimic (baseline-ul le numără)', () {
      final sim = _Sim(ExerciseType.pushup);
      for (var i = 0; i < 5; i++) {
        sim.run(1.5, (p) {
          final bend = _down(p) * 110 * math.pi / 180; // cotul de la 180 grade la ~70 grade
          final m = <PoseLandmarkType, PoseLandmark>{};
          for (final (l, r, x, y) in [
            (PoseLandmarkType.leftShoulder, PoseLandmarkType.rightShoulder, 300.0, 950.0),
            (PoseLandmarkType.leftHip, PoseLandmarkType.rightHip, 750.0, 955.0),
            (PoseLandmarkType.leftKnee, PoseLandmarkType.rightKnee, 1000.0, 958.0),
            (PoseLandmarkType.leftAnkle, PoseLandmarkType.rightAnkle, 1300.0, 960.0),
            (PoseLandmarkType.leftElbow, PoseLandmarkType.rightElbow, 300.0, 670.0),
            (
              PoseLandmarkType.leftWrist,
              PoseLandmarkType.rightWrist,
              300.0 + 260 * math.sin(bend),
              670.0 - 260 * math.cos(bend),
            ),
          ]) {
            m[l] = _lm(l, x + sim.noise(2), y + sim.noise(2));
            m[r] = _lm(r, x + 8 + sim.noise(2), y + sim.noise(2));
          }
          return Pose(landmarks: m);
        });
      }
      sim.dump();
      expect(sim.counter.repCount, 0);
      expect(sim.counter.baseline.repCount, greaterThan(0));
    });

    test('flotări superficiale (doar puțin îndoit coatele) nu sunt numărate', () {
      final sim = _Sim(ExerciseType.pushup);
      _calibratePushup(sim);
      for (var i = 0; i < 4; i++) {
        sim.run(1.4, (p) => _pushupPose(sim, h: _lerp(530, 420, _down(p))));
        sim.run(0.5, (_) => _pushupPose(sim, h: 530));
      }
      sim.dump();
      expect(sim.counter.repCount, 0);
    });
  });
}
