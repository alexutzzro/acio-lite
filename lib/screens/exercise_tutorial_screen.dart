import 'package:flutter/material.dart';
import 'package:video_player/video_player.dart';

import '../services/exercise_counter.dart' show ExerciseType;
import 'workout/workout_base_screen.dart';

class ExerciseTutorialScreen extends StatefulWidget {
  final ExerciseType type;
  final int target;
  final bool showPoseOverlay;
  final bool showDeveloperMetrics;

  const ExerciseTutorialScreen({
    super.key,
    required this.type,
    required this.target,
    this.showPoseOverlay = true,
    this.showDeveloperMetrics = false,
  });

  @override
  State<ExerciseTutorialScreen> createState() => _ExerciseTutorialScreenState();
}

class _ExerciseTutorialScreenState extends State<ExerciseTutorialScreen> {
  VideoPlayerController? _controller;
  bool _isInitializing = true;
  bool _hasError = false;

  bool get _isSquat => widget.type == ExerciseType.squat;

  @override
  void initState() {
    super.initState();
    _initializeVideo();
  }

  Future<void> _initializeVideo() async {
    final controller = VideoPlayerController.asset(
      _isSquat ? 'assets/videos/tutorials/Squats.mp4' : 'assets/videos/tutorials/Push-ups.mp4',
    );
    _controller = controller;
    try {
      await controller.initialize();
      if (!mounted) return;
      await controller.setLooping(true);
      if (!mounted) return;

      if (ModalRoute.of(context)?.isCurrent == true) await controller.play();
      if (!mounted) return;
      setState(() {
        _isInitializing = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _isInitializing = false;
        _hasError = true;
      });
    }
  }

  @override
  void dispose() {
    _controller?.dispose();
    super.dispose();
  }

  Future<void> _startExercise() async {
    final controller = _controller;
    final wasPlaying = controller?.value.isPlaying ?? false;
    if (wasPlaying) await controller?.pause();
    if (!mounted) return;

    final reps = await openWorkout(
      context,
      type: widget.type,
      target: widget.target,
      showPoseOverlay: widget.showPoseOverlay,
      showDeveloperMetrics: widget.showDeveloperMetrics,
    );
    if (!mounted) return;
    if (reps != null) {
      Navigator.pop(context, reps);
    } else if (!_isInitializing && !_hasError) {
      await controller?.play();
    }
  }

  @override
  Widget build(BuildContext context) {
    final controller = _controller;

    return Scaffold(
      backgroundColor: const Color(0xFF0F172A),
      appBar: AppBar(
        backgroundColor: const Color(0xFF0F172A),
        elevation: 0,
        title: Text(
          'Tutorial ${exerciseTitle(widget.type).toLowerCase()}',
          style: const TextStyle(
            color: Colors.white,
            fontWeight: FontWeight.w800,
          ),
        ),
        iconTheme: const IconThemeData(color: Colors.white),
      ),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                padding: const EdgeInsets.all(18),
                decoration: BoxDecoration(
                  color: const Color(0xFF1E293B),
                  borderRadius: BorderRadius.circular(22),
                  border: Border.all(color: const Color(0xFF334155)),
                ),
                child: Row(
                  children: [
                    Text(
                      _isSquat ? '🏋️' : '💪',
                      style: const TextStyle(fontSize: 34),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            exerciseTitle(widget.type),
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 18,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          const SizedBox(height: 6),
                          Text(
                            _isSquat
                                ? 'Telefonul în picioare (portret), la 2–3 m, să se vadă tot corpul. '
                                    'Stai drept o secundă pentru calibrare, apoi coboară cu șoldul '
                                    'până aproape de nivelul genunchilor și ridică-te complet.'
                                : 'Telefonul pe jos, în picioare (portret), LATERAL față de tine, la ~2 m. '
                                    'Intră în planșă cu brațele întinse o secundă pentru calibrare, '
                                    'apoi coboară pieptul cu corpul drept și împinge înapoi.',
                            style: const TextStyle(
                              color: Color(0xFF94A3B8),
                              fontSize: 13,
                              height: 1.4,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),
              Expanded(
                child: Container(
                  width: double.infinity,
                  decoration: BoxDecoration(
                    color: const Color(0xFF111827),
                    borderRadius: BorderRadius.circular(24),
                    border: Border.all(color: const Color(0xFF334155)),
                  ),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(24),
                    child: _isInitializing
                        ? const Center(
                            child: CircularProgressIndicator(
                              color: Color(0xFF06B6D4),
                            ),
                          )
                        : _hasError || controller == null
                            ? const Center(
                                child: Padding(
                                  padding: EdgeInsets.all(24),
                                  child: Text(
                                    'Videoclipul nu a putut fi încărcat.',
                                    textAlign: TextAlign.center,
                                    style: TextStyle(
                                      color: Colors.white,
                                      fontSize: 16,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                ),
                              )
                            : Stack(
                                alignment: Alignment.center,
                                children: [
                                  Center(
                                    child: AspectRatio(
                                      aspectRatio: controller.value.aspectRatio,
                                      child: VideoPlayer(controller),
                                    ),
                                  ),
                                  Positioned(
                                    bottom: 16,
                                    right: 16,
                                    child: GestureDetector(
                                      onTap: () {
                                        if (controller.value.isPlaying) {
                                          controller.pause();
                                        } else {
                                          controller.play();
                                        }
                                        setState(() {});
                                      },
                                      child: Container(
                                        width: 52,
                                        height: 52,
                                        decoration: BoxDecoration(
                                          color: const Color(0xCC0F172A),
                                          borderRadius:
                                              BorderRadius.circular(16),
                                          border: Border.all(
                                            color: const Color(0xFF334155),
                                          ),
                                        ),
                                        child: Icon(
                                          controller.value.isPlaying
                                              ? Icons.pause_rounded
                                              : Icons.play_arrow_rounded,
                                          color: Colors.white,
                                          size: 28,
                                        ),
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                  ),
                ),
              ),
              const SizedBox(height: 16),
              SizedBox(
                width: double.infinity,
                child: ElevatedButton(
                  onPressed: _startExercise,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFF06B6D4),
                    foregroundColor: const Color(0xFF0F172A),
                    minimumSize: const Size.fromHeight(56),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(18),
                    ),
                  ),
                  child: const Text(
                    'Începe exercițiul',
                    style: TextStyle(
                      fontWeight: FontWeight.w800,
                      fontSize: 15,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
