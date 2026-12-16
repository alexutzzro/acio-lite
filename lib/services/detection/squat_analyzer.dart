import 'dart:math' as math;

import 'package:google_mlkit_pose_detection/google_mlkit_pose_detection.dart';

import 'body_sample.dart';
import 'pose_geometry.dart';

typedef Landmarks = Map<PoseLandmarkType, SmoothLandmark>;

// sub asta consideram ca ml kit doar ghiceste punctul (ex. picioare sub birou)
const double minLikelihood = 0.5;

Pt? visibleMid(Landmarks lm, PoseLandmarkType left, PoseLandmarkType right) {
  final l = lm[left];
  final r = lm[right];
  final lOk = l != null && l.likelihood >= minLikelihood;
  final rOk = r != null && r.likelihood >= minLikelihood;
  if (lOk && rOk) return (l.pos + r.pos).scale(0.5);
  if (lOk) return l.pos;
  if (rOk) return r.pos;
  return null;
}

bool _visible(SmoothLandmark? l) => l != null && l.likelihood >= minLikelihood;

// calculeaza ce ne trebuie pentru genoflexiuni
class SquatAnalyzer {
  BodySample analyze(Landmarks lm) {
    final shoulder = visibleMid(lm, PoseLandmarkType.leftShoulder, PoseLandmarkType.rightShoulder);
    final hip = visibleMid(lm, PoseLandmarkType.leftHip, PoseLandmarkType.rightHip);
    final ankle = visibleMid(lm, PoseLandmarkType.leftAnkle, PoseLandmarkType.rightAnkle);
    if (shoulder == null || hip == null) {
      return const BodySample.unusable('Intră în cadru: nu se văd umerii și șoldurile');
    }
    if (ankle == null) {
      return const BodySample.unusable('Fă un pas înapoi: trebuie să se vadă și gleznele');
    }

    // unghiul genunchiului pe fiecare parte
    double? sideAngle(PoseLandmarkType h, PoseLandmarkType k, PoseLandmarkType a) {
      final hl = lm[h], kl = lm[k], al = lm[a];
      if (!_visible(hl) || !_visible(kl) || !_visible(al)) return null;
      return angleAt(hl!.pos, kl!.pos, al!.pos);
    }

    final left = sideAngle(PoseLandmarkType.leftHip, PoseLandmarkType.leftKnee, PoseLandmarkType.leftAnkle);
    final right = sideAngle(PoseLandmarkType.rightHip, PoseLandmarkType.rightKnee, PoseLandmarkType.rightAnkle);
    if (left == null && right == null) {
      return const BodySample.unusable('Fă un pas înapoi: genunchii nu se văd clar');
    }

    final torso = distance(shoulder, hip);
    if (torso < 1) return const BodySample.unusable('Intră în cadru');

    // din fata umerii par lati, din profil se suprapun
    final ls = lm[PoseLandmarkType.leftShoulder], rs = lm[PoseLandmarkType.rightShoulder];
    final lateral = ls == null || rs == null || (ls.pos.x - rs.pos.x).abs() / torso < 0.45;
    // marimea corpului in cadru: trunchiul + latimea umerilor
    // nu se schimba cand te lasi in genoflexiune, doar cand te apropii / departezi
    final shoulderWidth = _visible(ls) && _visible(rs) ? (ls!.pos.x - rs!.pos.x).abs() : 0.0;
    final bodySize = math.sqrt(torso * torso + shoulderWidth * shoulderWidth);

    double knee;
    if (left != null && right != null && !lateral) {
      knee = (left + right) / 2;
    } else if (left != null && right != null) {
      // din profil luam piciorul care se vede mai bine
      final lSum = lm[PoseLandmarkType.leftKnee]!.likelihood + lm[PoseLandmarkType.leftAnkle]!.likelihood;
      final rSum = lm[PoseLandmarkType.rightKnee]!.likelihood + lm[PoseLandmarkType.rightAnkle]!.likelihood;
      knee = lSum >= rSum ? left : right;
    } else {
      knee = (left ?? right)!;
    }

    final hipHeight = ankle.y - hip.y; // cat de sus e soldul
    final shoulderHeight = ankle.y - shoulder.y;
    final torsoTilt = tiltFromVertical(hip, shoulder);

    final anchors = <String, Pt>{
      if (_visible(lm[PoseLandmarkType.leftAnkle])) 'L': lm[PoseLandmarkType.leftAnkle]!.pos,
      if (_visible(lm[PoseLandmarkType.rightAnkle])) 'R': lm[PoseLandmarkType.rightAnkle]!.pos,
    };

    // pozitia de start = in picioare drept
    // anti scaun: in picioare soldul e la ~1.5 trunchiuri de glezne, pe scaun ~0.9
    String? hint;
    if (hipHeight / torso < 1.2) {
      hint = 'Ridică-te în picioare (pare că stai jos)';
    } else if (knee < 155) {
      hint = 'Întinde complet genunchii';
    } else if (torsoTilt > 25) {
      hint = 'Stai cu spatele drept';
    }

    return BodySample(
      inStartPose: hint == null,
      startPoseHint: hint,
      height: hipHeight,
      secondaryHeight: shoulderHeight,
      jointAngle: knee,
      postureDeviation: torsoTilt,
      anchors: anchors,
      scale: bodySize,
      lateralView: lateral,
    );
  }
}
