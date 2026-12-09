import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/theme.dart';
import '../../../core/sync/providers.dart';
import '../domain/habit.dart';

/// Full-screen form to create or edit a recurring [Habit] for a goal (S2).
class HabitFormScreen extends ConsumerStatefulWidget {
  const HabitFormScreen({super.key, required this.goalId, this.habit});

  final String goalId;
  final Habit? habit;

  @override
  ConsumerState<HabitFormScreen> createState() => _HabitFormScreenState();
}

class _HabitFormScreenState extends ConsumerState<HabitFormScreen> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _titleController;
  late int _frequencyPerWeek;
  TimeOfDay? _reminderTime;
  late HabitStatus _status;
  bool _saving = false;

  bool get _isEditing => widget.habit != null;

  @override
  void initState() {
    super.initState();
    final habit = widget.habit;
    _titleController = TextEditingController(text: habit?.title ?? '');
    _frequencyPerWeek = habit?.frequencyPerWeek ?? 3;
    _reminderTime = _parseTimeOfDay(habit?.reminderTime);
    _status = habit?.status ?? HabitStatus.active;
  }

  @override
  void dispose() {
    _titleController.dispose();
    super.dispose();
  }

  Future<void> _pickReminderTime() async {
    final picked = await showTimePicker(
      context: context,
      initialTime: _reminderTime ?? const TimeOfDay(hour: 9, minute: 0),
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(alwaysUse24HourFormat: true),
        child: child!,
      ),
    );
    if (picked != null) {
      setState(() => _reminderTime = picked);
    }
  }

  Future<void> _submit() async {
    if (_saving) return;
    if (!(_formKey.currentState?.validate() ?? false)) return;

    setState(() => _saving = true);
    try {
      await ref
          .read(habitRepositoryProvider)
          .upsert(
            id: widget.habit?.id,
            goalId: widget.habit?.goalId ?? widget.goalId,
            title: _titleController.text.trim(),
            frequencyPerWeek: _frequencyPerWeek,
            reminderTime: _reminderTime == null
                ? null
                : _formatTimeOfDay(_reminderTime!),
            status: _status,
          );
      if (mounted) Navigator.of(context).pop(true);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(_isEditing ? 'Editar hábito' : 'Nuevo hábito'),
      ),
      body: Form(
        key: _formKey,
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              TextFormField(
                key: const ValueKey('habit-title-field'),
                controller: _titleController,
                textInputAction: TextInputAction.done,
                decoration: const InputDecoration(
                  labelText: 'Título',
                  hintText: 'Ej. Leer 20 minutos',
                ),
                validator: (value) {
                  final trimmed = (value ?? '').trim();
                  if (trimmed.isEmpty) {
                    return 'Ingresa un título.';
                  }
                  if (trimmed.length > maxHabitTitleLength) {
                    return 'Máximo $maxHabitTitleLength caracteres.';
                  }
                  return null;
                },
              ),
              const SizedBox(height: 20),
              const Text(
                'Veces por semana',
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                  color: ForgeColors.onSurface,
                ),
              ),
              const SizedBox(height: 10),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (var n = minHabitFrequency; n <= maxHabitFrequency; n++)
                    ChoiceChip(
                      key: ValueKey('habit-frequency-$n'),
                      label: Text('$n'),
                      selected: _frequencyPerWeek == n,
                      showCheckmark: false,
                      shape: const StadiumBorder(),
                      selectedColor: ForgeColors.primary,
                      backgroundColor: ForgeColors.surface,
                      side: BorderSide(
                        color: _frequencyPerWeek == n
                            ? ForgeColors.primary
                            : ForgeColors.outlineControl,
                      ),
                      labelStyle: TextStyle(
                        color: _frequencyPerWeek == n
                            ? ForgeColors.onPrimary
                            : ForgeColors.onSurface,
                        fontWeight: FontWeight.w600,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                      onSelected: (_) => setState(() => _frequencyPerWeek = n),
                    ),
                ],
              ),
              const SizedBox(height: 8),
              Text(
                _frequencyPerWeek == 1
                    ? '1 vez por semana'
                    : '$_frequencyPerWeek veces por semana',
                style: const TextStyle(
                  fontSize: 13,
                  color: ForgeColors.onSurfaceMuted,
                ),
              ),
              const SizedBox(height: 20),
              InkWell(
                key: const ValueKey('habit-reminder-field'),
                borderRadius: BorderRadius.circular(16),
                onTap: _pickReminderTime,
                child: ConstrainedBox(
                  constraints: const BoxConstraints(minHeight: 48),
                  child: InputDecorator(
                    decoration: InputDecoration(
                      labelText: 'Recordatorio (opcional)',
                      suffixIcon: _reminderTime == null
                          ? const Icon(Icons.notifications_none)
                          : IconButton(
                              tooltip: 'Quitar recordatorio',
                              icon: const Icon(Icons.clear),
                              onPressed: () =>
                                  setState(() => _reminderTime = null),
                            ),
                    ),
                    child: Text(
                      _reminderTime == null
                          ? 'Sin recordatorio'
                          : _formatTimeOfDay(_reminderTime!),
                      style: TextStyle(
                        color: _reminderTime == null
                            ? ForgeColors.onSurfaceMuted
                            : ForgeColors.onSurface,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                  ),
                ),
              ),
              if (_isEditing) ...[
                const SizedBox(height: 20),
                const Text(
                  'Estado',
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: ForgeColors.onSurface,
                  ),
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    for (final status in HabitStatus.values) ...[
                      if (status != HabitStatus.active)
                        const SizedBox(width: 8),
                      Expanded(
                        child: ChoiceChip(
                          label: Center(
                            child: Text(
                              status == HabitStatus.active
                                  ? 'Activo'
                                  : 'Pausado',
                            ),
                          ),
                          selected: _status == status,
                          showCheckmark: false,
                          shape: const StadiumBorder(),
                          selectedColor: status == HabitStatus.active
                              ? ForgeColors.primary
                              : ForgeColors.surfaceHigh,
                          backgroundColor: ForgeColors.surface,
                          side: BorderSide(
                            color: _status == status
                                ? ForgeColors.primary
                                : ForgeColors.outlineControl,
                          ),
                          labelStyle: TextStyle(
                            color:
                                _status == status &&
                                    status == HabitStatus.active
                                ? ForgeColors.onPrimary
                                : ForgeColors.onSurface,
                            fontWeight: FontWeight.w600,
                          ),
                          onSelected: (_) => setState(() => _status = status),
                        ),
                      ),
                    ],
                  ],
                ),
              ],
              const SizedBox(height: 24),
              FilledButton(
                onPressed: _saving ? null : _submit,
                child: Text(_isEditing ? 'Guardar cambios' : 'Guardar hábito'),
              ),
            ],
          ),
        ),
      ),
    );
  }

  static TimeOfDay? _parseTimeOfDay(String? value) {
    if (value == null || !habitReminderTimePattern.hasMatch(value)) return null;
    final parts = value.split(':');
    return TimeOfDay(hour: int.parse(parts[0]), minute: int.parse(parts[1]));
  }

  static String _formatTimeOfDay(TimeOfDay time) {
    final h = time.hour.toString().padLeft(2, '0');
    final m = time.minute.toString().padLeft(2, '0');
    return '$h:$m';
  }
}
