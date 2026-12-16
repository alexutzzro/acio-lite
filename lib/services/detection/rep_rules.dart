// pragurile pentru fiecare exercitiu
// 1.0 = sus ca la calibrare, 0.80 = ai coborat 20%
class RepRules {
  const RepRules({
    required this.startRatio,
    required this.ignoreAboveRatio,
    required this.returnRatio,
    required this.returnJointAngle,
    required this.depthRatio,
    required this.maxJointAngleAtBottom,
    this.jointOverrideRatio = 0,
    this.angledDepthRatio,
    this.angledMaxJointAngle,
    required this.minSecondaryDrop,
    required this.maxPostureDeviation,
    required this.maxAnchorShift,
    required this.minDuration,
    required this.maxDuration,
    required this.minSamples,
    required this.minVisibleFraction,
    required this.anchorReason,
    required this.jointReason,
    required this.secondaryReason,
    required this.postureReason,
    required this.goDownHint,
    required this.goUpHint,
    required this.startHint,
  });

  // de aici incepe o repetare
  final double startRatio;

  // daca nu coboara nici pana aici e doar zgomot, o ignoram
  final double ignoreAboveRatio;

  // peste asta esti iar sus
  final double returnRatio;
  final double returnJointAngle;

  // cat de jos trebuie sa ajungi
  final double depthRatio;

  // cat de indoit trebuie sa fie genunchiul / cotul jos
  final double maxJointAngleAtBottom;
  // daca coborarea e foarte adanca (raport sub valoarea asta) nu mai cerem unghiul;
  // la flotari umarul nu poate cobori pana la palme fara sa indoi cotul,
  // iar unghiul cotului e zgomotos cand bratul e in umbra sau cotul iese spre camera
  final double jointOverrideRatio;

  // praguri pentru filmare pe diagonala (null = aceleasi ca din profil)
  final double? angledDepthRatio;
  final double? angledMaxJointAngle;

  // cat trebuie sa coboare si al doilea punct (tot corpul se misca)
  final double minSecondaryDrop;

  // postura maxima acceptata
  final double maxPostureDeviation;

  // cat se pot misca gleznele / palmele
  final double maxAnchorShift;

  final Duration minDuration;
  final Duration maxDuration;
  final int minSamples;

  // cat din timp trebuie sa se vada corpul
  final double minVisibleFraction;

  final String anchorReason;
  final String jointReason;
  final String secondaryReason;
  final String postureReason;
  final String goDownHint;
  final String goUpHint;
  final String startHint;

  static const squat = RepRules(
    startRatio: 0.90,
    ignoreAboveRatio: 0.86,
    returnRatio: 0.93,
    returnJointAngle: 150,
    depthRatio: 0.80,
    maxJointAngleAtBottom: 140,
    minSecondaryDrop: 0.5,
    maxPostureDeviation: 60,
    maxAnchorShift: 0.5,
    minDuration: Duration(milliseconds: 500),
    maxDuration: Duration(seconds: 10),
    minSamples: 3,
    minVisibleFraction: 0.6,
    anchorReason: 'picioarele s-au mișcat (nu e genoflexiune pe loc)',
    jointReason: 'genunchii nu s-au îndoit suficient',
    secondaryReason: 'umerii nu au coborât odată cu șoldul (detecție suspectă)',
    postureReason: 'te-ai aplecat prea mult din spate',
    goDownHint: 'Coboară mai jos',
    goUpHint: 'Bun! Acum ridică-te',
    startHint: 'Stai drept, în picioare, cu tot corpul în cadru',
  );

  static const pushup = RepRules(
    startRatio: 0.88,
    ignoreAboveRatio: 0.82,
    returnRatio: 0.90,
    returnJointAngle: 140,
    depthRatio: 0.65,
    maxJointAngleAtBottom: 115,
    jointOverrideRatio: 0.45,
    angledDepthRatio: 0.82,
    angledMaxJointAngle: 125,
    minSecondaryDrop: 0.25,
    maxPostureDeviation: 40,
    maxAnchorShift: 0.45,
    minDuration: Duration(milliseconds: 400),
    maxDuration: Duration(seconds: 10),
    minSamples: 3,
    minVisibleFraction: 0.6,
    anchorReason: 'palmele s-au mișcat (trebuie să stea pe sol)',
    jointReason: 'coatele nu s-au îndoit suficient',
    secondaryReason: 'șoldurile nu au coborât odată cu umerii',
    postureReason: 'corpul nu a fost drept (șold lăsat sau ridicat)',
    goDownHint: 'Coboară pieptul mai jos',
    goUpHint: 'Bun! Acum împinge în sus',
    startHint: 'Poziție de planșă, brațe întinse, telefonul lateral',
  );
}
