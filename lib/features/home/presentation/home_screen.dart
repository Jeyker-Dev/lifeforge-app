import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/theme.dart';
import '../../../core/sync/providers.dart';
import '../../areas/domain/area.dart';
import '../../areas/presentation/areas_screen.dart';
import '../../auth/presentation/auth_controller.dart';
import '../../day/domain/time_block.dart';
import '../../day/presentation/day_formatting.dart';
import '../../day/presentation/day_timeline_item.dart';
import '../../day/presentation/time_block_form_screen.dart';
import '../../goals/domain/goal.dart';
import '../../tracking/domain/running_timer.dart';
import '../../tracking/domain/time_entry.dart';
import '../../tracking/presentation/active_timer_banner.dart';
import '../../tracking/presentation/end_time_adjust_dialog.dart';
import '../../tracking/presentation/log_time_sheet.dart';
import '../../tracking/presentation/time_entry_card.dart';
import '../../tracking/presentation/tracking_formatting.dart';
import 'area_ring_card.dart';

/// "Hoy" screen showing the day's forged time, planned timeline, local
/// stopwatch, and immutable time entries.
class HomeScreen extends ConsumerStatefulWidget {
  const HomeScreen({super.key});

  @override
  ConsumerState<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends ConsumerState<HomeScreen> {
  late DateTime _selectedDate;
  bool _initialized = false;
  Timer? _ticker;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_initialized) {
      _selectedDate = normalizeLocalDate(ref.read(todayDateProvider));
      _initialized = true;
    }
  }

  @override
  void dispose() {
    _ticker?.cancel();
    super.dispose();
  }

  void _syncTicker(bool running) {
    if (running && _ticker == null) {
      _ticker = Timer.periodic(const Duration(seconds: 1), (_) {
        if (mounted) setState(() {});
      });
    } else if (!running && _ticker != null) {
      _ticker?.cancel();
      _ticker = null;
    }
  }

  void _shiftDay(int delta) {
    setState(() {
      _selectedDate = DateTime(
        _selectedDate.year,
        _selectedDate.month,
        _selectedDate.day + delta,
      );
    });
  }

  Future<void> _pickDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _selectedDate,
      firstDate: DateTime(_selectedDate.year - 2),
      lastDate: DateTime(_selectedDate.year + 5),
    );
    if (picked != null) {
      setState(() => _selectedDate = normalizeLocalDate(picked));
    }
  }

  void _openAreas() {
    final router = GoRouter.maybeOf(context);
    if (router != null) {
      router.push('/areas');
    } else {
      Navigator.of(context).push<void>(
        MaterialPageRoute<void>(builder: (context) => const AreasScreen()),
      );
    }
  }

  Future<void> _openBlockForm({TimeBlock? block}) async {
    await Navigator.of(context).push<bool>(
      MaterialPageRoute<bool>(
        fullscreenDialog: true,
        builder: (context) =>
            TimeBlockFormScreen(initialDate: _selectedDate, block: block),
      ),
    );
  }

  Future<void> _openLogTimeSheet() async {
    await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      backgroundColor: ForgeColors.surfaceHigh,
      builder: (context) => LogTimeSheet(date: _selectedDate),
    );
  }

  Future<void> _startBlockTimer(TimeBlock block) async {
    try {
      await ref
          .read(runningTimerRepositoryProvider)
          .start(goalId: block.goalId, blockId: block.id);
    } on RunningTimerAlreadyActiveException {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Ya hay un cronómetro en curso.')),
      );
    }
  }

  Future<void> _stopActiveTimer(
    RunningTimer timer,
    TimeBlock? linkedBlock,
  ) async {
    final nowUtc = ref.read(nowUtcProvider)();
    final effectiveEnd = nowUtc.isAfter(timer.startedAt.toUtc())
        ? nowUtc
        : timer.startedAt.toUtc().add(const Duration(seconds: 1));

    var chosenEnd = effectiveEnd;
    if (needsEndTimeAdjustment(
      startedAt: timer.startedAt,
      endedAt: effectiveEnd,
      block: linkedBlock,
    )) {
      final adjusted = await showEndTimeAdjustDialog(
        context,
        startedAt: timer.startedAt,
        proposedEndAt: effectiveEnd,
        block: linkedBlock,
      );
      if (adjusted == null || !mounted) return;
      chosenEnd = adjusted;
    }

    final completed = await ref
        .read(runningTimerRepositoryProvider)
        .stop(endedAt: chosenEnd);
    await ref
        .read(timeEntryRepositoryProvider)
        .create(
          startedAt: completed.startedAt,
          endedAt: completed.endedAt,
          goalId: completed.goalId,
          blockId: completed.blockId,
        );
  }

  Future<void> _confirmAndDeleteBlock(TimeBlock block) async {
    final confirmed = await _confirmDelete(
      title: 'Eliminar bloque',
      message: '¿Quieres eliminar "${block.title}"?',
    );
    if (!confirmed) return;
    await ref.read(timeBlockRepositoryProvider).delete(block.id);
  }

  Future<void> _confirmAndDeleteEntry(TimeEntry entry) async {
    final confirmed = await _confirmDelete(
      title: 'Eliminar registro',
      message:
          '¿Quieres eliminar este registro de tiempo? Los registros no se editan, pero puedes cargar uno nuevo.',
    );
    if (!confirmed) return;
    await ref.read(timeEntryRepositoryProvider).delete(entry.id);
  }

  Future<bool> _confirmDelete({
    required String title,
    required String message,
  }) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: ForgeColors.surfaceHigh,
        title: Text(
          title,
          style: const TextStyle(color: ForgeColors.onSurface),
        ),
        content: Text(
          message,
          style: const TextStyle(color: ForgeColors.onSurfaceMuted),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text(
              'Cancelar',
              style: TextStyle(color: ForgeColors.onSurfaceMuted),
            ),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: ForgeColors.negative,
              foregroundColor: ForgeColors.onPrimary,
            ),
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Eliminar'),
          ),
        ],
      ),
    );
    return confirmed == true;
  }

  Future<void> _copyFromAnotherDay() async {
    final sourceDate = await showDatePicker(
      context: context,
      initialDate: DateTime(
        _selectedDate.year,
        _selectedDate.month,
        _selectedDate.day - 1,
      ),
      firstDate: DateTime(_selectedDate.year - 2),
      lastDate: DateTime(_selectedDate.year + 5),
      helpText: 'Elige el día a copiar',
    );
    if (sourceDate == null || !mounted) return;

    try {
      final copied = await ref
          .read(timeBlockRepositoryProvider)
          .copyDay(sourceDate: sourceDate, targetDate: _selectedDate);
      if (!mounted) return;
      final message = copied.isEmpty
          ? 'El día elegido no tiene bloques para copiar.'
          : copied.length == 1
          ? 'Se copió 1 bloque.'
          : 'Se copiaron ${copied.length} bloques.';
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(message)));
    } on TimeBlockCopyConflictException catch (error) {
      if (!mounted) return;
      await showDialog<void>(
        context: context,
        builder: (context) => AlertDialog(
          backgroundColor: ForgeColors.surfaceHigh,
          title: const Text(
            'No se pudo copiar el día',
            style: TextStyle(color: ForgeColors.onSurface),
          ),
          content: Text(
            timeBlockCopyConflictMessage(error),
            style: const TextStyle(color: ForgeColors.onSurfaceMuted),
          ),
          actions: [
            FilledButton(
              onPressed: () => Navigator.of(context).pop(),
              child: const Text('Entendido'),
            ),
          ],
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    ref.watch(syncTriggerProvider);
    final today = normalizeLocalDate(ref.watch(todayDateProvider));
    final nowUtc = ref.watch(nowUtcProvider)();
    final activeTimer = ref.watch(activeTimerStreamProvider).value;
    _syncTicker(activeTimer != null);

    final blocksAsync = ref.watch(
      timeBlocksByDateStreamProvider(_selectedDate),
    );
    final selectedEntries =
        ref.watch(timeEntriesByDateStreamProvider(_selectedDate)).value ??
        const <TimeEntry>[];
    final todayEntries =
        ref.watch(timeEntriesByDateStreamProvider(today)).value ??
        const <TimeEntry>[];
    final areas = ref.watch(areasStreamProvider).value ?? const <Area>[];
    final goals = ref.watch(goalsStreamProvider).value ?? const <Goal>[];
    final weekSummary = ref.watch(currentWeekSummaryProvider);

    final areaById = {for (final a in areas) a.id: a};
    final goalById = {for (final g in goals) g.id: g};
    final blocks = blocksAsync.value ?? const <TimeBlock>[];
    final blockById = {for (final b in blocks) b.id: b};

    TimeBlock? timerLinkedBlock;
    if (activeTimer?.blockId != null) {
      timerLinkedBlock = blockById[activeTimer!.blockId!];
      if (timerLinkedBlock == null) {
        final timerDayBlocks =
            ref
                .watch(
                  timeBlocksByDateStreamProvider(
                    normalizeLocalDate(activeTimer.startedAt.toLocal()),
                  ),
                )
                .value ??
            const <TimeBlock>[];
        timerLinkedBlock = timerDayBlocks
            .where((b) => b.id == activeTimer.blockId)
            .firstOrNull;
      }
    }

    final showTopTimerBanner =
        activeTimer != null &&
        (activeTimer.blockId == null ||
            !blocks.any((b) => b.id == activeTimer.blockId));

    return Scaffold(
      appBar: AppBar(
        title: const Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.local_fire_department, color: ForgeColors.primary),
            SizedBox(width: 8),
            Text('Hoy'),
          ],
        ),
        actions: [
          IconButton(
            tooltip: 'Áreas',
            icon: const Icon(Icons.layers_outlined),
            onPressed: _openAreas,
          ),
          IconButton(
            tooltip: 'Cerrar sesión',
            icon: const Icon(Icons.logout),
            onPressed: () => ref.read(authControllerProvider.notifier).logout(),
          ),
        ],
      ),
      body: CustomScrollView(
        slivers: [
          SliverToBoxAdapter(
            child: _DayHeaderBar(
              selectedDate: _selectedDate,
              today: today,
              onPrevious: () => _shiftDay(-1),
              onNext: () => _shiftDay(1),
              onPickDate: _pickDate,
              onResetToday: () => setState(() => _selectedDate = today),
            ),
          ),
          SliverToBoxAdapter(
            child: _ForgedSummaryPill(text: formatForgedToday(todayEntries)),
          ),
          if (weekSummary.areas.isNotEmpty)
            SliverToBoxAdapter(
              child: AreaRingsSection(areas: weekSummary.areas),
            ),
          if (showTopTimerBanner)
            SliverToBoxAdapter(
              child: ActiveTimerBanner(
                timer: activeTimer,
                nowUtc: nowUtc,
                goal: activeTimer.goalId == null
                    ? null
                    : goalById[activeTimer.goalId],
                block: timerLinkedBlock,
                onStop: () => _stopActiveTimer(activeTimer, timerLinkedBlock),
              ),
            ),
          SliverToBoxAdapter(
            child: _TimelineSectionHeader(
              blockCount: blocks.length,
              onCreateBlock: () => _openBlockForm(),
              onCopyDay: _copyFromAnotherDay,
            ),
          ),
          ..._buildTimelineSlivers(
            blocksAsync: blocksAsync,
            activeTimer: activeTimer,
            nowUtc: nowUtc,
            goalById: goalById,
            areaById: areaById,
          ),
          SliverToBoxAdapter(
            child: _EntriesSection(
              isToday: _selectedDate == today,
              entries: selectedEntries,
              areaById: areaById,
              goalById: goalById,
              blockById: blockById,
              onDelete: _confirmAndDeleteEntry,
            ),
          ),
          const SliverToBoxAdapter(child: SizedBox(height: 96)),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        backgroundColor: ForgeColors.primary,
        foregroundColor: ForgeColors.onPrimary,
        onPressed: _openLogTimeSheet,
        icon: const Icon(Icons.local_fire_department),
        label: const Text('Registrar tiempo'),
      ),
    );
  }

  List<Widget> _buildTimelineSlivers({
    required AsyncValue<List<TimeBlock>> blocksAsync,
    required RunningTimer? activeTimer,
    required DateTime nowUtc,
    required Map<String, Goal> goalById,
    required Map<String, Area> areaById,
  }) {
    if (blocksAsync.hasError) {
      return const [
        SliverToBoxAdapter(
          child: Padding(
            padding: EdgeInsets.all(24),
            child: Center(
              child: Text(
                'No se pudieron cargar los bloques.',
                style: TextStyle(color: ForgeColors.negative),
              ),
            ),
          ),
        ),
      ];
    }
    final blocks = blocksAsync.value;
    if (blocks == null) {
      return const [
        SliverToBoxAdapter(
          child: Padding(
            padding: EdgeInsets.all(24),
            child: Center(child: CircularProgressIndicator()),
          ),
        ),
      ];
    }
    if (blocks.isEmpty) {
      return [
        SliverToBoxAdapter(
          child: _EmptyDayState(
            onCreate: () => _openBlockForm(),
            onCopyDay: _copyFromAnotherDay,
          ),
        ),
      ];
    }

    return [
      SliverPadding(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
        sliver: SliverList.builder(
          itemCount: blocks.length,
          itemBuilder: (context, index) {
            final block = blocks[index];
            final goal = block.goalId == null ? null : goalById[block.goalId];
            final area = goal == null ? null : areaById[goal.areaId];
            final isRunning = activeTimer?.blockId == block.id;
            final canStart =
                activeTimer == null && block.kind == TimeBlockKind.goal;

            return DayTimelineItem(
              block: block,
              area: area,
              goal: goal,
              isLast: index == blocks.length - 1,
              onEdit: () => _openBlockForm(block: block),
              onDelete: () => _confirmAndDeleteBlock(block),
              isRunning: isRunning,
              canStartTimer: canStart,
              elapsed: isRunning
                  ? nowUtc.difference(activeTimer!.startedAt.toUtc())
                  : null,
              onStartTimer: canStart ? () => _startBlockTimer(block) : null,
              onStopTimer: isRunning
                  ? () => _stopActiveTimer(activeTimer!, block)
                  : null,
            );
          },
        ),
      ),
    ];
  }
}

class _DayHeaderBar extends StatelessWidget {
  const _DayHeaderBar({
    required this.selectedDate,
    required this.today,
    required this.onPrevious,
    required this.onNext,
    required this.onPickDate,
    required this.onResetToday,
  });

  final DateTime selectedDate;
  final DateTime today;
  final VoidCallback onPrevious;
  final VoidCallback onNext;
  final VoidCallback onPickDate;
  final VoidCallback onResetToday;

  @override
  Widget build(BuildContext context) {
    final isToday = selectedDate == today;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
      child: Row(
        children: [
          Expanded(
            child: InkWell(
              borderRadius: BorderRadius.circular(12),
              onTap: onPickDate,
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 6),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      formatDayHeaderDate(selectedDate, referenceDate: today),
                      style: const TextStyle(
                        color: ForgeColors.onSurface,
                        fontSize: 20,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    if (!isToday)
                      GestureDetector(
                        onTap: onResetToday,
                        child: const Text(
                          'Volver a hoy',
                          style: TextStyle(
                            color: ForgeColors.primary,
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),
          IconButton(
            tooltip: 'Día anterior',
            icon: const Icon(Icons.chevron_left),
            onPressed: onPrevious,
          ),
          IconButton(
            tooltip: 'Elegir fecha',
            icon: const Icon(Icons.calendar_today_outlined, size: 18),
            onPressed: onPickDate,
          ),
          IconButton(
            tooltip: 'Día siguiente',
            icon: const Icon(Icons.chevron_right),
            onPressed: onNext,
          ),
        ],
      ),
    );
  }
}

class _ForgedSummaryPill extends StatelessWidget {
  const _ForgedSummaryPill({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 2, 16, 8),
      child: Align(
        alignment: Alignment.centerLeft,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
          decoration: BoxDecoration(
            color: ForgeColors.surface,
            borderRadius: BorderRadius.circular(999),
            border: Border.all(color: ForgeColors.outline),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              const CircleAvatar(
                radius: 4,
                backgroundColor: ForgeColors.primary,
              ),
              const SizedBox(width: 8),
              Text(
                text,
                style: const TextStyle(
                  color: ForgeColors.onSurface,
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  fontFeatures: [FontFeature.tabularFigures()],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _TimelineSectionHeader extends StatelessWidget {
  const _TimelineSectionHeader({
    required this.blockCount,
    required this.onCreateBlock,
    required this.onCopyDay,
  });

  final int blockCount;
  final VoidCallback onCreateBlock;
  final VoidCallback onCopyDay;

  @override
  Widget build(BuildContext context) {
    final countLabel = blockCount == 1 ? '1 bloque' : '$blockCount bloques';
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
      child: Row(
        children: [
          const Text(
            'LÍNEA DEL DÍA',
            style: TextStyle(
              color: ForgeColors.onSurfaceMuted,
              fontSize: 12,
              fontWeight: FontWeight.w600,
              letterSpacing: 0.8,
            ),
          ),
          const SizedBox(width: 8),
          Text(
            countLabel,
            style: const TextStyle(
              color: ForgeColors.onSurfaceMuted,
              fontSize: 12,
              fontFeatures: [FontFeature.tabularFigures()],
            ),
          ),
          const Spacer(),
          IconButton(
            tooltip: 'Nuevo bloque',
            icon: const Icon(Icons.add, size: 20),
            onPressed: onCreateBlock,
          ),
          TextButton.icon(
            onPressed: onCopyDay,
            icon: const Icon(Icons.content_copy_outlined, size: 16),
            label: const Text('Copiar día'),
          ),
        ],
      ),
    );
  }
}

class _EmptyDayState extends StatelessWidget {
  const _EmptyDayState({required this.onCreate, required this.onCopyDay});

  final VoidCallback onCreate;
  final VoidCallback onCopyDay;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(24, 24, 24, 24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Text(
            'Tu día se forja aquí.',
            textAlign: TextAlign.center,
            style: TextStyle(
              color: ForgeColors.onSurface,
              fontSize: 18,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 8),
          const Text(
            'Planifica tu primer bloque o copia otro día.',
            textAlign: TextAlign.center,
            style: TextStyle(color: ForgeColors.onSurfaceMuted),
          ),
          const SizedBox(height: 16),
          Wrap(
            spacing: 12,
            runSpacing: 12,
            alignment: WrapAlignment.center,
            children: [
              OutlinedButton.icon(
                style: OutlinedButton.styleFrom(minimumSize: const Size(0, 48)),
                onPressed: onCopyDay,
                icon: const Icon(Icons.content_copy_outlined, size: 18),
                label: const Text('Copiar día'),
              ),
              FilledButton.icon(
                style: FilledButton.styleFrom(minimumSize: const Size(0, 48)),
                onPressed: onCreate,
                icon: const Icon(Icons.add, size: 18),
                label: const Text('Nuevo bloque'),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _EntriesSection extends StatelessWidget {
  const _EntriesSection({
    required this.isToday,
    required this.entries,
    required this.areaById,
    required this.goalById,
    required this.blockById,
    required this.onDelete,
  });

  final bool isToday;
  final List<TimeEntry> entries;
  final Map<String, Area> areaById;
  final Map<String, Goal> goalById;
  final Map<String, TimeBlock> blockById;
  final ValueChanged<TimeEntry> onDelete;

  @override
  Widget build(BuildContext context) {
    final title = isToday ? 'REGISTROS DE HOY' : 'REGISTROS DEL DÍA';
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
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
          const SizedBox(height: 8),
          if (entries.isEmpty)
            const Text(
              'Aún no registraste tiempo este día.',
              style: TextStyle(color: ForgeColors.onSurfaceMuted, fontSize: 13),
            )
          else
            for (final entry in entries) ...[
              Builder(
                builder: (context) {
                  final goal = entry.goalId == null
                      ? null
                      : goalById[entry.goalId];
                  final area = goal == null ? null : areaById[goal.areaId];
                  final block = entry.blockId == null
                      ? null
                      : blockById[entry.blockId];
                  return Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: TimeEntryCard(
                      entry: entry,
                      area: area,
                      goal: goal,
                      block: block,
                      onDelete: () => onDelete(entry),
                    ),
                  );
                },
              ),
            ],
        ],
      ),
    );
  }
}
