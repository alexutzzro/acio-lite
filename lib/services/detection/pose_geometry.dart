import 'dart:math' as math;

import 'package:google_mlkit_pose_detection/google_mlkit_pose_detection.dart';

// punct x,y in imagine (y creste in jos)
class Pt {
  const Pt(this.x, this.y);

  final double x;
  final double y;

  Pt operator +(Pt o) => Pt(x + o.x, y + o.y);
  Pt operator -(Pt o) => Pt(x - o.x, y - o.y);
  Pt scale(double k) => Pt(x * k, y * k);
}

// punct netezit + cat de sigur e ml kit pe el
class SmoothLandmark {
  const SmoothLandmark(this.pos, this.likelihood);

  final Pt pos;
  final double likelihood;
}

double distance(Pt a, Pt b) => math.sqrt(math.pow(a.x - b.x, 2) + math.pow(a.y - b.y, 2));

// unghiul din punctul b (in grade)
double angleAt(Pt a, Pt b, Pt c) {
  final r = math.atan2(c.y - b.y, c.x - b.x) - math.atan2(a.y - b.y, a.x - b.x);
  var deg = (r * 180 / math.pi).abs();
  if (deg > 180) deg = 360 - deg;
  return deg;
}

// cat de inclinat e fata de verticala (0 = drept in sus)
double tiltFromVertical(Pt bottom, Pt top) {
  final dx = (top.x - bottom.x).abs();
  final dy = (bottom.y - top.y).abs();
  return math.atan2(dx, dy) * 180 / math.pi;
}

// cat de inclinat e fata de orizontala (0 = culcat)
double tiltFromHorizontal(Pt a, Pt b) {
  final dx = (b.x - a.x).abs();
  final dy = (b.y - a.y).abs();
  return math.atan2(dy, dx) * 180 / math.pi;
}

// netezim punctele ca sa nu tremure (filtru ema)
// altfel tremuratul de la ml kit poate numara repetari false
class LandmarkSmoother {
  LandmarkSmoother({this.alpha = 0.55, this.resetAfter = const Duration(milliseconds: 600)});

  // cat de mult netezim (1 = deloc)
  final double alpha;
  final Duration resetAfter;

  final Map<PoseLandmarkType, Pt> _state = {};
  Duration? _lastTime;

  void reset() {
    _state.clear();
    _lastTime = null;
  }

  Map<PoseLandmarkType, SmoothLandmark> update(Pose pose, Duration time) {
    final last = _lastTime;
    if (last != null && time - last > resetAfter) _state.clear();
    _lastTime = time;

    final out = <PoseLandmarkType, SmoothLandmark>{};
    pose.landmarks.forEach((type, lm) {
      final raw = Pt(lm.x, lm.y);
      final prev = _state[type];
      final smooth = prev == null ? raw : prev + (raw - prev).scale(alpha);
      _state[type] = smooth;
      out[type] = SmoothLandmark(smooth, lm.likelihood);
    });
    return out;
  }
}
