import 'pose_geometry.dart';

// datele scoase dintr-un cadru
// le comparam mereu cu calibrarea, deci nu conteaza distanta fata de telefon
class BodySample {
  const BodySample.unusable(this.problem)
      : usable = false,
        inStartPose = false,
        startPoseHint = null,
        height = 0,
        secondaryHeight = 0,
        jointAngle = 180,
        postureDeviation = 0,
        anchors = const {},
        scale = 1,
        lateralView = false,
        angledView = false;

  const BodySample({
    required this.inStartPose,
    required this.startPoseHint,
    required this.height,
    required this.secondaryHeight,
    required this.jointAngle,
    required this.postureDeviation,
    required this.anchors,
    required this.scale,
    required this.lateralView,
    this.angledView = false,
  })  : usable = true,
        problem = null;

  // se vede tot ce trebuie
  final bool usable;

  // ce nu e ok (apare pe ecran)
  final String? problem;

  // e in pozitia de start (in picioare / plansa)
  final bool inStartPose;

  // ce lipseste ca sa fie in pozitia de start
  final String? startPoseHint;

  // genoflexiune: soldul fata de glezne
  // flotare: umarul fata de palme
  final double height;

  // al doilea punct care trebuie sa coboare
  // genoflexiune: umerii, flotare: soldul
  final double secondaryHeight;

  // unghi genunchi / cot
  final double jointAngle;

  // postura (mai mic = mai bine)
  // genoflexiune: cat de aplecat e spatele, flotare: cat de stramb e corpul
  final double postureDeviation;

  // punctele care trebuie sa stea pe loc (glezne / palme)
  final Map<String, Pt> anchors;

  // marimea corpului in pixeli (trunchi / brat)
  final double scale;

  // camera te vede din profil
  final bool lateralView;

  // camera te vede pe diagonala (umerii nu se suprapun): totul pare mai turtit,
  // asa ca adancimea si unghiul se vad mai mici decat sunt
  final bool angledView;
}
