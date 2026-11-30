import '../domain/time_block.dart';

const _weekdays = [
  'Lunes',
  'Martes',
  'Miércoles',
  'Jueves',
  'Viernes',
  'Sábado',
  'Domingo',
];

const _months = [
  'enero',
  'febrero',
  'marzo',
  'abril',
  'mayo',
  'junio',
  'julio',
  'agosto',
  'septiembre',
  'octubre',
  'noviembre',
  'diciembre',
];

/// Normalizes [date] to midnight in local calendar time.
DateTime normalizeLocalDate(DateTime date) =>
    DateTime(date.year, date.month, date.day);

/// Formats a calendar date in Spanish (e.g. `"Lunes 23 de noviembre"`).
String formatDayHeaderDate(DateTime date, {DateTime? referenceDate}) {
  final local = normalizeLocalDate(date);
  final ref = normalizeLocalDate(referenceDate ?? DateTime.now());
  final weekday = _weekdays[local.weekday - 1];
  final month = _months[local.month - 1];
  if (local.year != ref.year) {
    return '$weekday ${local.day} de $month de ${local.year}';
  }
  return '$weekday ${local.day} de $month';
}

/// Formats an instant in local 24-hour `HH:mm` format.
String formatTimeOfDay24(DateTime instant) {
  final local = instant.toLocal();
  final h = local.hour.toString().padLeft(2, '0');
  final m = local.minute.toString().padLeft(2, '0');
  return '$h:$m';
}

/// Formats a block's local 24-hour time range, annotating overnight blocks (A4).
String formatBlockTimeRange(DateTime startAt, DateTime endAt) {
  final startLocal = startAt.toLocal();
  final endLocal = endAt.toLocal();
  final startDay = DateTime(startLocal.year, startLocal.month, startLocal.day);
  final endDay = DateTime(endLocal.year, endLocal.month, endLocal.day);
  final dayDiff = endDay.difference(startDay).inDays;
  final range =
      '${formatTimeOfDay24(startLocal)} – ${formatTimeOfDay24(endLocal)}';
  return dayDiff > 0 ? '$range (+$dayDiff d)' : range;
}

/// Formats the duration between [startAt] and [endAt] as `"45 min"`, `"1 h"`,
/// or `"1 h 30 min"`.
String formatBlockDuration(DateTime startAt, DateTime endAt) {
  final minutes = endAt.toUtc().difference(startAt.toUtc()).inMinutes;
  if (minutes <= 0) return '0 min';
  final h = minutes ~/ 60;
  final m = minutes % 60;
  if (h > 0 && m > 0) return '$h h $m min';
  if (h > 0) return '$h h';
  return '$m min';
}

/// Localized Spanish label for a [ProtectedBlockKind].
String protectedBlockKindLabel(ProtectedBlockKind kind) => switch (kind) {
  ProtectedBlockKind.rest => 'Descanso',
  ProtectedBlockKind.sleep => 'Sueño',
  ProtectedBlockKind.buffer => 'Margen',
};

/// Maps a [TimeBlockValidationReason] from the repository to Spanish UI copy.
String timeBlockValidationMessage(TimeBlockValidationReason reason) =>
    switch (reason) {
      TimeBlockValidationReason.invalidTimeRange =>
        'La hora de fin debe ser posterior a la de inicio.',
      TimeBlockValidationReason.invalidTitle =>
        'Ingresa un título entre 1 y $maxTimeBlockTitleLength caracteres.',
      TimeBlockValidationReason.missingGoal =>
        'Elige una meta para este bloque.',
      TimeBlockValidationReason.unexpectedProtectedKind =>
        'Un bloque de meta no puede tener tipo protegido.',
      TimeBlockValidationReason.missingProtectedKind =>
        'Elige un tipo de tiempo protegido.',
      TimeBlockValidationReason.unexpectedGoalReference =>
        'Un bloque protegido no puede apuntar a una meta.',
      TimeBlockValidationReason.inactiveOrMissingGoal =>
        'La meta seleccionada ya no está disponible.',
      TimeBlockValidationReason.goalActionNotFound =>
        'La acción seleccionada ya no existe.',
      TimeBlockValidationReason.goalActionGoalMismatch =>
        'La acción no pertenece a la meta seleccionada.',
      TimeBlockValidationReason.overlappingBlock =>
        'Este horario se solapa con otro bloque de este día.',
    };

/// Formats an all-or-nothing [TimeBlockCopyConflictException] with the first
/// conflicting block's title and source time range.
String timeBlockCopyConflictMessage(TimeBlockCopyConflictException error) {
  final range = formatBlockTimeRange(error.sourceStartAt, error.sourceEndAt);
  final detail = switch (error.reason) {
    TimeBlockValidationReason.overlappingBlock =>
      'se solapa con un bloque existente de este día',
    TimeBlockValidationReason.inactiveOrMissingGoal =>
      'su meta fue eliminada o ya no está activa',
    TimeBlockValidationReason.goalActionNotFound => 'su acción fue eliminada',
    TimeBlockValidationReason.goalActionGoalMismatch =>
      'su acción ya no pertenece a la meta seleccionada',
    _ => error.message,
  };
  return 'Conflicto en "${error.blockTitle}" ($range): $detail. '
      'No se copió ningún bloque.';
}
