import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lifeforge/app/theme.dart';
import 'package:lifeforge/features/day/domain/time_block.dart';
import 'package:lifeforge/features/tracking/presentation/end_time_adjust_dialog.dart';

void main() {
  testWidgets(
    'EndTimeAdjustDialog offers block end and custom end time, and Cancel returns null (S4)',
    (tester) async {
      DateTime? result = DateTime.utc(2000);
      final block = TimeBlock(
        id: 'b-1',
        date: DateTime.utc(2026, 11, 30),
        startAt: DateTime(2026, 11, 30, 9, 0).toUtc(),
        endAt: DateTime(2026, 11, 30, 10, 0).toUtc(),
        kind: TimeBlockKind.goal,
        goalId: 'g-1',
        title: 'Estudiar',
        updatedAt: DateTime.utc(2026, 11, 30, 8),
      );
      final startedAt = DateTime(2026, 11, 30, 9, 0).toUtc();
      final proposedEnd = DateTime(2026, 11, 30, 10, 45).toUtc();

      await tester.pumpWidget(
        MaterialApp(
          theme: buildForgeTheme(),
          home: Builder(
            builder: (context) => Scaffold(
              body: Column(
                children: [
                  TextButton(
                    onPressed: () async {
                      result = await showEndTimeAdjustDialog(
                        context,
                        startedAt: startedAt,
                        proposedEndAt: proposedEnd,
                        block: block,
                      );
                    },
                    child: const Text('Abrir'),
                  ),
                ],
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('Abrir'));
      await tester.pumpAndSettle();

      expect(find.text('Ajustar hora de fin'), findsOneWidget);
      expect(find.text('Fin del bloque (10:00)'), findsOneWidget);

      // Cancel keeps result null.
      await tester.tap(find.text('Cancelar'));
      await tester.pumpAndSettle();
      expect(result, isNull);

      // Reopen, pick planned block end, and confirm.
      await tester.tap(find.text('Abrir'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Fin del bloque (10:00)'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Guardar entrada'));
      await tester.pumpAndSettle();

      expect(result, block.endAt);
    },
  );
}
