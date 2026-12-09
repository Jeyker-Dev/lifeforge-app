import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/theme.dart';
import '../../../core/sync/providers.dart';
import '../../areas/domain/area.dart';
import '../../goals/domain/goal.dart';
import '../../goals/domain/goal_action.dart';
import '../domain/time_block.dart';
import 'day_formatting.dart';

/// Full-screen form to create or edit a planned [TimeBlock].
class TimeBlockFormScreen extends ConsumerStatefulWidget {
  const TimeBlockFormScreen({super.key, required this.initialDate, this.block});

  final DateTime initialDate;
  final TimeBlock? block;

  @override
  ConsumerState<TimeBlockFormScreen> createState() =>
      _TimeBlockFormScreenState();
}

class _TimeBlockFormScreenState extends ConsumerState<TimeBlockFormScreen> {
  late TimeBlockKind _kind;
  late DateTime _date;
  late TimeOfDay _startTime;
  late TimeOfDay _endTime;
  late bool _endsNextDay;
  String? _selectedGoalId;
  String? _selectedActionId;
  late ProtectedBlockKind _protectedKind;
  late final TextEditingController _titleController;
  late final TextEditingController _noteController;

  String? _errorMessage;
  bool _saving = false;

  bool get _isEditing => widget.block != null;

  @override
  void initState() {
    super.initState();
    final block = widget.block;
    _kind = block?.kind ?? TimeBlockKind.goal;
    _date = normalizeLocalDate(block?.date ?? widget.initialDate);
    if (block != null) {
      final startLocal = block.startAt.toLocal();
      final endLocal = block.endAt.toLocal();
      _startTime = TimeOfDay.fromDateTime(startLocal);
      _endTime = TimeOfDay.fromDateTime(endLocal);
      _endsNextDay = normalizeLocalDate(
        endLocal,
      ).isAfter(normalizeLocalDate(startLocal));
    } else {
      _startTime = const TimeOfDay(hour: 9, minute: 0);
      _endTime = const TimeOfDay(hour: 10, minute: 0);
      _endsNextDay = false;
    }
    _selectedGoalId = block?.goalId;
    _selectedActionId = block?.goalActionId;
    _protectedKind = block?.protectedKind ?? ProtectedBlockKind.rest;
    _titleController = TextEditingController(text: block?.title ?? '');
    _noteController = TextEditingController(text: block?.note ?? '');
  }

  @override
  void dispose() {
    _titleController.dispose();
    _noteController.dispose();
    super.dispose();
  }

  Future<void> _pickDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _date,
      firstDate: DateTime(_date.year - 2),
      lastDate: DateTime(_date.year + 5),
    );
    if (picked != null) {
      setState(() => _date = normalizeLocalDate(picked));
    }
  }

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

  Future<void> _submit() async {
    if (_saving) return;
    setState(() {
      _saving = true;
      _errorMessage = null;
    });
    final startLocal = DateTime(
      _date.year,
      _date.month,
      _date.day,
      _startTime.hour,
      _startTime.minute,
    );
    final endLocal = DateTime(
      _date.year,
      _date.month,
      _date.day + (_endsNextDay ? 1 : 0),
      _endTime.hour,
      _endTime.minute,
    );
    final noteText = _noteController.text.trim();

    try {
      await ref
          .read(timeBlockRepositoryProvider)
          .upsert(
            id: widget.block?.id,
            date: _date,
            startAt: startLocal,
            endAt: endLocal,
            kind: _kind,
            goalId: _kind == TimeBlockKind.goal ? _selectedGoalId : null,
            goalActionId: _kind == TimeBlockKind.goal
                ? _selectedActionId
                : null,
            protectedKind: _kind == TimeBlockKind.protected
                ? _protectedKind
                : null,
            title: _titleController.text,
            note: noteText.isEmpty ? null : noteText,
          );
      if (mounted) Navigator.of(context).pop(true);
    } on TimeBlockValidationException catch (error) {
      if (mounted) {
        setState(
          () => _errorMessage = timeBlockValidationMessage(error.reason),
        );
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final areas = ref.watch(areasStreamProvider).value ?? const <Area>[];
    final goals = ref.watch(goalsStreamProvider).value ?? const <Goal>[];
    final areaById = {for (final a in areas) a.id: a};
    final selectableGoals = goals
        .where(
          (g) => g.status == GoalStatus.active || g.id == widget.block?.goalId,
        )
        .toList();
    final validGoalId = selectableGoals.any((g) => g.id == _selectedGoalId)
        ? _selectedGoalId
        : null;
    final actions = validGoalId == null
        ? const <GoalAction>[]
        : (ref.watch(goalActionsStreamProvider(validGoalId)).value ??
              const <GoalAction>[]);

    return Scaffold(
      appBar: AppBar(
        title: Text(_isEditing ? 'Editar bloque' : 'Nuevo bloque'),
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _KindSelector(
              selected: _kind,
              onSelect: (kind) => setState(() {
                _kind = kind;
                _errorMessage = null;
              }),
            ),
            const SizedBox(height: 16),
            if (_kind == TimeBlockKind.goal) ...[
              _GoalAndActionFields(
                goals: selectableGoals,
                areaById: areaById,
                selectedGoalId: validGoalId,
                actions: actions,
                selectedActionId: _selectedActionId,
                onGoalChanged: (goalId) => setState(() {
                  _selectedGoalId = goalId;
                  _selectedActionId = null;
                  _errorMessage = null;
                }),
                onActionChanged: (action) => setState(() {
                  _selectedActionId = action?.id;
                  if (action != null) {
                    _titleController.text = action.title;
                  }
                  _errorMessage = null;
                }),
              ),
              const SizedBox(height: 16),
            ] else ...[
              _ProtectedKindSelector(
                selected: _protectedKind,
                onSelect: (value) => setState(() {
                  _protectedKind = value;
                  _errorMessage = null;
                }),
              ),
              const SizedBox(height: 16),
            ],
            TextField(
              key: const ValueKey('block-title-field'),
              controller: _titleController,
              textInputAction: TextInputAction.next,
              decoration: const InputDecoration(
                labelText: 'Título',
                hintText: 'Ej. Practicar entrevista en inglés',
              ),
            ),
            const SizedBox(height: 16),
            _PickerTile(
              key: const ValueKey('block-date-field'),
              label: 'Fecha',
              value: formatDayHeaderDate(_date),
              icon: Icons.event_outlined,
              onTap: _pickDate,
            ),
            const SizedBox(height: 16),
            Row(
              children: [
                Expanded(
                  child: _PickerTile(
                    key: const ValueKey('block-start-time'),
                    label: 'Inicio',
                    value: _formatTimeOfDay(_startTime),
                    icon: Icons.schedule_outlined,
                    onTap: () => _pickTime(isStart: true),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: _PickerTile(
                    key: const ValueKey('block-end-time'),
                    label: 'Fin',
                    value: _formatTimeOfDay(_endTime),
                    icon: Icons.schedule_outlined,
                    onTap: () => _pickTime(isStart: false),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            CheckboxListTile(
              key: const ValueKey('block-ends-next-day'),
              contentPadding: EdgeInsets.zero,
              value: _endsNextDay,
              activeColor: ForgeColors.primary,
              title: const Text(
                'Termina al día siguiente',
                style: TextStyle(color: ForgeColors.onSurface),
              ),
              subtitle: const Text(
                'Para bloques que cruzan la medianoche',
                style: TextStyle(
                  color: ForgeColors.onSurfaceMuted,
                  fontSize: 12,
                ),
              ),
              onChanged: (value) => setState(() {
                _endsNextDay = value ?? false;
                _errorMessage = null;
              }),
            ),
            const SizedBox(height: 8),
            TextField(
              key: const ValueKey('block-note-field'),
              controller: _noteController,
              maxLines: 3,
              decoration: const InputDecoration(labelText: 'Nota (opcional)'),
            ),
            const SizedBox(height: 16),
            if (_errorMessage != null) ...[
              _ValidationBanner(message: _errorMessage!),
              const SizedBox(height: 16),
            ],
            const SizedBox(height: 8),
            FilledButton(
              onPressed: _saving ? null : _submit,
              child: Text(_isEditing ? 'Guardar cambios' : 'Guardar bloque'),
            ),
          ],
        ),
      ),
    );
  }

  static String _formatTimeOfDay(TimeOfDay time) {
    final h = time.hour.toString().padLeft(2, '0');
    final m = time.minute.toString().padLeft(2, '0');
    return '$h:$m';
  }
}

class _ValidationBanner extends StatelessWidget {
  const _ValidationBanner({required this.message});

  final String message;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: ForgeColors.negative.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: ForgeColors.negative),
      ),
      child: Row(
        children: [
          const Icon(Icons.error_outline, color: ForgeColors.negative),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              message,
              style: const TextStyle(color: ForgeColors.onSurface),
            ),
          ),
        ],
      ),
    );
  }
}

class _ForgeChoiceChip extends StatelessWidget {
  const _ForgeChoiceChip({
    required this.label,
    required this.selected,
    required this.selectedColor,
    required this.onSelected,
  });

  final Widget label;
  final bool selected;
  final Color selectedColor;
  final VoidCallback onSelected;

  @override
  Widget build(BuildContext context) {
    return ChoiceChip(
      label: label,
      selected: selected,
      showCheckmark: false,
      shape: const StadiumBorder(),
      selectedColor: selectedColor,
      backgroundColor: ForgeColors.surface,
      side: BorderSide(color: selected ? selectedColor : ForgeColors.outline),
      labelStyle: TextStyle(
        color: selected ? ForgeColors.onPrimary : ForgeColors.onSurface,
        fontWeight: FontWeight.w600,
      ),
      onSelected: (_) => onSelected(),
    );
  }
}

class _KindSelector extends StatelessWidget {
  const _KindSelector({required this.selected, required this.onSelect});

  final TimeBlockKind selected;
  final ValueChanged<TimeBlockKind> onSelect;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        for (final kind in TimeBlockKind.values) ...[
          if (kind != TimeBlockKind.goal) const SizedBox(width: 8),
          Expanded(
            child: _ForgeChoiceChip(
              label: Center(
                child: Text(kind == TimeBlockKind.goal ? 'Meta' : 'Protegido'),
              ),
              selected: selected == kind,
              selectedColor: ForgeColors.primary,
              onSelected: () => onSelect(kind),
            ),
          ),
        ],
      ],
    );
  }
}

class _GoalAndActionFields extends StatelessWidget {
  const _GoalAndActionFields({
    required this.goals,
    required this.areaById,
    required this.selectedGoalId,
    required this.actions,
    required this.selectedActionId,
    required this.onGoalChanged,
    required this.onActionChanged,
  });

  final List<Goal> goals;
  final Map<String, Area> areaById;
  final String? selectedGoalId;
  final List<GoalAction> actions;
  final String? selectedActionId;
  final ValueChanged<String?> onGoalChanged;
  final ValueChanged<GoalAction?> onActionChanged;

  @override
  Widget build(BuildContext context) {
    final validActionId = actions.any((a) => a.id == selectedActionId)
        ? selectedActionId
        : null;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        DropdownButtonFormField<String>(
          key: const ValueKey('block-goal-dropdown'),
          initialValue: selectedGoalId,
          dropdownColor: ForgeColors.surfaceHigh,
          isExpanded: true,
          decoration: const InputDecoration(labelText: 'Meta'),
          hint: Text(
            goals.isEmpty
                ? 'Primero crea una meta activa en Metas'
                : 'Selecciona una meta',
          ),
          items: [
            for (final goal in goals)
              DropdownMenuItem(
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
                      child: Text(goal.title, overflow: TextOverflow.ellipsis),
                    ),
                  ],
                ),
              ),
          ],
          onChanged: goals.isEmpty ? null : onGoalChanged,
        ),
        if (selectedGoalId != null) ...[
          const SizedBox(height: 16),
          DropdownButtonFormField<String?>(
            key: const ValueKey('block-action-dropdown'),
            initialValue: validActionId,
            dropdownColor: ForgeColors.surfaceHigh,
            isExpanded: true,
            decoration: const InputDecoration(labelText: 'Acción (opcional)'),
            items: [
              const DropdownMenuItem<String?>(
                value: null,
                child: Text('Sin acción específica'),
              ),
              for (final action in actions)
                DropdownMenuItem<String?>(
                  value: action.id,
                  child: Text(action.title, overflow: TextOverflow.ellipsis),
                ),
            ],
            onChanged: (actionId) {
              if (actionId == null) {
                onActionChanged(null);
              } else {
                final match = actions
                    .where((a) => a.id == actionId)
                    .firstOrNull;
                onActionChanged(match);
              }
            },
          ),
        ],
      ],
    );
  }
}

class _ProtectedKindSelector extends StatelessWidget {
  const _ProtectedKindSelector({
    required this.selected,
    required this.onSelect,
  });

  final ProtectedBlockKind selected;
  final ValueChanged<ProtectedBlockKind> onSelect;

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        for (final kind in ProtectedBlockKind.values)
          _ForgeChoiceChip(
            label: Text(protectedBlockKindLabel(kind)),
            selected: selected == kind,
            selectedColor: ForgeColors.protectedTime,
            onSelected: () => onSelect(kind),
          ),
      ],
    );
  }
}

class _PickerTile extends StatelessWidget {
  const _PickerTile({
    super.key,
    required this.label,
    required this.value,
    required this.icon,
    required this.onTap,
  });

  final String label;
  final String value;
  final IconData icon;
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
            suffixIcon: Icon(icon, size: 20),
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
