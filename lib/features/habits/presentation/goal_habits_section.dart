import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/theme.dart';
import '../domain/habit.dart';
import '../domain/habit_check.dart';
import '../domain/habit_streak.dart';

enum _HabitMenuAction { edit, togglePause, delete }

/// Section inside [GoalDetailScreen] displaying a goal's habits, their weekly
/// check-in counts, streaks, and one-tap today check-in toggling (T6, S2, S4).
class GoalHabitsSection extends StatelessWidget {
  const GoalHabitsSection({
    super.key,
    required this.habitsAsync,
    required this.checksAsync,
    required this.today,
    required this.onAddHabit,
    required this.onToggleToday,
    required this.onEditHabit,
    required this.onTogglePause,
    required this.onDeleteHabit,
  });

  final AsyncValue<List<Habit>> habitsAsync;
  final AsyncValue<List<HabitCheck>> checksAsync;
  final DateTime today;
  final VoidCallback onAddHabit;
  final ValueChanged<Habit> onToggleToday;
  final ValueChanged<Habit> onEditHabit;
  final ValueChanged<Habit> onTogglePause;
  final ValueChanged<Habit> onDeleteHabit;

  @override
  Widget build(BuildContext context) {
    final habits = habitsAsync.value;
    final checks = checksAsync.value ?? const <HabitCheck>[];
    final checksByHabit = <String, List<HabitCheck>>{};
    for (final check in checks) {
      checksByHabit.putIfAbsent(check.habitId, () => []).add(check);
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            const Expanded(
              child: Text(
                'Hábitos',
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w600,
                  color: ForgeColors.onSurface,
                ),
              ),
            ),
            TextButton.icon(
              style: TextButton.styleFrom(minimumSize: const Size(48, 48)),
              onPressed: onAddHabit,
              icon: const Icon(Icons.add),
              label: const Text('Agregar hábito'),
            ),
          ],
        ),
        const SizedBox(height: 8),
        if (habitsAsync.hasError)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 12),
            child: Text(
              'No se pudieron cargar los hábitos.',
              style: TextStyle(color: ForgeColors.negative),
            ),
          )
        else if (habits == null)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 16),
            child: Center(child: CircularProgressIndicator()),
          )
        else if (habits.isEmpty)
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: ForgeColors.surface,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: ForgeColors.outline),
            ),
            child: const Text(
              'Aún no tienes hábitos para esta meta.',
              style: TextStyle(color: ForgeColors.onSurfaceMuted),
            ),
          )
        else
          for (final habit in habits) ...[
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: _HabitRowCard(
                habit: habit,
                checks: checksByHabit[habit.id] ?? const <HabitCheck>[],
                today: today,
                onToggleToday: () => onToggleToday(habit),
                onEdit: () => onEditHabit(habit),
                onTogglePause: () => onTogglePause(habit),
                onDelete: () => onDeleteHabit(habit),
              ),
            ),
          ],
      ],
    );
  }
}

class _HabitRowCard extends StatelessWidget {
  const _HabitRowCard({
    required this.habit,
    required this.checks,
    required this.today,
    required this.onToggleToday,
    required this.onEdit,
    required this.onTogglePause,
    required this.onDelete,
  });

  final Habit habit;
  final List<HabitCheck> checks;
  final DateTime today;
  final VoidCallback onToggleToday;
  final VoidCallback onEdit;
  final VoidCallback onTogglePause;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final checkedToday = isHabitCheckedOnDate(checks: checks, date: today);
    final weekCount = countCheckInsInWeek(checks: checks, dateInWeek: today);
    final streak = computeHabitStreak(
      frequencyPerWeek: habit.frequencyPerWeek,
      checks: checks,
      today: today,
    );
    final weekMet = weekCount >= habit.frequencyPerWeek;
    final isPaused = habit.status == HabitStatus.paused;
    final streakLabel = streak == 1
        ? 'Racha: 1 semana'
        : 'Racha: $streak semanas';

    return Material(
      color: ForgeColors.surface,
      borderRadius: BorderRadius.circular(16),
      child: InkWell(
        key: ValueKey('habit-toggle-${habit.id}'),
        borderRadius: BorderRadius.circular(16),
        onTap: onToggleToday,
        child: Container(
          constraints: const BoxConstraints(minHeight: 56),
          padding: const EdgeInsets.fromLTRB(12, 12, 4, 12),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              color: checkedToday
                  ? ForgeColors.positive.withValues(alpha: 0.5)
                  : ForgeColors.outline,
            ),
          ),
          child: Row(
            children: [
              Icon(
                checkedToday
                    ? Icons.check_circle
                    : Icons.radio_button_unchecked,
                size: 26,
                color: checkedToday
                    ? ForgeColors.positive
                    : ForgeColors.outlineControl,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      habit.title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w600,
                        color: isPaused
                            ? ForgeColors.onSurfaceMuted
                            : ForgeColors.onSurface,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Wrap(
                      spacing: 10,
                      runSpacing: 4,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Text(
                          '$weekCount de ${habit.frequencyPerWeek} esta semana',
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w500,
                            color: weekMet
                                ? ForgeColors.positive
                                : ForgeColors.onSurfaceMuted,
                            fontFeatures: const [FontFeature.tabularFigures()],
                          ),
                        ),
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            if (streak > 0) ...[
                              const Icon(
                                Icons.local_fire_department,
                                size: 15,
                                color: ForgeColors.primary,
                              ),
                              const SizedBox(width: 3),
                            ],
                            Text(
                              streakLabel,
                              style: TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w500,
                                color: streak > 0
                                    ? ForgeColors.onSurface
                                    : ForgeColors.onSurfaceMuted,
                                fontFeatures: const [
                                  FontFeature.tabularFigures(),
                                ],
                              ),
                            ),
                          ],
                        ),
                        if (habit.reminderTime != null)
                          Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Icon(
                                Icons.notifications_none,
                                size: 14,
                                color: ForgeColors.onSurfaceMuted,
                              ),
                              const SizedBox(width: 3),
                              Text(
                                habit.reminderTime!,
                                style: const TextStyle(
                                  fontSize: 12,
                                  color: ForgeColors.onSurfaceMuted,
                                  fontFeatures: [FontFeature.tabularFigures()],
                                ),
                              ),
                            ],
                          ),
                        if (isPaused)
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 2,
                            ),
                            decoration: BoxDecoration(
                              color: ForgeColors.surfaceHigh,
                              borderRadius: BorderRadius.circular(999),
                            ),
                            child: const Text(
                              'Pausado',
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w600,
                                color: ForgeColors.onSurfaceMuted,
                              ),
                            ),
                          ),
                      ],
                    ),
                  ],
                ),
              ),
              PopupMenuButton<_HabitMenuAction>(
                tooltip: 'Opciones de ${habit.title}',
                icon: const Icon(
                  Icons.more_vert,
                  color: ForgeColors.onSurfaceMuted,
                ),
                color: ForgeColors.surfaceHigh,
                onSelected: (action) {
                  switch (action) {
                    case _HabitMenuAction.edit:
                      onEdit();
                    case _HabitMenuAction.togglePause:
                      onTogglePause();
                    case _HabitMenuAction.delete:
                      onDelete();
                  }
                },
                itemBuilder: (context) => [
                  const PopupMenuItem(
                    value: _HabitMenuAction.edit,
                    child: Text('Editar hábito'),
                  ),
                  PopupMenuItem(
                    value: _HabitMenuAction.togglePause,
                    child: Text(isPaused ? 'Reanudar' : 'Pausar'),
                  ),
                  const PopupMenuItem(
                    value: _HabitMenuAction.delete,
                    child: Text(
                      'Eliminar',
                      style: TextStyle(color: ForgeColors.negative),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
