import 'package:flutter/material.dart';

import '../../../app/theme.dart';
import '../../day/domain/time_block.dart';
import '../../day/presentation/day_formatting.dart';

/// Prompts the user to keep or adjust the end time before creating a
/// [TimeEntry] when a timer exceeded its planned block or ran for several hours
/// without a block (S4).
Future<DateTime?> showEndTimeAdjustDialog(
  BuildContext context, {
  required DateTime startedAt,
  required DateTime proposedEndAt,
  TimeBlock? block,
}) {
  return showDialog<DateTime>(
    context: context,
    builder: (context) => _EndTimeAdjustDialog(
      startedAt: startedAt,
      proposedEndAt: proposedEndAt,
      block: block,
    ),
  );
}

class _EndTimeAdjustDialog extends StatefulWidget {
  const _EndTimeAdjustDialog({
    required this.startedAt,
    required this.proposedEndAt,
    this.block,
  });

  final DateTime startedAt;
  final DateTime proposedEndAt;
  final TimeBlock? block;

  @override
  State<_EndTimeAdjustDialog> createState() => _EndTimeAdjustDialogState();
}

class _EndTimeAdjustDialogState extends State<_EndTimeAdjustDialog> {
  late DateTime _chosenEndUtc;
  String? _errorText;

  @override
  void initState() {
    super.initState();
    _chosenEndUtc = widget.proposedEndAt.toUtc();
  }

  Future<void> _pickCustomTime() async {
    final currentLocal = _chosenEndUtc.toLocal();
    final picked = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(currentLocal),
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(alwaysUse24HourFormat: true),
        child: child!,
      ),
    );
    if (picked == null) return;

    final startLocal = widget.startedAt.toLocal();
    var candidateLocal = DateTime(
      startLocal.year,
      startLocal.month,
      startLocal.day,
      picked.hour,
      picked.minute,
    );
    if (!candidateLocal.isAfter(startLocal)) {
      candidateLocal = candidateLocal.add(const Duration(days: 1));
    }
    setState(() {
      _chosenEndUtc = candidateLocal.toUtc();
      _errorText = null;
    });
  }

  void _confirm() {
    if (!_chosenEndUtc.isAfter(widget.startedAt.toUtc())) {
      setState(
        () => _errorText = 'La hora de fin debe ser posterior a la de inicio.',
      );
      return;
    }
    Navigator.of(context).pop(_chosenEndUtc);
  }

  @override
  Widget build(BuildContext context) {
    final block = widget.block;
    final startUtc = widget.startedAt.toUtc();
    final blockEndUsable =
        block != null && block.endAt.toUtc().isAfter(startUtc);
    final plannedDuration = block == null
        ? null
        : formatBlockDuration(block.startAt, block.endAt);
    final promptMessage = block != null
        ? 'Llevas más tiempo que el bloque planificado ($plannedDuration). ¿A qué hora terminaste?'
        : 'El cronómetro lleva varias horas corriendo. ¿A qué hora terminaste?';

    return AlertDialog(
      backgroundColor: ForgeColors.surfaceHigh,
      title: const Text(
        'Ajustar hora de fin',
        style: TextStyle(color: ForgeColors.onSurface),
      ),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            promptMessage,
            style: const TextStyle(color: ForgeColors.onSurfaceMuted),
          ),
          const SizedBox(height: 12),
          Text(
            'Inicio: ${formatTimeOfDay24(widget.startedAt)} · Fin elegido: ${formatTimeOfDay24(_chosenEndUtc)}',
            style: const TextStyle(
              color: ForgeColors.onSurface,
              fontWeight: FontWeight.w600,
              fontFeatures: [FontFeature.tabularFigures()],
            ),
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              ActionChip(
                label: Text(
                  'Ahora (${formatTimeOfDay24(widget.proposedEndAt)})',
                ),
                onPressed: () => setState(() {
                  _chosenEndUtc = widget.proposedEndAt.toUtc();
                  _errorText = null;
                }),
              ),
              if (blockEndUsable)
                ActionChip(
                  label: Text(
                    'Fin del bloque (${formatTimeOfDay24(block.endAt)})',
                  ),
                  onPressed: () => setState(() {
                    _chosenEndUtc = block.endAt.toUtc();
                    _errorText = null;
                  }),
                ),
              ActionChip(
                label: const Text('Elegir hora'),
                onPressed: _pickCustomTime,
              ),
            ],
          ),
          if (_errorText != null) ...[
            const SizedBox(height: 8),
            Text(
              _errorText!,
              style: const TextStyle(color: ForgeColors.negative, fontSize: 12),
            ),
          ],
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text(
            'Cancelar',
            style: TextStyle(color: ForgeColors.onSurfaceMuted),
          ),
        ),
        FilledButton(onPressed: _confirm, child: const Text('Guardar entrada')),
      ],
    );
  }
}
