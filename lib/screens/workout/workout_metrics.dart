import 'dart:math' as math;

import 'package:flutter/foundation.dart';

import '../../services/exercise_counter.dart';

enum RepReview { pending, correct, falsePositive }

// date pentru developer metrics (precizie / recall), nu schimba numararea
class WorkoutMetrics extends ChangeNotifier {
  final clock = Stopwatch();
  final _reviews = <RepReview>[];
  int cameraFrames = 0;
  int samples = 0;
  int poses = 0;
  int usablePoses = 0;
  int missed = 0;
  int _sampleTimeUs = 0;
  bool _finished = false;

  // ce arata numaratorul acum
  int validReps = 0;
  int rejected = 0;
  int baselineReps = 0;
  String phase = '—';
  String? view;
  double? jointAngle;
  double? ratio;
  String? lastRejectReason;
  List<RepAttempt> _accepted = const [];

  List<RepAttempt> get accepted => _accepted;
  List<RepReview> get reviews => List.unmodifiable(_reviews);

  double get cameraFps => clock.elapsedMicroseconds == 0 ? 0 : cameraFrames * 1e6 / clock.elapsedMicroseconds;
  double get averageLatencyMs => samples == 0 ? 0 : _sampleTimeUs / (samples * 1000);
  int get correct => _reviews.where((r) => r == RepReview.correct).length;
  int get falsePositives => _reviews.where((r) => r == RepReview.falsePositive).length;
  int get pending => _reviews.length - correct - falsePositives;

  int? get precisionPercent =>
      correct + falsePositives == 0 ? null : (100 * correct / (correct + falsePositives)).round();
  int? get recallPercent =>
      pending > 0 || correct + missed == 0 ? null : (100 * correct / (correct + missed)).round();

  void recordFrame() {
    if (cameraFrames == 0) clock.start();
    cameraFrames++;
  }

  void finish() {
    _finished = true;
    clock.stop();
  }

  void recordSample(ExerciseCounter counter, {required bool hadPose, required Duration latency}) {
    if (_finished) return;
    samples++;
    _sampleTimeUs += latency.inMicroseconds;
    if (hadPose) poses++;
    if (counter.bodyVisible) usablePoses++;

    validReps = counter.repCount;
    rejected = counter.rejectedCount;
    baselineReps = counter.baseline.repCount;
    phase = switch (counter.phase) {
      CounterPhase.calibrating => 'Calibrare',
      CounterPhase.ready => 'Sus',
      CounterPhase.inRep => 'În repetare',
    };
    final s = counter.lastSample;
    final usable = s != null && s.usable && counter.bodyVisible;
    view = usable ? (s.lateralView ? 'Profil' : 'Față') : null;
    jointAngle = usable ? s.jointAngle : null;
    ratio = counter.currentRatio;
    final lastRejected = counter.attempts.where((a) => !a.accepted);
    lastRejectReason = lastRejected.isEmpty ? null : lastRejected.last.reason;
    _accepted = counter.attempts.where((a) => a.accepted).toList();
    while (_reviews.length < _accepted.length) {
      _reviews.add(RepReview.pending);
    }
    notifyListeners();
  }

  void reviewRep(int index, RepReview review) {
    _reviews[index] = review;
    notifyListeners();
  }

  void changeMissed(int delta) {
    missed = math.max(0, missed + delta);
    notifyListeners();
  }
}
