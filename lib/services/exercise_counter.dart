import 'dart:math' as math;

import 'package:google_mlkit_pose_detection/google_mlkit_pose_detection.dart';

import 'detection/baseline_counter.dart';
import 'detection/body_sample.dart';
import 'detection/pose_geometry.dart';
import 'detection/pushup_analyzer.dart';
import 'detection/rep_rules.dart';
import 'detection/squat_analyzer.dart';

enum ExerciseType { squat, pushup }

// nota la final
enum SessionGrade { A, B, C, D, E }

// starile
enum CounterPhase {
  // asteptam sa stai in pozitia de start
  calibrating,

  // calibrat, esti sus
  ready,

  // esti in mijlocul unei repetari
  inRep,
}

// o repetare (buna sau respinsa)
class RepAttempt {
  const RepAttempt({
    required this.accepted,
    required this.reason,
    required this.score,
    required this.depthPercent,
    required this.bottomAngle,
    required this.duration,
    this.details = '',
  });

  final bool accepted;

  // valorile masurate, pentru loguri
  final String details;

  // de ce a fost respinsa
  final String? reason;

  // nota formei 0-1
  final double score;

  // cat ai coborat in %
  final int depthPercent;

  // cel mai mic unghi
  final double bottomAngle;
  final Duration duration;
}

// ce strangem in timpul unei repetari
class _RepStats {
  _RepStats(this.start);

  final Duration start;
  int frames = 0;
  int visibleFrames = 0;
  int lateralFrames = 0;
  int angledFrames = 0;
  double minRatio = 1;
  double minJoint = 180;
  double maxPrimaryDrop = 0;
  double maxSecondaryDrop = 0;
  double maxPosture = 0;
  double maxAnchorShift = 0;
  Duration lastVisible = Duration.zero;
}

// numara repetarile si verifica daca sunt reale
// ml kit -> netezire -> analizor -> calibrare -> sus/jos -> verificare
class ExerciseCounter {
  ExerciseCounter({required this.type, required this.target})
      : rules = type == ExerciseType.squat ? RepRules.squat : RepRules.pushup,
        baseline = BaselineCounter(type);

  final ExerciseType type;
  final int target;
  final RepRules rules;

  // numaratorul vechi, doar ca sa comparam
  final BaselineCounter baseline;

  static const _calibrationTime = Duration(milliseconds: 1000);
  static const _calibrationWindow = Duration(seconds: 3);
  static const _calibrationSamples = 4;
  static const _lostInRep = Duration(milliseconds: 1500);
  static const _lostInReady = Duration(seconds: 2);
  static const _eventVisible = Duration(milliseconds: 1600);

  final _smoother = LandmarkSmoother();
  final _squat = SquatAnalyzer();
  final _pushup = PushupAnalyzer();

  CounterPhase phase = CounterPhase.calibrating;
  int repCount = 0;
  final List<RepAttempt> attempts = [];

  // ultimul cadru
  BodySample? lastSample;
  bool bodyVisible = false;

  // pentru calibrare facem media
  Duration? _startPoseSince;
  int _calibCount = 0;
  double _sumHeight = 0, _sumSecondary = 0;
  Map<String, Pt> _sumAnchors = {};
  BodySample? _firstCalib;
  double? _firstScale;

  // marimea corpului netezita (ml kit o estimeaza cu +-20% de la un cadru la altul)
  // in timpul unei repetari o inghetam, oricum nu te muti fata de telefon in 2 secunde
  double? _scale;
  int _startPoseStreak = 0;

  double _refHeight = 1, _refSecondary = 1;
  Map<String, Pt> _refAnchors = {};

  // trebuie sa revii complet sus inainte de urmatoarea
  bool _armed = false;
  Duration? _lastVisible;
  _RepStats? _rep;

  Duration _now = Duration.zero;
  String _liveMessage = 'Pornesc camera...';
  String? _eventMessage;
  Duration _eventUntil = Duration.zero;


  int get rejectedCount => attempts.where((a) => !a.accepted).length;
  RepAttempt? get lastAttempt => attempts.isEmpty ? null : attempts.last;
  bool get isComplete => repCount >= target;

  String get feedback => _eventMessage != null && _now < _eventUntil ? _eventMessage! : _liveMessage;

  // 1 = ca la start
  double? get currentRatio {
    final s = lastSample;
    if (s == null || !s.usable || phase == CounterPhase.calibrating) return null;
    return _ratio(s);
  }

  // inaltimea impartita la marimea corpului din cadrul curent,
  // asa nu conteaza daca te-ai apropiat sau departat de telefon
  double _norm(double pixels, BodySample s) => pixels / (_scale ?? s.scale);
  double _ratio(BodySample s) => _norm(s.height, s) / _refHeight;

  // cat de jos esti fata de cat trebuie (0-1)
  double get depthProgress {
    final r = currentRatio;
    if (r == null) return 0;
    return ((1 - r) / (1 - rules.depthRatio)).clamp(0.0, 1.0);
  }

  double get calibrationProgress {
    if (phase != CounterPhase.calibrating) return 1;
    final since = _startPoseSince;
    if (since == null) return 0;
    return ((_now - since).inMilliseconds / _calibrationTime.inMilliseconds).clamp(0.0, 1.0);
  }

  double get averageScore {
    final ok = attempts.where((a) => a.accepted).toList();
    if (ok.isEmpty) return 0;
    return ok.map((a) => a.score).reduce((a, b) => a + b) / ok.length;
  }

  SessionGrade get sessionGrade {
    final avg = averageScore;
    if (avg >= 0.9) return SessionGrade.A;
    if (avg >= 0.75) return SessionGrade.B;
    if (avg >= 0.6) return SessionGrade.C;
    if (avg >= 0.45) return SessionGrade.D;
    return SessionGrade.E;
  }

  String get gradeLabel => switch (sessionGrade) {
        SessionGrade.A => 'A – Formă excelentă!',
        SessionGrade.B => 'B – Foarte bine!',
        SessionGrade.C => 'C – Bine, continuă!',
        SessionGrade.D => 'D – Se poate mai bine',
        SessionGrade.E => 'E – Atenție la formă',
      };


  // un cadru nou (pose e null daca nu e nimeni)
  void processPose(Pose? pose, Duration time) {
    _now = time;
    if (pose != null) baseline.processPose(pose);

    if (pose == null) {
      _bodyLost('Nu te văd – intră în cadru');
      return;
    }

    final landmarks = _smoother.update(pose, time);
    final sample = type == ExerciseType.squat ? _squat.analyze(landmarks) : _pushup.analyze(landmarks);
    lastSample = sample;

    if (!sample.usable) {
      _bodyLost(sample.problem!);
      return;
    }
    bodyVisible = true;
    _lastVisible = time;
    if (phase != CounterPhase.inRep) {
      final old = _scale;
      _scale = old == null ? sample.scale : old + (sample.scale - old) * 0.3;
    }
    _startPoseStreak = sample.inStartPose ? _startPoseStreak + 1 : 0;

    switch (phase) {
      case CounterPhase.calibrating:
        _calibrate(sample, landmarks);
      case CounterPhase.ready:
        _ready(sample);
      case CounterPhase.inRep:
        _inRep(sample);
    }
  }

  void _bodyLost(String message) {
    bodyVisible = false;
    _liveMessage = message;
    final lastVisible = _lastVisible;
    switch (phase) {
      case CounterPhase.calibrating:
        _resetCalibration();
      case CounterPhase.ready:
        if (lastVisible == null || _now - lastVisible > _lostInReady) _recalibrate();
      case CounterPhase.inRep:
        final rep = _rep!;
        rep.frames++;
        // ai iesit din cadru (ex. te duci la telefon): nu o numaram ca respinsa
        if (_now - rep.lastVisible > _lostInRep) _recalibrate();
    }
  }


  void _resetCalibration() {
    _startPoseSince = null;
    _calibCount = 0;
    _sumHeight = _sumSecondary = 0;
    _sumAnchors = {};
    _firstCalib = null;
    _firstScale = null;
  }

  void _recalibrate() {
    phase = CounterPhase.calibrating;
    _rep = null;
    _pushup.lockedSide = null;
    _smoother.reset();
    _scale = null;
    _resetCalibration();
  }

  void _calibrate(BodySample s, Map<PoseLandmarkType, SmoothLandmark> landmarks) {
    // adunam cadrele in care esti sus; daca faci repetari fara pauza,
    // le adunam din mai multe repetari la rand (in maxim 3 secunde)
    final since = _startPoseSince;
    if (since != null && _now - since > _calibrationWindow) {
      _resetCalibration();
      _pushup.lockedSide = null;
    }
    if (!s.inStartPose) {
      if (_startPoseSince == null) _pushup.lockedSide = null;
      _liveMessage = s.startPoseHint ?? rules.startHint;
      return;
    }

    // trebuie sa stai pe loc in timpul calibrarii (nu sa mergi spre / de la telefon)
    final first = _firstCalib, firstScale = _firstScale, scale = _scale;
    if (_startPoseSince != null && first != null && firstScale != null && scale != null) {
      final shift = _anchorShift(s, first.anchors, firstScale);
      final moved = (scale - firstScale).abs() / firstScale > 0.10 || (shift != null && shift > 0.15);
      if (moved) {
        _resetCalibration();
        _liveMessage = 'Stai pe loc pentru calibrare';
        return;
      }
    }

    if (_startPoseSince == null) {
      _startPoseSince = _now;
      _firstCalib = s;
      _firstScale = _scale;
      // la flotari blocam partea (stanga/dreapta)
      if (type == ExerciseType.pushup) _pushup.lockedSide = _pushup.bestSide(landmarks);
    }
    _calibCount++;
    _sumHeight += _norm(s.height, s);
    _sumSecondary += _norm(s.secondaryHeight, s);
    s.anchors.forEach((k, p) => _sumAnchors[k] = (_sumAnchors[k] ?? const Pt(0, 0)) + p);
    _liveMessage = 'Calibrare... nu te mișca';

    if (_now - _startPoseSince! >= _calibrationTime && _calibCount >= _calibrationSamples) {
      final n = _calibCount.toDouble();
      _refHeight = _sumHeight / n;
      _refSecondary = _sumSecondary / n;
      _refAnchors = _sumAnchors.map((k, p) => MapEntry(k, p.scale(1 / n)));
      phase = CounterPhase.ready;
      _armed = true;
      _showEvent('Calibrat! Poți începe');
    }
  }

  // cand stai sus ajustam putin calibrarea (daca te-ai mutat)
  void _adaptReference(BodySample s) {
    const a = 0.15;
    _refHeight += (_norm(s.height, s) - _refHeight) * a;
    _refSecondary += (_norm(s.secondaryHeight, s) - _refSecondary) * a;
    s.anchors.forEach((k, p) {
      final ref = _refAnchors[k];
      _refAnchors[k] = ref == null ? p : ref + (p - ref).scale(a);
    });
  }


  void _ready(BodySample s) {
    if (s.inStartPose) {
      _adaptReference(s);
      _armed = true;
    }
    if (!_armed) {
      _liveMessage = s.startPoseHint ?? 'Revino complet în poziția de start';
      return;
    }
    // cat timp stai drept nu poate incepe o repetare
    if (!s.inStartPose && _ratio(s) < rules.startRatio) {
      phase = CounterPhase.inRep;
      _rep = _RepStats(_now);
      _inRep(s);
      return;
    }
    _liveMessage = 'Gata! Începe repetarea';
  }

  void _inRep(BodySample s) {
    final rep = _rep!;
    final ratio = _ratio(s);
    final h = _norm(s.height, s), h2 = _norm(s.secondaryHeight, s);

    rep.frames++;
    rep.visibleFrames++;
    rep.lastVisible = _now;
    if (s.lateralView) rep.lateralFrames++;
    if (s.angledView) rep.angledFrames++;
    rep.minRatio = math.min(rep.minRatio, ratio);
    if (s.lateralView) rep.minJoint = math.min(rep.minJoint, s.jointAngle);
    rep.maxPrimaryDrop = math.max(rep.maxPrimaryDrop, _refHeight - h);
    rep.maxSecondaryDrop = math.max(rep.maxSecondaryDrop, _refSecondary - h2);
    rep.maxPosture = math.max(rep.maxPosture, s.postureDeviation);
    final shift = _anchorShift(s, _refAnchors, _scale ?? s.scale);
    if (shift != null) rep.maxAnchorShift = math.max(rep.maxAnchorShift, shift);

    if (_now - rep.start > rules.maxDuration) {
      _reject(rep, 'ai stat prea mult jos / mișcare prea lentă');
      phase = CounterPhase.ready;
      _armed = false;
      return;
    }

    // esti sus daca stai drept (pozitia de start) sau ai revenit aproape de inaltimea de start
    final backUp = _startPoseStreak >= 2 ||
        (ratio >= rules.returnRatio && (!s.lateralView || s.jointAngle >= rules.returnJointAngle));
    if (backUp) {
      _finishRep(rep, s);
      return;
    }
    _liveMessage = rep.minRatio <= rules.depthRatio ? rules.goUpHint : rules.goDownHint;
  }

  void _finishRep(_RepStats rep, BodySample s) {
    phase = CounterPhase.ready;
    _rep = null;
    _armed = s.inStartPose;

    // miscari mici, le ignoram
    if (rep.minRatio > rules.ignoreAboveRatio) return;

    final reason = _validate(rep);
    if (reason != null) {
      _reject(rep, reason);
      return;
    }

    repCount++;
    attempts.add(RepAttempt(
      accepted: true,
      reason: null,
      score: _score(rep),
      depthPercent: ((1 - rep.minRatio) * 100).round(),
      bottomAngle: rep.minJoint,
      duration: _now - rep.start,
      details: _details(rep),
    ));
    _showEvent('Repetare validă ✓  ($repCount/$target)');
  }

  // verificam toate conditiile, intoarce motivul daca pica ceva
  String? _validate(_RepStats rep) {
    final duration = _now - rep.start;
    if (rep.visibleFrames / rep.frames < rules.minVisibleFraction) {
      return 'corpul nu s-a văzut tot timpul';
    }
    if (rep.maxAnchorShift > rules.maxAnchorShift) return rules.anchorReason;
    if (rep.visibleFrames < rules.minSamples || duration < rules.minDuration) {
      return 'mișcare prea rapidă (probabil zgomot de detecție)';
    }
    // pe diagonala miscarea se vede turtita, deci cerem mai putin
    final angled = rep.angledFrames * 2 >= rep.visibleFrames;
    final depthRatio = angled ? (rules.angledDepthRatio ?? rules.depthRatio) : rules.depthRatio;
    final maxJoint = angled ? (rules.angledMaxJointAngle ?? rules.maxJointAngleAtBottom) : rules.maxJointAngleAtBottom;
    if (rep.minRatio > depthRatio) {
      final got = ((1 - rep.minRatio) * 100).round();
      final need = ((1 - depthRatio) * 100).round();
      return 'nu ai coborât suficient ($got% din minim $need%)';
    }
    final mostlyLateral = rep.lateralFrames * 2 >= rep.visibleFrames;
    if (mostlyLateral &&
        rep.minJoint > maxJoint &&
        rep.minRatio > rules.jointOverrideRatio) {
      return rules.jointReason;
    }
    if (rep.maxPrimaryDrop <= 0 || rep.maxSecondaryDrop / rep.maxPrimaryDrop < rules.minSecondaryDrop) {
      return rules.secondaryReason;
    }
    if (rep.maxPosture > rules.maxPostureDeviation) return rules.postureReason;
    return null;
  }

  // nota formei (adancime + postura)
  double _score(_RepStats rep) {
    final extraDepth = (rules.depthRatio - rep.minRatio) / rules.depthRatio; // cat ai trecut de minim
    var score = 0.6 + (extraDepth / 0.25).clamp(0.0, 1.0) * 0.4;
    if (rep.maxPosture > rules.maxPostureDeviation * 0.75) score -= 0.15;
    return score.clamp(0.0, 1.0);
  }

  void _reject(_RepStats rep, String reason) {
    _rep = null;
    attempts.add(RepAttempt(
      accepted: false,
      reason: reason,
      score: 0,
      depthPercent: ((1 - rep.minRatio) * 100).round(),
      bottomAngle: rep.minJoint,
      duration: _now - rep.start,
      details: _details(rep),
    ));
    _showEvent('Respinsă: $reason');
  }

  String _details(_RepStats rep) {
    String f(double v) => v.toStringAsFixed(2);
    final sec = rep.maxPrimaryDrop <= 0 ? 0.0 : rep.maxSecondaryDrop / rep.maxPrimaryDrop;
    return 'durata=${(_now - rep.start).inMilliseconds}ms cadre=${rep.frames} vizibile=${rep.visibleFrames} '
        'profil=${rep.lateralFrames} minRatio=${f(rep.minRatio)} minUnghi=${rep.minJoint.round()} '
        'alDoileaPunct=${f(sec)} ancora=${f(rep.maxAnchorShift)} postura=${rep.maxPosture.round()}';
  }

  // cat s-au miscat punctele fixe fata de referinta (impartit la marimea corpului)
  // genoflexiuni: conteaza glezna care s-a miscat cel mai mult (ridicat un picior = trisat)
  // flotari: ajunge ca o palma sa stea fix; detectorul pierde des o incheietura in iarba / umbra,
  // iar daca trisezi (maini in aer) se misca amandoua
  double? _anchorShift(BodySample s, Map<String, Pt> refs, double scale) {
    double? result;
    s.anchors.forEach((k, p) {
      final ref = refs[k];
      if (ref == null) return;
      final d = distance(p, ref) / scale;
      if (result == null) {
        result = d;
      } else {
        result = type == ExerciseType.pushup ? math.min(result!, d) : math.max(result!, d);
      }
    });
    return result;
  }

  // o linie cu starea curenta, pentru loguri
  String debugState() {
    final s = lastSample;
    String f(double? v) => v == null ? '' : v.toStringAsFixed(3);
    double? anchor;
    if (s != null && s.usable && phase != CounterPhase.calibrating) {
      anchor = _anchorShift(s, _refAnchors, _scale ?? s.scale);
    }
    final usable = s != null && s.usable && bodyVisible;
    return [
      phase.name,
      usable ? 1 : 0,
      usable ? (s.inStartPose ? 1 : 0) : '',
      usable ? f(_norm(s.height, s)) : '',
      usable ? f(_norm(s.secondaryHeight, s)) : '',
      f(_refHeight),
      f(currentRatio),
      usable ? s.jointAngle.round() : '',
      usable ? s.postureDeviation.round() : '',
      usable ? (s.lateralView ? 1 : 0) : '',
      usable ? s.scale.round() : '',
      f(anchor),
      _armed ? 1 : 0,
      repCount,
      rejectedCount,
      baseline.repCount,
      '"${feedback.replaceAll('"', "'")}"',
    ].join(',');
  }

  static const debugHeader = 'faza,corpOk,pozitieStart,inaltime,inaltime2,referinta,raport,unghi,postura,'
      'profil,marimeCorp,ancora,armat,valide,respinse,baseline,mesaj';

  void _showEvent(String message) {
    _eventMessage = message;
    _eventUntil = _now + _eventVisible;
  }
}
