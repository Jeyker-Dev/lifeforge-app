import '../../day/domain/time_block.dart';
import '../domain/time_entry.dart';

/// Threshold above which stopping an unblocked timer prompts end-time review
/// ("varias horas sin bloque", S4).
const longUnblockedTimerThreshold = Duration(hours: 3);

/// Formats the sum of [entries] durations as `"Forjaste X h Y min hoy"`.
String formatForgedToday(List<TimeEntry> entries) {
  var totalMinutes = 0;
  for (final entry in entries) {
    final diff = entry.endedAt.toUtc().difference(entry.startedAt.toUtc());
    if (diff.inMinutes > 0) {
      totalMinutes += diff.inMinutes;
    }
  }
  final hours = totalMinutes ~/ 60;
  final minutes = totalMinutes % 60;
  return 'Forjaste $hours h $minutes min hoy';
}

/// Formats a stopwatch elapsed duration as `mm:ss` or `hh:mm:ss`.
String formatElapsedStopwatch(Duration elapsed) {
  final safe = elapsed.isNegative ? Duration.zero : elapsed;
  final hours = safe.inHours;
  final minutes = safe.inMinutes.remainder(60).toString().padLeft(2, '0');
  final seconds = safe.inSeconds.remainder(60).toString().padLeft(2, '0');
  if (hours > 0) {
    return '${hours.toString().padLeft(2, '0')}:$minutes:$seconds';
  }
  return '$minutes:$seconds';
}

/// Returns whether stopping a timer at [endedAt] should offer adjusting the
/// end time before creating the [TimeEntry] (S4).
bool needsEndTimeAdjustment({
  required DateTime startedAt,
  required DateTime endedAt,
  TimeBlock? block,
}) {
  final elapsed = endedAt.toUtc().difference(startedAt.toUtc());
  if (block != null) {
    final planned = block.endAt.toUtc().difference(block.startAt.toUtc());
    return elapsed > planned;
  }
  return elapsed >= longUnblockedTimerThreshold;
}

/// Maps a [TimeEntryValidationReason] from the repository to Spanish UI copy.
String timeEntryValidationMessage(TimeEntryValidationReason reason) =>
    switch (reason) {
      TimeEntryValidationReason.invalidTimeRange =>
        'La hora de fin debe ser posterior a la de inicio.',
      TimeEntryValidationReason.goalNotFound =>
        'La meta seleccionada ya no existe.',
      TimeEntryValidationReason.blockNotFound =>
        'El bloque seleccionado ya no existe.',
      TimeEntryValidationReason.immutableEntry =>
        'Los registros de tiempo no se pueden editar.',
    };
