import 'dart:io';

import 'package:camera/camera.dart';
import 'package:flutter/material.dart';
import 'package:google_mlkit_pose_detection/google_mlkit_pose_detection.dart';
import 'package:wakelock_plus/wakelock_plus.dart';

import '../../services/exercise_counter.dart';
import '../../services/pose_service.dart';
import '../../services/session_logger.dart';
import 'workout_camera_overlay.dart';
import 'workout_metrics.dart';
import 'workout_metrics_panel.dart';

String exerciseTitle(ExerciseType type) => type == ExerciseType.squat ? 'Genoflexiuni' : 'Flotări';

// deschide antrenamentul, intoarce cate repetari valide ai facut
Future<int?> openWorkout(
  BuildContext context, {
  required ExerciseType type,
  required int target,
  required bool showPoseOverlay,
  required bool showDeveloperMetrics,
}) {
  return Navigator.of(context).push<int>(
    MaterialPageRoute(
      builder: (_) => WorkoutBaseScreen(
        exerciseType: type,
        target: target,
        showPoseOverlay: showPoseOverlay,
        showDeveloperMetrics: showDeveloperMetrics,
      ),
    ),
  );
}

// ecranul cu camera
class WorkoutBaseScreen extends StatefulWidget {
  final ExerciseType exerciseType;
  final int target;
  final bool showPoseOverlay;
  final bool showDeveloperMetrics;

  const WorkoutBaseScreen({
    super.key,
    required this.exerciseType,
    required this.target,
    this.showPoseOverlay = true,
    this.showDeveloperMetrics = false,
  });

  @override
  State<WorkoutBaseScreen> createState() => _WorkoutBaseScreenState();
}

class _WorkoutBaseScreenState extends State<WorkoutBaseScreen> {
  late final _metrics = widget.showDeveloperMetrics ? WorkoutMetrics() : null;
  late final ExerciseCounter _counter = ExerciseCounter(
    type: widget.exerciseType,
    target: widget.target,
  );
  final _poseService = PoseService();
  final _clock = Stopwatch()..start();
  SessionLogger? _logger;

  CameraController? _controller;
  List<CameraDescription> _cameras = [];
  int _cameraIndex = 0;
  String? _cameraError;
  bool _isLoading = true;
  bool _isComplete = false;
  bool _isSwitchingCamera = false;
  Pose? _lastPose;
  int _lastImageWidth = 1;
  int _lastImageHeight = 1;
  int _frameSkipCounter = 0;

  @override
  void initState() {
    super.initState();
    WakelockPlus.enable();
    SessionLogger.open(widget.exerciseType, widget.target).then((l) {
      if (mounted) {
        _logger = l;
      } else {
        l?.close();
      }
    });
    _initCamera();
  }

  List<CameraDescription> _filterCamerasForSwitch(List<CameraDescription> all) {
    final front = all.where((c) => c.lensDirection == CameraLensDirection.front).toList();
    final back = all.where((c) => c.lensDirection == CameraLensDirection.back).toList();
    if (Platform.isIOS) {
      final backWide = back.where((c) => c.lensType == CameraLensType.wide).toList();
      final backMain = backWide.isNotEmpty ? backWide : back;
      return [...front.take(1), ...backMain.take(1)];
    }
    return [...front.take(1), ...back.take(1)];
  }

  Future<void> _initCamera() async {
    try {
      final allCameras = await availableCameras();
      if (allCameras.isEmpty) throw Exception('Nu am găsit nicio cameră');
      _cameras = _filterCamerasForSwitch(allCameras);
      if (_cameras.isEmpty) _cameras = allCameras;
      _cameraIndex = _cameras.indexWhere((c) => c.lensDirection == CameraLensDirection.front);
      if (_cameraIndex < 0) _cameraIndex = 0;
      await _createController();
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _isLoading = false;
        _cameraError = 'Eroare cameră: $e';
      });
    }
  }

  Future<void> _createController() async {
    final camera = _cameras[_cameraIndex];
    final controller = CameraController(
      camera,
      ResolutionPreset.medium,
      enableAudio: false,
      imageFormatGroup: Platform.isAndroid ? ImageFormatGroup.yuv420 : ImageFormatGroup.bgra8888,
    );
    _controller = controller;
    await controller.initialize();
    if (!mounted) return;
    try {
      await controller.setZoomLevel(1.0);
    } catch (_) {}
    _logger?.note('camera=${camera.lensDirection.name} senzor=${camera.sensorOrientation}');
    setState(() => _isLoading = false);
    _startPoseDetection();
  }

  Future<void> _stopStream() async {
    final c = _controller;
    if (c != null && c.value.isInitialized && c.value.isStreamingImages) {
      try {
        await c.stopImageStream();
      } catch (_) {}
    }
  }

  Future<void> _switchCamera() async {
    if (_cameras.length < 2 || _isSwitchingCamera || _isComplete) return;
    setState(() {
      _isSwitchingCamera = true;
      _isLoading = true;
    });
    try {
      await _stopStream();
      await _controller?.dispose();
      _controller = null;
      _lastPose = null;
      _cameraIndex = (_cameraIndex + 1) % _cameras.length;
      await _createController();
    } catch (e) {
      if (mounted) {
        setState(() {
          _cameraError = 'Nu am putut schimba camera: $e';
          _isLoading = false;
        });
      }
    } finally {
      if (mounted) setState(() => _isSwitchingCamera = false);
    }
  }

  void _startPoseDetection() {
    final controller = _controller;
    if (controller == null || !controller.value.isInitialized) return;

    controller.startImageStream((CameraImage image) async {
      if (_isComplete || !mounted) return;

      final metrics = _metrics;
      metrics?.recordFrame();
      // luam doar un cadru din 2
      _frameSkipCounter++;
      if (_frameSkipCounter % 2 != 0) return;

      final startedAt = _clock.elapsed;
      final poses = await _poseService.processCameraImage(image, _getRotation());
      if (poses == null || !mounted || _isComplete) return; // ml kit e ocupat, sarim cadrul

      final pose = poses.isEmpty ? null : poses.first;
      final prevCount = _counter.repCount;
      _counter.processPose(pose, startedAt);
      metrics?.recordSample(_counter, hadPose: pose != null, latency: _clock.elapsed - startedAt);
      _logger?.frame(startedAt, pose, image.width, image.height, _counter);

      setState(() {
        _lastPose = pose;
        _lastImageWidth = image.width;
        _lastImageHeight = image.height;
      });

      if (_counter.repCount != prevCount && _counter.isComplete) {
        _isComplete = true;
        metrics?.finish();
        await _stopStream();
        if (mounted) _showCompleteDialog();
      }
    });
  }

  InputImageRotation _getRotation() {
    final sensorOrientation = _controller!.description.sensorOrientation;
    if (Platform.isAndroid) {
      switch (sensorOrientation) {
        case 90:
          return InputImageRotation.rotation90deg;
        case 180:
          return InputImageRotation.rotation180deg;
        case 270:
          return InputImageRotation.rotation270deg;
        default:
          return InputImageRotation.rotation0deg;
      }
    }
    // pe ios cadrele vin deja rotite bine
    return InputImageRotation.rotation0deg;
  }

  void _close() {
    Navigator.pop(context, _counter.repCount > 0 ? _counter.repCount : null);
  }

  void _showCompleteDialog() {
    final metrics = _metrics;
    final grade = _counter.sessionGrade;
    final gradeColor = _gradeColor(grade);
    final rejected = _counter.attempts.where((a) => !a.accepted).toList();

    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (context) => AlertDialog(
        backgroundColor: const Color(0xFF1E293B),
        title: Text('🏆 ${_counter.repCount} ${exerciseTitle(widget.exerciseType).toLowerCase()} valide!',
            style: const TextStyle(color: Colors.white)),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                decoration: BoxDecoration(
                  color: gradeColor.withValues(alpha: 0.2),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: gradeColor),
                ),
                child: Text(
                  'Nota: ${_counter.gradeLabel}',
                  style: TextStyle(color: gradeColor, fontSize: 17, fontWeight: FontWeight.bold),
                ),
              ),
              const SizedBox(height: 14),
              Text(
                rejected.isEmpty
                    ? 'Nicio încercare respinsă.'
                    : 'Încercări respinse: ${rejected.length}',
                style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700),
              ),
              for (final a in rejected.take(5))
                Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: Text('• ${a.reason}', style: const TextStyle(color: Colors.white70, fontSize: 13)),
                ),
              if (metrics != null) ...[
                const SizedBox(height: 16),
                SizedBox(width: 320, child: WorkoutMetricsPanel(metrics: metrics)),
              ],
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () {
              Navigator.pop(context);
              Navigator.pop(this.context, _counter.repCount);
            },
            child: const Text('Gata', style: TextStyle(color: Color(0xFF06B6D4))),
          ),
        ],
      ),
    );
  }

  Color _gradeColor(SessionGrade grade) => switch (grade) {
        SessionGrade.A => const Color(0xFF22C55E),
        SessionGrade.B => const Color(0xFF06B6D4),
        SessionGrade.C => const Color(0xFFFACC15),
        SessionGrade.D => const Color(0xFFF97316),
        SessionGrade.E => const Color(0xFFEF4444),
      };

  @override
  void dispose() {
    _metrics?.dispose();
    WakelockPlus.disable();
    final c = _controller;
    _controller = null;
    if (c != null) {
      (c.value.isStreamingImages ? c.stopImageStream().catchError((_) {}) : Future.value())
          .whenComplete(c.dispose);
    }
    _poseService.dispose();
    _logger?.note('sfarsit: valide=${_counter.repCount} respinse=${_counter.rejectedCount}');
    _logger?.close();
    super.dispose();
  }

  Color get _feedbackColor {
    final f = _counter.feedback;
    if (f.startsWith('Repetare validă') || f.startsWith('Calibrat')) return const Color(0xFF4ADE80);
    if (f.startsWith('Respinsă')) return const Color(0xFFF87171);
    return const Color(0xFFFACC15);
  }

  @override
  Widget build(BuildContext context) {
    final metrics = _metrics;
    final controller = _controller;
    final calibrating = _counter.phase == CounterPhase.calibrating;
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && !_isComplete) _close();
      },
      child: Scaffold(
        backgroundColor: Colors.black,
        appBar: AppBar(
          backgroundColor: const Color(0xFF0F172A),
          leading: IconButton(
            icon: const Icon(Icons.close, color: Colors.white),
            onPressed: _close,
          ),
          title: Text(
            exerciseTitle(widget.exerciseType),
            style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
          ),
        ),
        body: _isLoading
            ? const Center(child: CircularProgressIndicator(color: Color(0xFF06B6D4)))
            : _cameraError != null && (controller == null || !controller.value.isInitialized)
                ? Center(
                    child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: Text(_cameraError!, style: const TextStyle(color: Colors.white)),
                    ),
                  )
                : Stack(
                    fit: StackFit.expand,
                    children: [
                      if (controller != null && controller.value.isInitialized)
                        Center(
                          child: WorkoutCameraOverlay(
                            controller: controller,
                            lastPose: _lastPose,
                            lastImageWidth: _lastImageWidth.toDouble(),
                            lastImageHeight: _lastImageHeight.toDouble(),
                            sensorOrientation: controller.description.sensorOrientation,
                            lensDirection: controller.description.lensDirection,
                            showPoseOverlay: widget.showPoseOverlay,
                          ),
                        ),
                      Positioned(
                        top: 16,
                        left: 16,
                        child: Container(
                          padding: const EdgeInsets.all(14),
                          decoration: BoxDecoration(
                            color: Colors.black54,
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Text('Repetări valide', style: TextStyle(color: Colors.white70, fontSize: 12)),
                              Text(
                                '${_counter.repCount} / ${widget.target}',
                                style: const TextStyle(color: Colors.white, fontSize: 32, fontWeight: FontWeight.bold),
                              ),
                              if (_counter.rejectedCount > 0)
                                Text(
                                  'Respinse: ${_counter.rejectedCount}',
                                  style: const TextStyle(color: Color(0xFFF87171), fontSize: 12),
                                ),
                            ],
                          ),
                        ),
                      ),
                      // bara: albastru = calibrare, verde = destul de jos
                      Positioned(
                        right: 20,
                        top: 90,
                        bottom: metrics != null ? 330 : 120,
                        child: _DepthBar(
                          value: calibrating ? _counter.calibrationProgress : _counter.depthProgress,
                          color: calibrating
                              ? const Color(0xFF38BDF8)
                              : (_counter.depthProgress >= 1 ? const Color(0xFF4ADE80) : const Color(0xFFFACC15)),
                          label: calibrating ? 'Calib.' : 'Jos',
                        ),
                      ),
                      Positioned(
                        bottom: metrics != null ? 270 : 32,
                        left: 16,
                        right: 16,
                        child: Center(
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
                            decoration: BoxDecoration(
                              color: Colors.black87,
                              borderRadius: BorderRadius.circular(20),
                            ),
                            child: Text(
                              _counter.feedback,
                              textAlign: TextAlign.center,
                              style: TextStyle(color: _feedbackColor, fontSize: 16, fontWeight: FontWeight.w600),
                            ),
                          ),
                        ),
                      ),
                      if (_cameras.length > 1)
                        Positioned(
                          top: 16,
                          right: 16,
                          child: IconButton(
                            onPressed: _isSwitchingCamera ? null : _switchCamera,
                            icon: Icon(
                              Icons.cameraswitch,
                              color: _isSwitchingCamera ? Colors.grey : Colors.white,
                              size: 30,
                            ),
                            style: IconButton.styleFrom(backgroundColor: Colors.black54),
                          ),
                        ),
                      if (metrics != null)
                        Positioned(
                          left: 12,
                          right: 12,
                          bottom: 16,
                          child: WorkoutMetricsPanel(metrics: metrics),
                        ),
                    ],
                  ),
      ),
    );
  }
}

class _DepthBar extends StatelessWidget {
  const _DepthBar({required this.value, required this.color, required this.label});

  final double value;
  final Color color;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Expanded(
          child: Container(
            width: 14,
            decoration: BoxDecoration(
              color: Colors.black54,
              borderRadius: BorderRadius.circular(7),
              border: Border.all(color: Colors.white24),
            ),
            alignment: Alignment.topCenter,
            child: FractionallySizedBox(
              heightFactor: value.clamp(0.0, 1.0),
              child: Container(
                decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(7)),
              ),
            ),
          ),
        ),
        const SizedBox(height: 4),
        Text(label, style: const TextStyle(color: Colors.white70, fontSize: 10)),
      ],
    );
  }
}
