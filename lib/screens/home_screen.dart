import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../services/exercise_counter.dart' show ExerciseType;
import '../widgets/liquid_glass_button.dart';
import 'exercise_tutorial_screen.dart';
import 'workout/workout_base_screen.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  static const _accent = Color(0xFF3AE4DA);
  static const _overlayKey = 'exercise_overlay_enabled';
  static const _metricsKey = 'developer_metrics_enabled';
  static const _targetKey = 'session_target';
  static String _totalKey(ExerciseType t) => 'total_${t.name}';

  final Map<ExerciseType, int> _totals = {ExerciseType.squat: 0, ExerciseType.pushup: 0};
  int _target = 5;
  bool _showOverlay = true;
  bool _showDeveloperMetrics = false;
  bool _sessionInProgress = false;
  bool _useLiquidGlass = false;
  bool _loaded = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final glass = await supportsLiquidGlass();
    final prefs = await SharedPreferences.getInstance();
    if (!mounted) return;
    setState(() {
      _useLiquidGlass = glass;
      for (final t in ExerciseType.values) {
        _totals[t] = prefs.getInt(_totalKey(t)) ?? 0;
      }
      _target = prefs.getInt(_targetKey) ?? 5;
      _showOverlay = prefs.getBool(_overlayKey) ?? true;
      _showDeveloperMetrics = prefs.getBool(_metricsKey) ?? false;
      _loaded = true;
    });
  }

  Future<void> _openSession(ExerciseType type, {required bool tutorial}) async {
    if (_sessionInProgress) return;
    setState(() => _sessionInProgress = true);
    try {
      final navigator = Navigator.of(context);
      final reps = tutorial
          ? await navigator.push<int>(
              MaterialPageRoute(
                builder: (_) => ExerciseTutorialScreen(
                  type: type,
                  target: _target,
                  showPoseOverlay: _showOverlay,
                  showDeveloperMetrics: _showDeveloperMetrics,
                ),
              ),
            )
          : await openWorkout(
              context,
              type: type,
              target: _target,
              showPoseOverlay: _showOverlay,
              showDeveloperMetrics: _showDeveloperMetrics,
            );
      if (reps == null || reps <= 0) return;

      final prefs = await SharedPreferences.getInstance();
      final total = (_totals[type] ?? 0) + reps;
      await prefs.setInt(_totalKey(type), total);
      if (mounted) setState(() => _totals[type] = total);
    } finally {
      if (mounted) setState(() => _sessionInProgress = false);
    }
  }

  Future<void> _setBool(String key, bool value) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(key, value);
  }

  Future<void> _setTarget(int value) async {
    setState(() => _target = value.clamp(1, 30));
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt(_targetKey, _target);
  }

  Widget _exerciseCard(ExerciseType type, String emoji, String subtitle) {
    final title = exerciseTitle(type);
    final onStart = _sessionInProgress ? null : () => _openSession(type, tutorial: false);
    final onTutorial = _sessionInProgress ? null : () => _openSession(type, tutorial: true);
    return Container(
      margin: const EdgeInsets.only(bottom: 16),
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: const Color(0xFF17263A),
        gradient: _useLiquidGlass
            ? const LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [Color(0xFF173A48), Color(0xFF202941)],
              )
            : null,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: const Color(0xFF2B4759)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Text(emoji, style: const TextStyle(fontSize: 30)),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
                    const SizedBox(height: 2),
                    Text(subtitle, style: const TextStyle(color: Color(0xFF94A3B8), fontSize: 13)),
                  ],
                ),
              ),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(
                    '${_totals[type] ?? 0}',
                    style: const TextStyle(color: _accent, fontSize: 24, fontWeight: FontWeight.w800),
                  ),
                  const Text('total', style: TextStyle(color: Color(0xFF94A3B8), fontSize: 11)),
                ],
              ),
            ],
          ),
          const SizedBox(height: 16),
          if (_useLiquidGlass)
            LiquidGlassButton(label: 'Start', symbol: 'play.fill', prominent: true, onPressed: onStart)
          else
            FilledButton.icon(
              onPressed: onStart,
              style: FilledButton.styleFrom(
                backgroundColor: _accent,
                foregroundColor: const Color(0xFF082624),
                minimumSize: const Size.fromHeight(50),
              ),
              icon: const Icon(Icons.play_arrow_rounded),
              label: const Text('Start'),
            ),
          const SizedBox(height: 8),
          if (_useLiquidGlass)
            LiquidGlassButton(label: 'Tutorial', symbol: 'play.rectangle', onPressed: onTutorial)
          else
            OutlinedButton.icon(
              onPressed: onTutorial,
              icon: const Icon(Icons.ondemand_video_rounded),
              label: const Text('Tutorial'),
            ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(
        toolbarHeight: 76,
        title: Image.asset(
          'assets/images/logo.png',
          height: 55,
          width: 150,
          fit: BoxFit.contain,
          semanticLabel: 'ACIO',
        ),
      ),
      body: SafeArea(
        child: !_loaded
            ? const Center(child: CircularProgressIndicator())
            : ListView(
                padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
                children: [
                  Text(
                    'Antrenament',
                    style: Theme.of(context).textTheme.displaySmall?.copyWith(
                          fontWeight: FontWeight.w800,
                          letterSpacing: -1.5,
                        ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    'Camera numără doar repetările făcute corect.',
                    style: TextStyle(color: colors.onSurfaceVariant),
                  ),
                  const SizedBox(height: 20),
                  _exerciseCard(ExerciseType.squat, '🏋️', 'Telefonul în față sau lateral'),
                  _exerciseCard(ExerciseType.pushup, '💪', 'Telefonul pe jos, lateral'),
                  ListTile(
                    contentPadding: const EdgeInsets.symmetric(horizontal: 4),
                    leading: const Icon(Icons.flag_outlined),
                    title: const Text('Repetări pe sesiune'),
                    trailing: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        IconButton(
                          onPressed: _target > 1 ? () => _setTarget(_target - 1) : null,
                          icon: const Icon(Icons.remove_circle_outline),
                        ),
                        Text('$_target', style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
                        IconButton(
                          onPressed: _target < 30 ? () => _setTarget(_target + 1) : null,
                          icon: const Icon(Icons.add_circle_outline),
                        ),
                      ],
                    ),
                  ),
                  const Divider(),
                  SwitchListTile(
                    contentPadding: const EdgeInsets.symmetric(horizontal: 4),
                    title: const Text('Afișează scheletul'),
                    secondary: const Icon(Icons.accessibility_new_rounded),
                    value: _showOverlay,
                    onChanged: (v) {
                      setState(() => _showOverlay = v);
                      _setBool(_overlayKey, v);
                    },
                  ),
                  SwitchListTile(
                    contentPadding: const EdgeInsets.symmetric(horizontal: 4),
                    title: const Text('Developer metrics'),
                    subtitle: const Text('Comparație cu numărătorul vechi + precizie/recall'),
                    secondary: const Icon(Icons.monitor_heart_outlined),
                    value: _showDeveloperMetrics,
                    onChanged: (v) {
                      setState(() => _showDeveloperMetrics = v);
                      _setBool(_metricsKey, v);
                    },
                  ),
                ],
              ),
      ),
    );
  }
}
