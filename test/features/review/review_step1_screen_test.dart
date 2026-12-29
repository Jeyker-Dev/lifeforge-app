import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lifeforge/app/theme.dart';
import 'package:lifeforge/core/sync/providers.dart';
import 'package:lifeforge/features/areas/domain/area.dart';
import 'package:lifeforge/features/day/domain/time_block.dart';
import 'package:lifeforge/features/goals/domain/goal.dart';
import 'package:lifeforge/features/habits/domain/habit.dart';
import 'package:lifeforge/features/habits/domain/habit_check.dart';
import 'package:lifeforge/features/review/presentation/review_step1_screen.dart';
import 'package:lifeforge/features/tracking/domain/time_entry.dart';

void main() {
  final today = DateTime(2026, 12, 2);
  final t0 = DateTime.utc(2026, 12, 2);

  Future<void> pump(
    WidgetTester tester, {
    List<Area> areas = const [],
    List<Goal> goals = const [],
    List<TimeBlock> blocks = const [],
    List<TimeEntry> entries = const [],
    List<Habit> habits = const [],
    List<HabitCheck> checks = const [],
  }) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          todayDateProvider.overrideWithValue(today),
          areasStreamProvider.overrideWith((ref) => Stream.value(areas)),
          goalsStreamProvider.overrideWith((ref) => Stream.value(goals)),
          habitsStreamProvider.overrideWith((ref) => Stream.value(habits)),
          habitChecksStreamProvider.overrideWith((ref) => Stream.value(checks)),
          weeklyTimeBlocksForWeekProvider.overrideWith(
            (ref, week) => Stream.value(blocks),
          ),
          weeklyTimeEntriesForWeekProvider.overrideWith(
            (ref, week) => Stream.value(entries),
          ),
        ],
        child: MaterialApp(
          theme: buildForgeTheme(),
          home: const ReviewStep1Screen(),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('renders hours, planned %, area rings and wins', (tester) async {
    final area = Area(
      id: 'a1',
      name: 'Salud',
      color: '#E07A5F',
      position: 0,
      updatedAt: t0,
    );
    final goal = Goal(
      id: 'g1',
      areaId: 'a1',
      title: 'Correr 10 km',
      weeklyHoursTarget: 2,
      status: GoalStatus.active,
      updatedAt: t0,
    );
    final start = DateTime(2026, 12, 2, 10).toUtc();
    await pump(
      tester,
      areas: [area],
      goals: [goal],
      blocks: [
        TimeBlock(
          id: 'b1',
          date: DateTime.utc(2026, 12, 2),
          startAt: start,
          endAt: start.add(const Duration(hours: 4)),
          kind: TimeBlockKind.goal,
          goalId: 'g1',
          title: 'Correr',
          updatedAt: t0,
        ),
      ],
      entries: [
        TimeEntry(
          id: 'e1',
          startedAt: start,
          endedAt: start.add(const Duration(hours: 2, minutes: 40)),
          goalId: 'g1',
          updatedAt: t0,
        ),
      ],
    );

    expect(find.text('Paso 1 de 3 · Mira tu semana'), findsOneWidget);
    expect(find.text('Forjaste 2 h 40 min esta semana'), findsOneWidget);
    expect(find.text('67 % de lo que planificaste'), findsOneWidget);
    expect(find.text('Balance por áreas'), findsOneWidget);
    expect(find.text('Salud'), findsOneWidget);
    expect(find.text('100%'), findsOneWidget);
    expect(find.text('Logros de la semana'), findsOneWidget);
    expect(find.text('1 victoria'), findsOneWidget);
    expect(find.text('Correr 10 km'), findsOneWidget);
  });

  testWidgets('shows empty states without data', (tester) async {
    await pump(tester);

    expect(find.text('Forjaste 0 h esta semana'), findsOneWidget);
    expect(find.text('No planificaste horas esta semana'), findsOneWidget);
    expect(find.text('Aún no tienes áreas activas.'), findsOneWidget);
    expect(find.text('0 victorias'), findsOneWidget);
    expect(find.text('Aún no hay logros esta semana.'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
