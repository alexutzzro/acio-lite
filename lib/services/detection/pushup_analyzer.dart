import 'package:google_mlkit_pose_detection/google_mlkit_pose_detection.dart';

import 'body_sample.dart';
import 'pose_geometry.dart';
import 'squat_analyzer.dart' show Landmarks, minLikelihood;

class _Side {
  const _Side(this.name, this.shoulder, this.elbow, this.wrist, this.hip, this.knee, this.ankle);

  final String name;
  final PoseLandmarkType shoulder, elbow, wrist, hip, knee, ankle;
}

const _left = _Side('L', PoseLandmarkType.leftShoulder, PoseLandmarkType.leftElbow, PoseLandmarkType.leftWrist,
    PoseLandmarkType.leftHip, PoseLandmarkType.leftKnee, PoseLandmarkType.leftAnkle);
const _right = _Side('R', PoseLandmarkType.rightShoulder, PoseLandmarkType.rightElbow, PoseLandmarkType.rightWrist,
    PoseLandmarkType.rightHip, PoseLandmarkType.rightKnee, PoseLandmarkType.rightAnkle);

// calculeaza ce ne trebuie pentru flotari (filmat din profil)
// folosim partea care se vede mai bine si o blocam dupa calibrare
class PushupAnalyzer {
  String? lockedSide;

  double _sideScore(Landmarks lm, _Side s) {
    double sum = 0;
    for (final t in [s.shoulder, s.elbow, s.wrist, s.hip]) {
      sum += lm[t]?.likelihood ?? 0;
    }
    return sum;
  }

  BodySample analyze(Landmarks lm) {
    final front = _analyzeFront(lm);
    if (front != null) return front;

    final _Side side;
    if (lockedSide != null) {
      side = lockedSide == 'L' ? _left : _right;
    } else {
      side = _sideScore(lm, _left) >= _sideScore(lm, _right) ? _left : _right;
    }

    Pt? p(PoseLandmarkType t) {
      final l = lm[t];
      return l != null && l.likelihood >= minLikelihood ? l.pos : null;
    }

    final shoulder = p(side.shoulder), elbow = p(side.elbow), wrist = p(side.wrist), hip = p(side.hip);
    final feet = p(side.ankle) ?? p(side.knee);
    final other = p(side == _left ? PoseLandmarkType.rightWrist : PoseLandmarkType.leftWrist);
    if (shoulder == null || elbow == null || wrist == null) {
      return const BodySample.unusable('Brațul dinspre cameră trebuie să se vadă clar');
    }
    if (hip == null || feet == null) {
      return const BodySample.unusable('Fă loc: trebuie să se vadă tot corpul, din profil');
    }

    final arm = distance(shoulder, elbow) + distance(elbow, wrist);
    // etalonul e trunchiul (umar -> sold): bratul pare mai scurt cand cotul iese spre camera
    final torso = distance(shoulder, hip);
    if (arm < 1 || torso < 1) return const BodySample.unusable('Apropie-te puțin de cameră');

    // din profil corpul pare lung (umar -> glezne ~2.5 brate)
    // din diagonala / din fata pare scurtat si unghiul cotului nu se mai vede bine
    final usesKnee = p(side.ankle) == null;
    final lateral = distance(shoulder, feet) >= (usesKnee ? 1.3 : 1.8) * arm;

    // corpul trebuie sa fie orizontal, altfel nu e flotare
    // (din diagonala linia pare mai inclinata, asa ca acceptam mai mult)
    if (tiltFromHorizontal(shoulder, feet) > (lateral ? 45 : 65)) {
      return const BodySample.unusable('Treci în poziția de planșă (telefonul lateral, pe jos)');
    }

    final elbowAngle = angleAt(shoulder, elbow, wrist);
    final bodyLine = angleAt(shoulder, hip, feet); // 180 = corp drept
    final shoulderAboveWrist = wrist.y - shoulder.y;
    final hipAboveWrist = wrist.y - hip.y;
    // linia corpului si cotul le verificam doar din profil, altfel nu sunt de incredere
    final posture = lateral ? 180 - bodyLine : 0.0;
    // pe diagonala se vad ambii umeri, departati (din profil curat se suprapun)
    final otherShoulder = p(side == _left ? PoseLandmarkType.rightShoulder : PoseLandmarkType.leftShoulder);
    final angled = otherShoulder != null && distance(shoulder, otherShoulder) >= 0.25 * torso;

    String? hint;
    if (shoulderAboveWrist < 0.6 * torso) {
      hint = 'Pune palmele pe sol, sub umeri';
    } else if (lateral && elbowAngle < 140) {
      hint = 'Întinde complet brațele';
    } else if (posture > 35) {
      hint = 'Ține corpul drept (fără șold lăsat sau ridicat)';
    }

    return BodySample(
      inStartPose: hint == null,
      startPoseHint: hint,
      height: shoulderAboveWrist,
      secondaryHeight: hipAboveWrist,
      jointAngle: elbowAngle,
      postureDeviation: posture,
      anchors: {
        side.name: wrist,
        // si cealalta palma, daca se vede (vezi _anchorShift)
        if (other != null) (side == _left ? 'R' : 'L'): other,
      },
      scale: torso,
      lateralView: lateral,
      angledView: angled,
    );
  }

  // flotare filmata din fata: umerii larg departati, iar trunchiul pare foarte scurt
  // (corpul e orizontal si merge spre camera). un om in picioare sau pe scaun
  // are trunchiul vertical si lung, deci nu intra aici
  BodySample? _analyzeFront(Landmarks lm) {
    Pt? p(PoseLandmarkType t) {
      final l = lm[t];
      return l != null && l.likelihood >= minLikelihood ? l.pos : null;
    }

    final ls = p(PoseLandmarkType.leftShoulder), rs = p(PoseLandmarkType.rightShoulder);
    final lw = p(PoseLandmarkType.leftWrist), rw = p(PoseLandmarkType.rightWrist);
    final lh = p(PoseLandmarkType.leftHip), rh = p(PoseLandmarkType.rightHip);
    if (ls == null || rs == null || lw == null || rw == null || lh == null || rh == null) return null;

    final width = distance(ls, rs);
    if (width < 1) return null;
    final shoulder = (ls + rs).scale(0.5), wrist = (lw + rw).scale(0.5), hip = (lh + rh).scale(0.5);
    final torso = distance(shoulder, hip);
    final shoulderAboveWrist = wrist.y - shoulder.y;
    // trunchi scurt + palmele sub umeri = planșă vazuta din fata
    if (torso > 0.7 * width || shoulderAboveWrist < 0.3 * width) return null;

    return BodySample(
      inStartPose: shoulderAboveWrist >= 0.9 * width,
      startPoseHint: shoulderAboveWrist >= 0.9 * width ? null : 'Întinde complet brațele',
      height: shoulderAboveWrist,
      secondaryHeight: wrist.y - hip.y,
      jointAngle: 180, // din fata cotul nu se poate masura sigur
      postureDeviation: 0,
      anchors: {'L': lw, 'R': rw},
      scale: width,
      lateralView: false,
    );
  }

  // partea care se vede mai bine
  String bestSide(Landmarks lm) => _sideScore(lm, _left) >= _sideScore(lm, _right) ? 'L' : 'R';
}
