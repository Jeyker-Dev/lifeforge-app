import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lifeforge/app/theme.dart';
import 'package:lifeforge/core/db/app_database.dart';
import 'package:lifeforge/core/db/database_provider.dart';
import 'package:lifeforge/core/sync/providers.dart';
import 'package:lifeforge/features/areas/data/areas_remote.dart';
import 'package:lifeforge/features/areas/data/drift_area_repository.dart';
import 'package:lifeforge/features/areas/presentation/areas_screen.dart';

import '../../fakes.dart';

void main() {
  Future<void> pumpAreas(
    WidgetTester tester,
    AppDatabase db,
    FakeAreasRemote remote,
  ) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          appDatabaseProvider.overrideWithValue(db),
          areasRemoteProvider.overrideWithValue(remote),
          connectivityStreamProvider.overrideWith(
            (ref) => const Stream.empty(),
          ),
        ],
        child: MaterialApp(theme: buildForgeTheme(), home: const AreasScreen()),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets(
    'supports create, rename, change color, and delete with confirmation',
    (tester) async {
      final db = AppDatabase(NativeDatabase.memory());
      addTearDown(db.close);
      final remote = FakeAreasRemote()..putError = const SyncNetworkException();
      final repo = DriftAreaRepository(db);
      await repo.create(name: 'Salud', color: '#E07A5F');

      await pumpAreas(tester, db, remote);

      expect(find.text('Áreas'), findsOneWidget);

      await tester.tap(find.byTooltip('Opciones de Salud'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Renombrar'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), 'Bienestar');
      await tester.tap(find.text('Guardar'));
      await tester.pumpAndSettle();

      expect(find.text('Bienestar'), findsOneWidget);

      await tester.tap(find.byTooltip('Opciones de Bienestar'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Cambiar color'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Salvia'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Guardar'));
      await tester.pumpAndSettle();

      final row = (await db.select(db.areas).get()).single;
      expect(row.color, '#81B29A');

      await tester.tap(find.byTooltip('Opciones de Bienestar'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Eliminar'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, 'Eliminar'));
      await tester.pumpAndSettle();

      expect(find.text('Bienestar'), findsNothing);
      expect(find.text('Aún no tienes áreas.'), findsOneWidget);
    },
  );
}
