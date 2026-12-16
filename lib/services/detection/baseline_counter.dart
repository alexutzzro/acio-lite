import 'dart:math';

import 'package:google_mlkit_pose_detection/google_mlkit_pose_detection.dart';

import '../exercise_counter.dart' show ExerciseType;

// numaratorul vechi (doar unghi), il tinem ca sa comparam cu cel nou
class BaselineCounter {
  BaselineCounter(this.type);

  final ExerciseType type;
  int repCount = 0;
  String _stage = 'up';
  int _framesSinceRep = 0;

  double _angle(PoseLandmark p1, PoseLandmark p2, PoseLandmark p3) {
    final radians = atan2(p3.y - p2.y, p3.x - p2.x) - atan2(p1.y - p2.y, p1.x - p2.x);
    final angle = (radians * 180 / pi).abs();
    return angle > 180 ? 360 - angle : angle;
  }

  double? _jointAngle(Pose pose, List<PoseLandmarkType> left, List<PoseLandmarkType> right) {
    double? side(List<PoseLandmarkType> t) {
      final a = pose.landmarks[t[0]], b = pose.landmarks[t[1]], c = pose.landmarks[t[2]];
      if (a == null || b == null || c == null) return null;
      if (a.likelihood + b.likelihood + c.likelihood < 1.5) return null;
      return _angle(a, b, c);
    }

    final l = side(left), r = side(right);
    if (l != null && r != null) return (l + r) / 2;
    return l ?? r;
  }

  bool _isBodyHorizontal(Pose pose) {
    final ls = pose.landmarks[PoseLandmarkType.leftShoulder];
    final rs = pose.landmarks[PoseLandmarkType.rightShoulder];
    final lh = pose.landmarks[PoseLandmarkType.leftHip];
    final rh = pose.landmarks[PoseLandmarkType.rightHip];
    if (ls == null || rs == null || lh == null || rh == null) return false;
    if (ls.likelihood < 0.5 || rs.likelihood < 0.5 || lh.likelihood < 0.5 || rh.likelihood < 0.5) return false;
    final dy = (lh.y + rh.y) / 2 - (ls.y + rs.y) / 2;
    final dx = (lh.x + rh.x) / 2 - (ls.x + rs.x) / 2;
    final a = (atan2(dy, dx) * 180 / pi).abs();
    return a < 40 || a > 140;
  }

  void processPose(Pose pose) {
    final double? angle;
    final double downBelow, upAbove;
    if (type == ExerciseType.squat) {
      angle = _jointAngle(
        pose,
        [PoseLandmarkType.leftHip, PoseLandmarkType.leftKnee, PoseLandmarkType.leftAnkle],
        [PoseLandmarkType.rightHip, PoseLandmarkType.rightKnee, PoseLandmarkType.rightAnkle],
      );
      downBelow = 105;
      upAbove = 145;
    } else {
      if (!_isBodyHorizontal(pose)) return;
      angle = _jointAngle(
        pose,
        [PoseLandmarkType.leftShoulder, PoseLandmarkType.leftElbow, PoseLandmarkType.leftWrist],
        [PoseLandmarkType.rightShoulder, PoseLandmarkType.rightElbow, PoseLandmarkType.rightWrist],
      );
      downBelow = 95;
      upAbove = 140;
    }
    if (angle == null) return;
    _framesSinceRep++;
    if (angle > 165) _stage = 'up';
    if (angle < downBelow && _stage == 'up') _stage = 'down';
    if (_stage == 'down' && angle > upAbove && _framesSinceRep > 5) {
      repCount++;
      _stage = 'up';
      _framesSinceRep = 0;
    }
  }
}
