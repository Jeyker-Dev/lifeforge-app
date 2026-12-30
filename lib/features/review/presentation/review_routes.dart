import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../week/domain/weekly_summary.dart';
import 'review_step1_screen.dart';
import 'review_step2_screen.dart';
import 'review_step3_screen.dart';

/// Location of the weekly review ritual for the week starting [weekStart].
///
/// [sub] is `plan` (step 2) or `done` (step 3); null is step 1.
String reviewPath(DateTime weekStart, [String? sub]) {
  final y = weekStart.year.toString().padLeft(4, '0');
  final m = weekStart.month.toString().padLeft(2, '0');
  final d = weekStart.day.toString().padLeft(2, '0');
  final base = '/review/$y-$m-$d';
  return sub == null ? base : '$base/$sub';
}

WeekRange _weekOf(GoRouterState state) =>
    weekRangeForLocalDate(DateTime.parse(state.pathParameters['weekStart']!));

/// Route tree of the weekly review ritual (S1, S6): step 1, 2 and 3.
GoRoute reviewRitualRoute({GlobalKey<NavigatorState>? parentNavigatorKey}) =>
    GoRoute(
      path: '/review/:weekStart',
      parentNavigatorKey: parentNavigatorKey,
      builder: (context, state) => ReviewStep1Screen(week: _weekOf(state)),
      routes: [
        GoRoute(
          path: 'plan',
          builder: (context, state) => ReviewStep2Screen(week: _weekOf(state)),
        ),
        GoRoute(
          path: 'done',
          builder: (context, state) => ReviewStep3Screen(week: _weekOf(state)),
        ),
      ],
    );
