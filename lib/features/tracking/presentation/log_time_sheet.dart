import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/theme.dart';
import '../../../core/sync/providers.dart';
import '../../areas/domain/area.dart';
import '../../day/domain/time_block.dart';
import '../../day/presentation/day_formatting.dart';
import '../../goals/domain/goal.dart';
import '../domain/running_timer.dart';
import '../domain/time_entry.dart';
import 'tracking_formatting.dart';

enum _LogMode { timer, manual }

/// Modal sheet / form for `"Registrar tiempo"` (S3, S4): starts a local
/// stopwatch or logs a completed manual entry with or without a block.
class LogTimeSheet extends ConsumerStatefulWidget {
  const LogTimeSheet({super.key, required this.date});

  final DateTime date;

  @override
  ConsumerState<LogTimeSheet> createState() => _LogTimeSheetState();
}

class _LogTimeSheetState extends ConsumerState<LogTimeSheet> {
  _LogMode _mode = _LogMode.timer;
  String? _selectedGoalId;
  String? _selectedBlockId;
  TimeOfDay _startTime = const TimeOfDay(hour: 9, minute: 0);
  TimeOfDay _endTime = const TimeOfDay(hour: 10, minute: 0);
  bool _endsNextDay = false;
  String? _errorMessage;
  bool _saving = false;

  Future<void> _pickTime({required bool isStart}) async {
    final picked = await showTimePicker(
      context: context,
      initialTime: isStart ? _startTime : _endTime,
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(alwaysUse24HourFormat: true),
        child: child!,
      ),
    );
    if (picked == null) return;
    setState(() {
      if (isStart) {
        _startTime = picked;
      } else {
        _endTime = picked;
      }
      _errorMessage = null;
    });
  }

  Future<void> _startTimer() async {
    if (_saving) return;
    setState(() {
      _saving = true;
      _errorMessage = null;
    });
    try {
      await ref
          .read(runningTimerRepositoryProvider)
          .start(goalId: _selectedGoalId, blockId: _selectedBlockId);
      if (mounted && Navigator.of(context).canPop()) {
        Navigator.of(context).pop(true);
      }
    } on RunningTimerAlreadyActiveException {
      if (mounted) {
        setState(() => _errorMessage = 'Ya hay un cronómetro en curso.');
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _saveManualEntry() async {
    if (_saving) return;
    setState(() {
      _saving = true;
      _errorMessage = null;
    });
    final date = normalizeLocalDate(widget.date);
    final startLocal = DateTime(
      date.year,
      date.month,
      date.day,
      _startTime.hour,
      _startTime.minute,
    );
    final endLocal = DateTime(
      date.year,
      date.month,
      date.day + (_endsNextDay ? 1 : 0),
      _endTime.hour,
      _endTime.minute,
    );

    try {
      await ref
          .read(timeEntryRepositoryProvider)
          .create(
            startedAt: startLocal,
            endedAt: endLocal,
            goalId: _selectedGoalId,
            blockId: _selectedBlockId,
          );
      if (mounted && Navigator.of(context).canPop()) {
        Navigator.of(context).pop(true);
      }
    } on TimeEntryValidationException catch (error) {
      if (mounted) {
        setState(
          () => _errorMessage = timeEntryValidationMessage(error.reason),
        );
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final activeTimer = ref.watch(activeTimerStreamProvider).value;
    final areas = ref.watch(areasStreamProvider).value ?? const <Area>[];
    final goals = ref.watch(goalsStreamProvider).value ?? const <Goal>[];
    final blocks =
        ref
            .watch(
              timeBlocksByDateStreamProvider(normalizeLocalDate(widget.date)),
            )
            .value ??
        const <TimeBlock>[];

    final areaById = {for (final a in areas) a.id: a};
    final activeGoals = goals
        .where((g) => g.status == GoalStatus.active)
        .toList();
    final selectableBlocks = blocks
        .where((b) => b.kind == TimeBlockKind.goal)
        .toList();
    final effectiveMode = activeTimer != null && _mode == _LogMode.timer
        ? _LogMode.manual
        : _mode;

    return SafeArea(
      child: SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(
          16,
          16,
          16,
          16 + MediaQuery.of(context).viewInsets.bottom,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text(
              'Registrar tiempo',
              style: TextStyle(
                color: ForgeColors.onSurface,
                fontSize: 20,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: _ModeChip(
                    label: 'Cronómetro',
                    selected: effectiveMode == _LogMode.timer,
                    enabled: activeTimer == null,
                    onTap: () => setState(() {
                      _mode = _LogMode.timer;
                      _errorMessage = null;
                    }),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: _ModeChip(
                    label: 'Entrada manual',
                    selected: effectiveMode == _LogMode.manual,
                    enabled: true,
                    onTap: () => setState(() {
                      _mode = _LogMode.manual;
                      _errorMessage = null;
                    }),
                  ),
                ),
              ],
            ),
            if (activeTimer != null) ...[
              const SizedBox(height: 10),
              const Text(
                'Hay un cronómetro en curso. Puedes cargar una entrada manual.',
                style: TextStyle(
                  color: ForgeColors.onSurfaceMuted,
                  fontSize: 12,
                ),
              ),
            ],
            const SizedBox(height: 16),
            DropdownButtonFormField<String?>(
              key: const ValueKey('entry-block-dropdown'),
              initialValue:
                  selectableBlocks.any((b) => b.id == _selectedBlockId)
                  ? _selectedBlockId
                  : null,
              dropdownColor: ForgeColors.surfaceHigh,
              isExpanded: true,
              decoration: const InputDecoration(labelText: 'Bloque (opcional)'),
              items: [
                const DropdownMenuItem<String?>(
                  value: null,
                  child: Text('Sin bloque'),
                ),
                for (final block in selectableBlocks)
                  DropdownMenuItem<String?>(
                    value: block.id,
                    child: Text(
                      '${formatBlockTimeRange(block.startAt, block.endAt)} · ${block.title}',
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
              ],
              onChanged: (blockId) {
                final match = blockId == null
                    ? null
                    : selectableBlocks
                          .where((b) => b.id == blockId)
                          .firstOrNull;
                setState(() {
                  _selectedBlockId = blockId;
                  if (match?.goalId != null) {
                    _selectedGoalId = match!.goalId;
                  }
                  _errorMessage = null;
                });
              },
            ),
            const SizedBox(height: 12),
            DropdownButtonFormField<String?>(
              key: const ValueKey('entry-goal-dropdown'),
              initialValue: activeGoals.any((g) => g.id == _selectedGoalId)
                  ? _selectedGoalId
                  : null,
              dropdownColor: ForgeColors.surfaceHigh,
              isExpanded: true,
              decoration: const InputDecoration(labelText: 'Meta (opcional)'),
              items: [
                const DropdownMenuItem<String?>(
                  value: null,
                  child: Text('Sin meta'),
                ),
                for (final goal in activeGoals)
                  DropdownMenuItem<String?>(
                    value: goal.id,
                    child: Row(
                      children: [
                        CircleAvatar(
                          radius: 6,
                          backgroundColor: parseForgeHexColor(
                            areaById[goal.areaId]?.color ?? '#D4A373',
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            goal.title,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ],
                    ),
                  ),
              ],
              onChanged: (goalId) => setState(() {
                _selectedGoalId = goalId;
                _errorMessage = null;
              }),
            ),
            if (effectiveMode == _LogMode.manual) ...[
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: _TimeFieldTile(
                      key: const ValueKey('entry-start-time'),
                      label: 'Inicio',
                      value: _formatTime(_startTime),
                      onTap: () => _pickTime(isStart: true),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: _TimeFieldTile(
                      key: const ValueKey('entry-end-time'),
                      label: 'Fin',
                      value: _formatTime(_endTime),
                      onTap: () => _pickTime(isStart: false),
                    ),
                  ),
                ],
              ),
              CheckboxListTile(
                key: const ValueKey('entry-ends-next-day'),
                contentPadding: EdgeInsets.zero,
                value: _endsNextDay,
                activeColor: ForgeColors.primary,
                title: const Text(
                  'Termina al día siguiente',
                  style: TextStyle(color: ForgeColors.onSurface),
                ),
                onChanged: (v) => setState(() => _endsNextDay = v ?? false),
              ),
            ],
            if (_errorMessage != null) ...[
              const SizedBox(height: 12),
              Text(
                _errorMessage!,
                style: const TextStyle(color: ForgeColors.negative),
              ),
            ],
            const SizedBox(height: 16),
            FilledButton.icon(
              onPressed: _saving
                  ? null
                  : (effectiveMode == _LogMode.timer
                        ? _startTimer
                        : _saveManualEntry),
              icon: Icon(
                effectiveMode == _LogMode.timer
                    ? Icons.play_arrow
                    : Icons.check,
              ),
              label: Text(
                effectiveMode == _LogMode.timer
                    ? 'Iniciar cronómetro'
                    : 'Guardar registro',
              ),
            ),
          ],
        ),
      ),
    );
  }

  static String _formatTime(TimeOfDay t) =>
      '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';
}

class _ModeChip extends StatelessWidget {
  const _ModeChip({
    required this.label,
    required this.selected,
    required this.enabled,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final bool enabled;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return ChoiceChip(
      label: Center(child: Text(label)),
      selected: selected,
      showCheckmark: false,
      shape: const StadiumBorder(),
      selectedColor: ForgeColors.primary,
      backgroundColor: ForgeColors.surface,
      side: BorderSide(
        color: selected ? ForgeColors.primary : ForgeColors.outline,
      ),
      labelStyle: TextStyle(
        color: selected
            ? ForgeColors.onPrimary
            : (enabled ? ForgeColors.onSurface : ForgeColors.onSurfaceMuted),
        fontWeight: FontWeight.w600,
      ),
      onSelected: enabled ? (_) => onTap() : null,
    );
  }
}

class _TimeFieldTile extends StatelessWidget {
  const _TimeFieldTile({
    super.key,
    required this.label,
    required this.value,
    required this.onTap,
  });

  final String label;
  final String value;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      borderRadius: BorderRadius.circular(16),
      onTap: onTap,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 48),
        child: InputDecorator(
          decoration: InputDecoration(
            labelText: label,
            suffixIcon: const Icon(Icons.schedule_outlined, size: 20),
          ),
          child: Text(
            value,
            style: const TextStyle(
              color: ForgeColors.onSurface,
              fontFeatures: [FontFeature.tabularFigures()],
            ),
          ),
        ),
      ),
    );
  }
}
