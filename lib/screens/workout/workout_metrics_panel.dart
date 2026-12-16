import 'package:flutter/material.dart';

import 'workout_metrics.dart';

const _textShadows = [
  Shadow(color: Colors.black, blurRadius: 5),
  Shadow(color: Colors.black, blurRadius: 2, offset: Offset(0, 1)),
];
const _accent = Color(0xFF9DFFF3);

class WorkoutMetricsPanel extends StatefulWidget {
  const WorkoutMetricsPanel({super.key, required this.metrics});

  final WorkoutMetrics metrics;

  @override
  State<WorkoutMetricsPanel> createState() => _WorkoutMetricsPanelState();
}

class _WorkoutMetricsPanelState extends State<WorkoutMetricsPanel> {
  int? _reviewIndex;

  String _degrees(double? angle) => angle == null ? '—' : '${angle.round()}°';
  String _percent(int? value) => value == null ? '—' : '$value%';

  @override
  Widget build(BuildContext context) {
    final metrics = widget.metrics;
    return ListenableBuilder(
      listenable: metrics,
      builder: (context, _) {
        final reps = metrics.accepted;
        final reviews = metrics.reviews;
        final index = reps.isEmpty ? null : (_reviewIndex ?? reps.length - 1).clamp(0, reps.length - 1);
        final rep = index == null ? null : reps[index];
        final review = index == null ? null : reviews[index];
        final ratio = metrics.ratio;
        final descent = ratio == null ? '—' : '${((1 - ratio) * 100).round()}%';
        final usablePct = metrics.samples == 0 ? 0 : (100 * metrics.usablePoses / metrics.samples).round();

        return Material(
          color: const Color(0xA6142235),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
            side: const BorderSide(color: Color(0x554F718A)),
          ),
          clipBehavior: Clip.antiAlias,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(8, 8, 8, 4),
            child: DefaultTextStyle(
              style: const TextStyle(
                color: Colors.white,
                fontSize: 11,
                fontWeight: FontWeight.w500,
                height: 1.12,
                shadows: _textShadows,
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerLeft,
                    child: Text(
                      'Developer metrics  ·  ${metrics.phase}  ·  ${metrics.view ?? 'corp incomplet'}',
                      style: const TextStyle(
                        color: _accent,
                        fontSize: 13,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                  const SizedBox(height: 5),
                  _MetricRow([
                    ('Unghi articulație', _degrees(metrics.jointAngle)),
                    ('Coborâre', descent),
                    ('FPS cameră', metrics.cameraFps.toStringAsFixed(0)),
                    ('Răspuns ML', '${metrics.averageLatencyMs.round()} ms'),
                  ]),
                  _MetricRow([
                    ('Valide (nou)', '${metrics.validReps}'),
                    ('Respinse', '${metrics.rejected}'),
                    ('Baseline (doar unghi)', '${metrics.baselineReps}'),
                    ('Corp vizibil', '$usablePct%'),
                  ]),
                  Text(
                    'Ultima respinsă: ${metrics.lastRejectReason ?? '—'}',
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 10),
                  ),
                  const SizedBox(height: 5),
                  _MetricRow([
                    ('Corecte', '${metrics.correct}'),
                    ('False', '${metrics.falsePositives}'),
                    ('Ratate', '${metrics.missed}'),
                    ('Neverificate', '${metrics.pending}'),
                  ]),
                  Text(
                    'Precizie ${_percent(metrics.precisionPercent)}   ·   Recall ${_percent(metrics.recallPercent)}',
                    style: const TextStyle(color: _accent),
                  ),
                  Row(
                    children: [
                      _MetricsAction(
                        label: '‹',
                        tooltip: 'Repetarea anterioară',
                        onPressed: index != null && index > 0 ? () => setState(() => _reviewIndex = index - 1) : null,
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          index == null
                              ? 'Nicio repetare de verificat'
                              : 'Rep. ${index + 1}/${reps.length}  ·  '
                                  '${rep!.depthPercent}% · ${_degrees(rep.bottomAngle >= 180 ? null : rep.bottomAngle)}  ·  '
                                  '${switch (review!) {
                                  RepReview.pending => "Neverificată",
                                  RepReview.correct => "Corectă",
                                  RepReview.falsePositive => "Falsă",
                                }}',
                          textAlign: TextAlign.center,
                        ),
                      ),
                      const SizedBox(width: 6),
                      _MetricsAction(
                        label: '›',
                        tooltip: 'Repetarea următoare',
                        onPressed: index != null && index < reps.length - 1
                            ? () => setState(() => _reviewIndex = index + 1)
                            : null,
                      ),
                    ],
                  ),
                  Row(
                    children: [
                      Expanded(
                        child: _MetricsAction(
                          label: 'Corectă',
                          selected: review == RepReview.correct,
                          onPressed: index == null
                              ? null
                              : () => metrics.reviewRep(
                                    index,
                                    review == RepReview.correct ? RepReview.pending : RepReview.correct,
                                  ),
                        ),
                      ),
                      Expanded(
                        child: _MetricsAction(
                          label: 'Falsă',
                          selected: review == RepReview.falsePositive,
                          onPressed: index == null
                              ? null
                              : () => metrics.reviewRep(
                                    index,
                                    review == RepReview.falsePositive ? RepReview.pending : RepReview.falsePositive,
                                  ),
                        ),
                      ),
                      Expanded(
                        child: _MetricsAction(
                          label: '+ Ratată',
                          onPressed: () => metrics.changeMissed(1),
                        ),
                      ),
                      Expanded(
                        child: _MetricsAction(
                          label: '− Ratată',
                          onPressed: metrics.missed == 0 ? null : () => metrics.changeMissed(-1),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

class _MetricRow extends StatelessWidget {
  const _MetricRow(this.values);

  final List<(String, String)> values;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: Row(
        children: [
          for (final (label, value) in values)
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerLeft,
                    child: Text(label),
                  ),
                  Text(
                    value,
                    style: const TextStyle(
                        fontSize: 13, fontWeight: FontWeight.w800),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

class _MetricsAction extends StatelessWidget {
  const _MetricsAction({
    required this.label,
    required this.onPressed,
    this.selected = false,
    this.tooltip,
  });

  final String label;
  final VoidCallback? onPressed;
  final bool selected;
  final String? tooltip;

  @override
  Widget build(BuildContext context) {
    final button = TextButton(
      onPressed: onPressed,
      style: TextButton.styleFrom(
        foregroundColor: selected ? _accent : Colors.white,
        disabledForegroundColor: Colors.white60,
        minimumSize: const Size(44, 44),
        padding: const EdgeInsets.symmetric(horizontal: 2),
        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        textStyle: TextStyle(
          fontSize: 11,
          fontWeight: selected ? FontWeight.w900 : FontWeight.w600,
          shadows: _textShadows,
        ),
      ),
      child: Text(label, maxLines: 1),
    );
    return tooltip == null ? button : Tooltip(message: tooltip!, child: button);
  }
}
