import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/theme.dart';
import '../../../core/sync/providers.dart';
import '../../auth/presentation/auth_controller.dart';
import '../../goals/domain/goal.dart';
import '../../review/presentation/review_routes.dart';
import '../domain/weekly_summary.dart';
import 'week_formatting.dart';

/// "Semana" screen displaying Monday-to-Sunday weekly planned vs. real totals
/// across areas and goals (S6, A1, A3, A4).
class WeekScreen extends ConsumerStatefulWidget {
  const WeekScreen({super.key});

  @override
  ConsumerState<WeekScreen> createState() => _WeekScreenState();
}

class _WeekScreenState extends ConsumerState<WeekScreen> {
  late WeekRange _selectedWeek;
  bool _initialized = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_initialized) {
      _selectedWeek = ref.read(currentWeekRangeProvider);
      _initialized = true;
    }
  }

  void _shiftWeek(int delta) {
    setState(() {
      _selectedWeek = _selectedWeek.shiftWeeks(delta);
    });
  }

  void _resetToCurrentWeek(WeekRange currentWeek) {
    setState(() {
      _selectedWeek = currentWeek;
    });
  }

  @override
  Widget build(BuildContext context) {
    ref.watch(syncTriggerProvider);
    final currentWeek = ref.watch(currentWeekRangeProvider);
    final areasAsync = ref.watch(areasStreamProvider);
    final goalsAsync = ref.watch(goalsStreamProvider);
    final blocksAsync = ref.watch(
      weeklyTimeBlocksForWeekProvider(_selectedWeek),
    );
    final entriesAsync = ref.watch(
      weeklyTimeEntriesForWeekProvider(_selectedWeek),
    );

    final hasError =
        areasAsync.hasError ||
        goalsAsync.hasError ||
        blocksAsync.hasError ||
        entriesAsync.hasError;
    final isLoading =
        areasAsync.value == null ||
        goalsAsync.value == null ||
        blocksAsync.value == null ||
        entriesAsync.value == null;

    return Scaffold(
      appBar: AppBar(
        title: const Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.local_fire_department, color: ForgeColors.primary),
            SizedBox(width: 8),
            Text('Semana'),
          ],
        ),
        actions: [
          IconButton(
            tooltip: 'Cerrar sesión',
            icon: const Icon(Icons.logout),
            onPressed: () => ref.read(authControllerProvider.notifier).logout(),
          ),
        ],
      ),
      body: hasError
          ? const Center(
              child: Text(
                'No se pudo cargar el resumen semanal.',
                style: TextStyle(color: ForgeColors.negative),
              ),
            )
          : isLoading
          ? const Center(child: CircularProgressIndicator())
          : _WeekBody(
              selectedWeek: _selectedWeek,
              currentWeek: currentWeek,
              summary: ref.watch(weekSummaryProvider(_selectedWeek)),
              onPreviousWeek: () => _shiftWeek(-1),
              onNextWeek: () => _shiftWeek(1),
              onResetCurrentWeek: () => _resetToCurrentWeek(currentWeek),
            ),
    );
  }
}

class _WeekBody extends StatelessWidget {
  const _WeekBody({
    required this.selectedWeek,
    required this.currentWeek,
    required this.summary,
    required this.onPreviousWeek,
    required this.onNextWeek,
    required this.onResetCurrentWeek,
  });

  final WeekRange selectedWeek;
  final WeekRange currentWeek;
  final WeeklySummary summary;
  final VoidCallback onPreviousWeek;
  final VoidCallback onNextWeek;
  final VoidCallback onResetCurrentWeek;

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
      children: [
        _WeekSelectorHeader(
          selectedWeek: selectedWeek,
          isCurrentWeek: selectedWeek == currentWeek,
          onPreviousWeek: onPreviousWeek,
          onNextWeek: onNextWeek,
          onResetCurrentWeek: onResetCurrentWeek,
        ),
        const SizedBox(height: 16),
        _WeeklySummaryCard(summary: summary),
        const SizedBox(height: 24),
        _ByAreaSection(areas: summary.areas),
        const SizedBox(height: 24),
        _ByGoalSection(
          areas: summary.areas,
          totalGoalsCount: summary.totalGoalsCount,
        ),
        const SizedBox(height: 16),
        Align(
          alignment: Alignment.center,
          child: TextButton(
            key: const ValueKey('start-review'),
            onPressed: () => context.push(reviewPath(selectedWeek.startDate)),
            child: const Text('Revisar semana'),
          ),
        ),
      ],
    );
  }
}

class _WeekSelectorHeader extends StatelessWidget {
  const _WeekSelectorHeader({
    required this.selectedWeek,
    required this.isCurrentWeek,
    required this.onPreviousWeek,
    required this.onNextWeek,
    required this.onResetCurrentWeek,
  });

  final WeekRange selectedWeek;
  final bool isCurrentWeek;
  final VoidCallback onPreviousWeek;
  final VoidCallback onNextWeek;
  final VoidCallback onResetCurrentWeek;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            _NavArrowButton(
              tooltip: 'Semana anterior',
              icon: Icons.chevron_left,
              onPressed: onPreviousWeek,
            ),
            const SizedBox(width: 8),
            _NavArrowButton(
              tooltip: 'Semana siguiente',
              icon: Icons.chevron_right,
              onPressed: onNextWeek,
            ),
            const Spacer(),
            ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 48),
              child: TextButton(
                onPressed: isCurrentWeek ? null : onResetCurrentWeek,
                style: TextButton.styleFrom(
                  backgroundColor: ForgeColors.surfaceHigh,
                  foregroundColor: isCurrentWeek
                      ? ForgeColors.onSurfaceMuted
                      : ForgeColors.primary,
                  disabledForegroundColor: ForgeColors.onSurfaceMuted,
                  shape: const StadiumBorder(),
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                ),
                child: const Text(
                  'Esta semana',
                  style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'BALANCE SEMANAL',
                    style: TextStyle(
                      color: ForgeColors.onSurfaceMuted,
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      letterSpacing: 0.8,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    formatWeekRange(selectedWeek),
                    style: const TextStyle(
                      color: ForgeColors.onSurface,
                      fontSize: 22,
                      fontWeight: FontWeight.w700,
                      fontFeatures: [FontFeature.tabularFigures()],
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
              decoration: BoxDecoration(
                color: ForgeColors.surfaceHigh,
                borderRadius: BorderRadius.circular(999),
              ),
              child: Text(
                'Semana ${selectedWeek.isoWeekNumber}',
                style: const TextStyle(
                  color: ForgeColors.primary,
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  fontFeatures: [FontFeature.tabularFigures()],
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }
}

class _NavArrowButton extends StatelessWidget {
  const _NavArrowButton({
    required this.tooltip,
    required this.icon,
    required this.onPressed,
  });

  final String tooltip;
  final IconData icon;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: ForgeColors.surface,
      shape: const CircleBorder(side: BorderSide(color: ForgeColors.outline)),
      child: IconButton(
        tooltip: tooltip,
        onPressed: onPressed,
        constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
        icon: Icon(icon, color: ForgeColors.onSurface),
      ),
    );
  }
}

class _WeeklySummaryCard extends StatelessWidget {
  const _WeeklySummaryCard({required this.summary});

  final WeeklySummary summary;

  @override
  Widget build(BuildContext context) {
    final targetMet =
        summary.totalTarget > Duration.zero &&
        summary.totalReal >= summary.totalTarget;

    return Container(
      decoration: BoxDecoration(
        color: ForgeColors.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: ForgeColors.outline),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            'PLANIFICADO VS. REAL',
                            style: TextStyle(
                              color: ForgeColors.onSurfaceMuted,
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              letterSpacing: 0.8,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            '${summary.realToPlannedPercent}%',
                            style: const TextStyle(
                              color: ForgeColors.primary,
                              fontSize: 32,
                              fontWeight: FontWeight.w700,
                              height: 1.15,
                              fontFeatures: [FontFeature.tabularFigures()],
                            ),
                          ),
                        ],
                      ),
                    ),
                    Container(
                      width: 48,
                      height: 48,
                      decoration: const BoxDecoration(
                        color: ForgeColors.surfaceHigh,
                        shape: BoxShape.circle,
                      ),
                      child: const Icon(
                        Icons.timelapse,
                        color: ForgeColors.primary,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                _DualProgressBar(
                  height: 10,
                  primaryColor: ForgeColors.primary,
                  primaryRatio: summary.realToPlannedRatio,
                  secondaryRatio: summary.totalPlanned > Duration.zero
                      ? 1.0
                      : 0.0,
                  secondaryColor: ForgeColors.outlineControl.withValues(
                    alpha: 0.45,
                  ),
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        'Real: ${formatForgeDuration(summary.totalReal)}',
                        style: const TextStyle(
                          color: ForgeColors.onSurface,
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                          fontFeatures: [FontFeature.tabularFigures()],
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Flexible(
                      child: Text(
                        'Plan: ${formatForgeDuration(summary.totalPlanned)}',
                        textAlign: TextAlign.end,
                        style: const TextStyle(
                          color: ForgeColors.onSurfaceMuted,
                          fontSize: 14,
                          fontFeatures: [FontFeature.tabularFigures()],
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            color: ForgeColors.surfaceHigh.withValues(alpha: 0.55),
            child: Row(
              children: [
                Icon(
                  targetMet ? Icons.check_circle_outline : Icons.flag_outlined,
                  size: 18,
                  color: targetMet
                      ? ForgeColors.positive
                      : ForgeColors.onSurfaceMuted,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Objetivo sem.: ${formatForgeDuration(summary.totalTarget)}',
                    style: const TextStyle(
                      color: ForgeColors.onSurface,
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      fontFeatures: [FontFeature.tabularFigures()],
                    ),
                  ),
                ),
                Text(
                  summary.totalTarget > Duration.zero
                      ? '${summary.realToTargetPercent}% del objetivo'
                      : 'Sin objetivo',
                  style: TextStyle(
                    color: targetMet
                        ? ForgeColors.positive
                        : ForgeColors.onSurfaceMuted,
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _ByAreaSection extends StatelessWidget {
  const _ByAreaSection({required this.areas});

  final List<AreaWeeklySummary> areas;

  @override
  Widget build(BuildContext context) {
    final countLabel = areas.length == 1 ? '1 área' : '${areas.length} áreas';

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _SectionHeader(title: 'POR ÁREA', trailing: countLabel),
        const SizedBox(height: 8),
        if (areas.isEmpty)
          const _EmptySectionCard(message: 'No tienes áreas activas.')
        else
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: ForgeColors.surface,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: ForgeColors.outline),
            ),
            child: Column(
              children: [
                for (var i = 0; i < areas.length; i++) ...[
                  _AreaSummaryRow(summary: areas[i]),
                  if (i < areas.length - 1) const SizedBox(height: 16),
                ],
              ],
            ),
          ),
      ],
    );
  }
}

class _AreaSummaryRow extends StatelessWidget {
  const _AreaSummaryRow({required this.summary});

  final AreaWeeklySummary summary;

  @override
  Widget build(BuildContext context) {
    final areaColor = parseForgeHexColor(summary.area.color);
    final targetMet =
        summary.target > Duration.zero && summary.real >= summary.target;
    final realLabel = formatForgeDuration(summary.real);
    final targetLabel = formatForgeDuration(summary.target);
    final plannedLabel = formatForgeDuration(summary.planned);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.only(top: 5),
              child: Container(
                width: 12,
                height: 12,
                decoration: BoxDecoration(
                  color: areaColor,
                  shape: BoxShape.circle,
                ),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              flex: 3,
              child: Text(
                summary.area.name,
                style: const TextStyle(
                  color: ForgeColors.onSurface,
                  fontSize: 15,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
            const SizedBox(width: 8),
            Flexible(
              flex: 4,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  if (targetMet) ...[
                    const Icon(
                      Icons.check,
                      size: 16,
                      color: ForgeColors.positive,
                    ),
                    const SizedBox(width: 4),
                  ],
                  Flexible(
                    child: Text(
                      '$realLabel / $targetLabel obj',
                      textAlign: TextAlign.end,
                      style: TextStyle(
                        color: targetMet
                            ? ForgeColors.positive
                            : ForgeColors.onSurface,
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        _DualProgressBar(
          height: 6,
          primaryColor: areaColor,
          primaryRatio: summary.realToTargetRatio,
          secondaryRatio: summary.plannedToTargetRatio,
          secondaryColor: areaColor.withValues(alpha: 0.28),
        ),
        const SizedBox(height: 6),
        Row(
          children: [
            Expanded(
              child: Text(
                'Planificado: $plannedLabel',
                style: const TextStyle(
                  color: ForgeColors.onSurfaceMuted,
                  fontSize: 12,
                  fontFeatures: [FontFeature.tabularFigures()],
                ),
              ),
            ),
            const SizedBox(width: 8),
            Flexible(
              child: Text(
                targetMet
                    ? '${summary.realToTargetPercent}% cumplido'
                    : '${summary.realToTargetPercent}%',
                textAlign: TextAlign.end,
                style: TextStyle(
                  color: targetMet
                      ? ForgeColors.positive
                      : ForgeColors.onSurfaceMuted,
                  fontSize: 12,
                  fontWeight: targetMet ? FontWeight.w600 : FontWeight.w500,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }
}

class _ByGoalSection extends StatelessWidget {
  const _ByGoalSection({required this.areas, required this.totalGoalsCount});

  final List<AreaWeeklySummary> areas;
  final int totalGoalsCount;

  @override
  Widget build(BuildContext context) {
    final areasWithGoals = areas.where((a) => a.goals.isNotEmpty).toList();
    final countLabel = totalGoalsCount == 1
        ? '1 meta'
        : '$totalGoalsCount metas';

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _SectionHeader(title: 'POR META', trailing: countLabel),
        const SizedBox(height: 8),
        if (areasWithGoals.isEmpty)
          const _EmptySectionCard(
            message: 'No hay metas activas ni registros en esta semana.',
          )
        else
          for (var i = 0; i < areasWithGoals.length; i++) ...[
            _AreaGoalsGroup(areaSummary: areasWithGoals[i]),
            if (i < areasWithGoals.length - 1) const SizedBox(height: 16),
          ],
      ],
    );
  }
}

class _AreaGoalsGroup extends StatelessWidget {
  const _AreaGoalsGroup({required this.areaSummary});

  final AreaWeeklySummary areaSummary;

  @override
  Widget build(BuildContext context) {
    final areaColor = parseForgeHexColor(areaSummary.area.color);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            CircleAvatar(radius: 5, backgroundColor: areaColor),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                areaSummary.area.name.toUpperCase(),
                style: const TextStyle(
                  color: ForgeColors.onSurfaceMuted,
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 0.8,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        for (var i = 0; i < areaSummary.goals.length; i++) ...[
          _GoalWeeklyCard(
            goalSummary: areaSummary.goals[i],
            areaColor: areaColor,
          ),
          if (i < areaSummary.goals.length - 1) const SizedBox(height: 10),
        ],
      ],
    );
  }
}

class _GoalWeeklyCard extends StatelessWidget {
  const _GoalWeeklyCard({required this.goalSummary, required this.areaColor});

  final GoalWeeklySummary goalSummary;
  final Color areaColor;

  @override
  Widget build(BuildContext context) {
    final isCompleted = goalSummary.goal.status == GoalStatus.completed;
    final targetMet =
        goalSummary.target > Duration.zero &&
        goalSummary.real >= goalSummary.target;
    final barColor = isCompleted || targetMet
        ? ForgeColors.positive
        : areaColor;

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: ForgeColors.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: ForgeColors.outline),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                flex: 3,
                child: Text(
                  goalSummary.goal.title,
                  style: const TextStyle(
                    color: ForgeColors.onSurface,
                    fontSize: 16,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Flexible(
                flex: 2,
                child: Text(
                  'Meta sem: ${formatForgeDuration(goalSummary.target)}',
                  textAlign: TextAlign.end,
                  style: const TextStyle(
                    color: ForgeColors.onSurfaceMuted,
                    fontSize: 12,
                    fontWeight: FontWeight.w500,
                    fontFeatures: [FontFeature.tabularFigures()],
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          _DualProgressBar(
            height: 6,
            primaryColor: barColor,
            primaryRatio: goalSummary.realToTargetRatio,
            secondaryRatio: goalSummary.plannedToTargetRatio,
            secondaryColor: areaColor.withValues(alpha: 0.28),
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: Text(
                  'Real: ${formatForgeDuration(goalSummary.real)}',
                  style: const TextStyle(
                    color: ForgeColors.onSurface,
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    fontFeatures: [FontFeature.tabularFigures()],
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Flexible(
                child: Text(
                  'Plan: ${formatForgeDuration(goalSummary.planned)}',
                  textAlign: TextAlign.end,
                  style: const TextStyle(
                    color: ForgeColors.onSurfaceMuted,
                    fontSize: 14,
                    fontFeatures: [FontFeature.tabularFigures()],
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _SectionHeader extends StatelessWidget {
  const _SectionHeader({required this.title, required this.trailing});

  final String title;
  final String trailing;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 4),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(
            title,
            style: const TextStyle(
              color: ForgeColors.onSurfaceMuted,
              fontSize: 12,
              fontWeight: FontWeight.w600,
              letterSpacing: 0.8,
            ),
          ),
          Text(
            trailing,
            style: const TextStyle(
              color: ForgeColors.onSurfaceMuted,
              fontSize: 12,
              fontFeatures: [FontFeature.tabularFigures()],
            ),
          ),
        ],
      ),
    );
  }
}

class _EmptySectionCard extends StatelessWidget {
  const _EmptySectionCard({required this.message});

  final String message;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: ForgeColors.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: ForgeColors.outline),
      ),
      child: Text(
        message,
        style: const TextStyle(color: ForgeColors.onSurfaceMuted, fontSize: 14),
      ),
    );
  }
}

class _DualProgressBar extends StatelessWidget {
  const _DualProgressBar({
    required this.height,
    required this.primaryColor,
    required this.primaryRatio,
    required this.secondaryRatio,
    required this.secondaryColor,
  });

  final double height;
  final Color primaryColor;
  final double primaryRatio;
  final double secondaryRatio;
  final Color secondaryColor;

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(999),
      child: SizedBox(
        height: height,
        child: Stack(
          fit: StackFit.expand,
          children: [
            const ColoredBox(color: ForgeColors.surfaceHigh),
            if (secondaryRatio > 0)
              FractionallySizedBox(
                alignment: Alignment.centerLeft,
                widthFactor: secondaryRatio.clamp(0.0, 1.0),
                child: ColoredBox(color: secondaryColor),
              ),
            if (primaryRatio > 0)
              FractionallySizedBox(
                alignment: Alignment.centerLeft,
                widthFactor: primaryRatio.clamp(0.0, 1.0),
                child: ColoredBox(color: primaryColor),
              ),
          ],
        ),
      ),
    );
  }
}
