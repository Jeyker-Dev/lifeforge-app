import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lifeforge/app/theme.dart';
import 'package:lifeforge/core/db/app_database.dart';
import 'package:lifeforge/core/db/database_provider.dart';
import 'package:lifeforge/core/sync/providers.dart';
import 'package:lifeforge/core/sync/sync_exceptions.dart';
import 'package:lifeforge/features/areas/data/drift_area_repository.dart';
import 'package:lifeforge/features/goals/data/drift_goal_repository.dart';
import 'package:lifeforge/features/tracking/data/drift_running_timer_repository.dart';
import 'package:lifeforge/features/tracking/data/drift_time_entry_repository.dart';
import 'package:lifeforge/features/tracking/presentation/log_time_sheet.dart';

import '../../fakes.dart';

void main() {
  final today = DateTime(2026, 11, 30);
  final now = DateTime(2026, 11, 30, 11, 0).toUtc();

  Future<void> pumpSheet(WidgetTester tester, AppDatabase db) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          appDatabaseProvider.overrideWithValue(db),
          todayDateProvider.overrideWithValue(today),
          nowUtcProvider.overrideWithValue(() => now),
          areasRemoteProvider.overrideWithValue(
            FakeAreasRemote()..putError = const SyncNetworkException(),
          ),
          goalsRemoteProvider.overrideWithValue(
            FakeGoalsRemote()..putError = const SyncNetworkException(),
          ),
          timeEntriesRemoteProvider.overrideWithValue(
            FakeTimeEntriesRemote()..putError = const SyncNetworkException(),
          ),
          habitsRemoteProvider.overrideWithValue(
            FakeHabitsRemote()..putError = const SyncNetworkException(),
          ),
          habitChecksRemoteProvider.overrideWithValue(
            FakeHabitChecksRemote()..putError = const SyncNetworkException(),
          ),
          connectivityStreamProvider.overrideWith(
            (ref) => const Stream.empty(),
          ),
        ],
        child: MaterialApp(
          theme: buildForgeTheme(),
          home: Scaffold(body: LogTimeSheet(date: today)),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets(
    'starts a local timer without a block and creates no outbox entry (S3)',
    (tester) async {
      final db = AppDatabase(NativeDatabase.memory());
      addTearDown(db.close);
      final timerRepo = DriftRunningTimerRepository(db);

      await pumpSheet(tester, db);

      await tester.tap(find.text('Iniciar cronómetro'));
      await tester.pumpAndSettle();

      final active = await timerRepo.getActive();
      expect(active, isNotNull);
      expect(active!.startedAt, now);
      expect(active.blockId, isNull);
      expect(active.goalId, isNull);
      expect(await db.select(db.syncOutbox).get(), isEmpty);
    },
  );

  testWidgets(
    'logs a manual entry without a block, allowing overlaps (A2), and enqueues outbox (S3)',
    (tester) async {
      final db = AppDatabase(NativeDatabase.memory());
      addTearDown(db.close);
      final areaRepo = DriftAreaRepository(db);
      final goalRepo = DriftGoalRepository(db);
      final entryRepo = DriftTimeEntryRepository(db);

      final carrera = await areaRepo.create(name: 'Carrera', color: '#D4A373');
      final goal = await goalRepo.upsert(
        areaId: carrera.id,
        title: 'Conseguir trabajo',
        metricCurrent: 0,
        metricTarget: 5,
        metricUnit: 'entrevistas',
        weeklyHoursTarget: 6,
      );
      // Existing overlapping entry at the default 09:00–10:00 window (A2).
      final existing = await entryRepo.create(
        startedAt: DateTime(2026, 11, 30, 9, 0).toUtc(),
        endedAt: DateTime(2026, 11, 30, 10, 0).toUtc(),
      );
      await db.delete(db.syncOutbox).go();

      await pumpSheet(tester, db);

      await tester.tap(find.text('Entrada manual'));
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const ValueKey('entry-goal-dropdown')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Conseguir trabajo').last);
      await tester.pumpAndSettle();

      await tester.ensureVisible(find.text('Guardar registro'));
      await tester.tap(find.text('Guardar registro'));
      await tester.pumpAndSettle();

      final entries = await entryRepo.watchAll().first;
      expect(entries, hasLength(2));
      final added = entries.singleWhere((e) => e.id != existing.id);
      expect(added.goalId, goal.id);
      expect(added.blockId, isNull);

      final outbox = await db.select(db.syncOutbox).get();
      expect(outbox.map((o) => (o.entity, o.entityId)), [
        ('time_entry', added.id),
      ]);
    },
  );
}
