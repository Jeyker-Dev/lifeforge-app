import 'dart:io';

import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lifeforge/core/db/app_database.dart';
import 'package:lifeforge/features/tracking/data/drift_running_timer_repository.dart';
import 'package:lifeforge/features/tracking/domain/running_timer.dart';

void main() {
  test(
    'started timer survives closing and reopening database and creates no outbox row (S3)',
    () async {
      final tempDir = await Directory.systemTemp.createTemp('lifeforge_timer_');
      addTearDown(() => tempDir.delete(recursive: true));
      final dbFile = File('${tempDir.path}/lifeforge.sqlite');

      final startInstant = DateTime.utc(2026, 11, 30, 14, 0);
      final db1 = AppDatabase(NativeDatabase(dbFile));
      final repo1 = DriftRunningTimerRepository(db1, clock: () => startInstant);

      final started = await repo1.start(goalId: 'goal-1', blockId: 'block-1');
      expect(started.startedAt, startInstant);
      expect(started.goalId, 'goal-1');
      expect(started.blockId, 'block-1');
      expect(await db1.select(db1.syncOutbox).get(), isEmpty);
      await db1.close();

      // Reopen database (simulating app close / device reboot).
      final db2 = AppDatabase(NativeDatabase(dbFile));
      addTearDown(db2.close);
      final repo2 = DriftRunningTimerRepository(db2);

      final restored = await repo2.getActive();
      expect(restored, isNotNull);
      expect(restored!.id, started.id);
      expect(restored.startedAt, startInstant);
      expect(restored.goalId, 'goal-1');
      expect(restored.blockId, 'block-1');
      expect(await repo2.watchActive().first, restored);
    },
  );

  test(
    'stopping timer clears it, returns completed data, and writes nothing to outbox',
    () async {
      final db = AppDatabase(NativeDatabase.memory());
      addTearDown(db.close);
      var now = DateTime.utc(2026, 11, 30, 14, 0);
      final repo = DriftRunningTimerRepository(db, clock: () => now);

      await repo.start(goalId: 'goal-1', blockId: 'block-1');
      now = DateTime.utc(2026, 11, 30, 14, 45);
      final completed = await repo.stop();

      expect(completed.startedAt, DateTime.utc(2026, 11, 30, 14, 0));
      expect(completed.endedAt, DateTime.utc(2026, 11, 30, 14, 45));
      expect(completed.goalId, 'goal-1');
      expect(completed.blockId, 'block-1');
      expect(await repo.getActive(), isNull);
      expect(await repo.watchActive().first, isNull);
      expect(await db.select(db.syncOutbox).get(), isEmpty);
    },
  );

  test(
    'starting a second timer while one is running is rejected without overwriting',
    () async {
      final db = AppDatabase(NativeDatabase.memory());
      addTearDown(db.close);
      final t0 = DateTime.utc(2026, 11, 30, 14, 0);
      final repo = DriftRunningTimerRepository(db, clock: () => t0);

      final first = await repo.start(goalId: 'goal-1', blockId: 'block-1');

      await expectLater(
        repo.start(goalId: 'goal-2'),
        throwsA(isA<RunningTimerAlreadyActiveException>()),
      );

      final active = await repo.getActive();
      expect(active, first);
    },
  );

  test(
    'stopping when no timer is active throws RunningTimerNotActiveException',
    () async {
      final db = AppDatabase(NativeDatabase.memory());
      addTearDown(db.close);
      final repo = DriftRunningTimerRepository(db);

      await expectLater(
        repo.stop(),
        throwsA(isA<RunningTimerNotActiveException>()),
      );
    },
  );
}
