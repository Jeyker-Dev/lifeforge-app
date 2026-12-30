import '../../week/domain/weekly_summary.dart';

/// An area is neglected when its real hours are below this share of its
/// planned hours (A1, decided in L8).
const neglectedAreaThreshold = 0.5;

/// Whether an area with [planned] and [real] time is neglected (A1).
///
/// Real time strictly below 50 % of the planned time marks the area; exactly
/// 50 % does not. An area without planned time is never marked.
bool isAreaNeglected({required Duration planned, required Duration real}) {
  if (planned <= Duration.zero) return false;
  return real.inMicroseconds < planned.inMicroseconds * neglectedAreaThreshold;
}

/// Areas of [summary] that were neglected during its week (A1), in the
/// summary's order. Reuses the Phase 2 planned/real totals; nothing is
/// recomputed here.
List<AreaWeeklySummary> findNeglectedAreas(WeeklySummary summary) => [
  for (final area in summary.areas)
    if (isAreaNeglected(planned: area.planned, real: area.real)) area,
];
