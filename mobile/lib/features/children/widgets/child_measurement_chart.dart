import 'package:fl_chart/fl_chart.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/theme/app_colors.dart';
import '../../../app/theme/app_typography.dart';
import '../../../core/utils/date_age_utils.dart';
import '../../../core/widgets/nt_cards.dart';
import '../../../core/widgets/nt_inputs.dart';
import '../../../shared/models/child_registry_models.dart';

enum _TrendMetric { weight, height, muac }

/// Figma-styled `fl_chart` measurement trend card for Child Profile (Phase 3).
class ChildMeasurementChartCard extends StatefulWidget {
  const ChildMeasurementChartCard({super.key, required this.screenings});

  final List<ScreeningHistoryItem> screenings;

  @override
  State<ChildMeasurementChartCard> createState() =>
      _ChildMeasurementChartCardState();
}

class _ChildMeasurementChartCardState extends State<ChildMeasurementChartCard> {
  _TrendMetric _metric = _TrendMetric.weight;

  @override
  Widget build(BuildContext context) {
    final ordered = widget.screenings.reversed.toList();
    final points = <({String label, double value})>[];
    for (final s in ordered) {
      final v = switch (_metric) {
        _TrendMetric.weight => s.weightKg,
        _TrendMetric.height => s.heightCm,
        _TrendMetric.muac => s.muacCm,
      };
      if (v != null) {
        points.add((label: formatMonthYear(s.screeningDate), value: v));
      }
    }

    final unit = switch (_metric) {
      _TrendMetric.weight => 'kg',
      _TrendMetric.height => 'cm',
      _TrendMetric.muac => 'cm',
    };

    return NtCard(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Expanded(
                child: Text('Measurement trends', style: AppTypography.bodyBold),
              ),
              Text(unit, style: AppTypography.captionBold),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              NtFilterChip(
                label: 'Weight',
                selected: _metric == _TrendMetric.weight,
                onTap: () => setState(() => _metric = _TrendMetric.weight),
              ),
              const SizedBox(width: 8),
              NtFilterChip(
                label: 'Height',
                selected: _metric == _TrendMetric.height,
                onTap: () => setState(() => _metric = _TrendMetric.height),
              ),
              const SizedBox(width: 8),
              NtFilterChip(
                label: 'MUAC',
                selected: _metric == _TrendMetric.muac,
                onTap: () => setState(() => _metric = _TrendMetric.muac),
              ),
            ],
          ),
          const SizedBox(height: 14),
          if (points.length < 2)
            Text(
              points.isEmpty
                  ? 'No recorded values for this measurement yet.'
                  : 'Single point recorded (${points.first.value} $unit · ${points.first.label}). Add a follow-up visit to plot a trend.',
              style: AppTypography.caption,
            )
          else
            SizedBox(
              height: 150,
              child: LineChart(
                LineChartData(
                  gridData: FlGridData(
                    drawVerticalLine: false,
                    getDrawingHorizontalLine: (_) => const FlLine(
                      color: AppColors.border,
                      strokeWidth: 1,
                    ),
                  ),
                  borderData: FlBorderData(show: false),
                  titlesData: FlTitlesData(
                    topTitles: const AxisTitles(
                      sideTitles: SideTitles(showTitles: false),
                    ),
                    rightTitles: const AxisTitles(
                      sideTitles: SideTitles(showTitles: false),
                    ),
                    leftTitles: AxisTitles(
                      sideTitles: SideTitles(
                        showTitles: true,
                        reservedSize: 38,
                        getTitlesWidget: (v, _) => Text(
                          v.toStringAsFixed(0),
                          style: AppTypography.caption.copyWith(fontSize: 10),
                        ),
                      ),
                    ),
                    bottomTitles: AxisTitles(
                      sideTitles: SideTitles(
                        showTitles: true,
                        interval: 1,
                        getTitlesWidget: (v, _) {
                          final idx = v.round();
                          if (idx < 0 || idx >= points.length) {
                            return const SizedBox.shrink();
                          }
                          return Padding(
                            padding: const EdgeInsets.only(top: 4),
                            child: Text(
                              points[idx].label,
                              style: AppTypography.caption.copyWith(
                                fontSize: 10,
                              ),
                            ),
                          );
                        },
                      ),
                    ),
                  ),
                  lineBarsData: [
                    LineChartBarData(
                      spots: [
                        for (var i = 0; i < points.length; i++)
                          FlSpot(i.toDouble(), points[i].value),
                      ],
                      isCurved: false,
                      color: AppColors.primary,
                      barWidth: 2.5,
                      dotData: const FlDotData(show: true),
                      belowBarData: BarAreaData(
                        show: true,
                        color: AppColors.primaryContainer.withValues(alpha: 0.6),
                      ),
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
}
