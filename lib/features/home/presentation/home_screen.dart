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

/// "Hoy" screen showing the selected day's time-block timeline.
class HomeScreen extends ConsumerStatefulWidget {
  const HomeScreen({super.key});

  @override
  ConsumerState<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends ConsumerState<HomeScreen> {
  late DateTime _selectedDate;
  bool _initialized = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_initialized) {
      _selectedDate = normalizeLocalDate(ref.read(todayDateProvider));
      _initialized = true;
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

  Future<void> _confirmAndDeleteBlock(TimeBlock block) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: ForgeColors.surfaceHigh,
        title: const Text(
          'Eliminar bloque',
          style: TextStyle(color: ForgeColors.onSurface),
        ),
        content: Text(
          '¿Quieres eliminar "${block.title}"?',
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
    if (confirmed != true) return;
    await ref.read(timeBlockRepositoryProvider).delete(block.id);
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
    final blocksAsync = ref.watch(
      timeBlocksByDateStreamProvider(_selectedDate),
    );
    final areas = ref.watch(areasStreamProvider).value ?? const <Area>[];
    final goals = ref.watch(goalsStreamProvider).value ?? const <Goal>[];

    final areaById = {for (final a in areas) a.id: a};
    final goalById = {for (final g in goals) g.id: g};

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
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _DayHeaderBar(
            selectedDate: _selectedDate,
            today: today,
            onPrevious: () => _shiftDay(-1),
            onNext: () => _shiftDay(1),
            onPickDate: _pickDate,
            onResetToday: () => setState(() => _selectedDate = today),
          ),
          _TimelineSectionHeader(
            blockCount: blocksAsync.value?.length ?? 0,
            onCopyDay: _copyFromAnotherDay,
          ),
          Expanded(
            child: blocksAsync.when(
              data: (blocks) {
                if (blocks.isEmpty) {
                  return _EmptyDayState(
                    onCreate: () => _openBlockForm(),
                    onCopyDay: _copyFromAnotherDay,
                  );
                }
                return ListView.builder(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 96),
                  itemCount: blocks.length,
                  itemBuilder: (context, index) {
                    final block = blocks[index];
                    final goal = block.goalId == null
                        ? null
                        : goalById[block.goalId];
                    final area = goal == null ? null : areaById[goal.areaId];
                    return DayTimelineItem(
                      block: block,
                      area: area,
                      goal: goal,
                      isLast: index == blocks.length - 1,
                      onEdit: () => _openBlockForm(block: block),
                      onDelete: () => _confirmAndDeleteBlock(block),
                    );
                  },
                );
              },
              loading: () => const Center(child: CircularProgressIndicator()),
              error: (_, _) => const Center(
                child: Text(
                  'No se pudieron cargar los bloques.',
                  style: TextStyle(color: ForgeColors.negative),
                ),
              ),
            ),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        tooltip: 'Nuevo bloque',
        backgroundColor: ForgeColors.primary,
        foregroundColor: ForgeColors.onPrimary,
        onPressed: () => _openBlockForm(),
        icon: const Icon(Icons.add),
        label: const Text('Nuevo bloque'),
      ),
    );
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

class _TimelineSectionHeader extends StatelessWidget {
  const _TimelineSectionHeader({
    required this.blockCount,
    required this.onCopyDay,
  });

  final int blockCount;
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
    return Center(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(24, 16, 24, 96),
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
            const SizedBox(height: 20),
            Wrap(
              spacing: 12,
              runSpacing: 12,
              alignment: WrapAlignment.center,
              children: [
                OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size(0, 48),
                  ),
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
      ),
    );
  }
}
