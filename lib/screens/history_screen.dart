import 'package:flutter/material.dart';

import '../state/app_state.dart';
import '../theme/app_palette.dart';
import '../widgets/components.dart';

// ============================================================
// DÍAS ANTERIORES: qué se tomó cada día (responde a «¿ayer me la tomé?»,
// la duda que puede llevar a repetir una dosis; riesgo 4 de la semana 2).
// ============================================================
class HistoryScreen extends StatelessWidget {
  const HistoryScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final t = Theme.of(context).textTheme;
    final p = AppPalette.of(context);
    final days = state.pastDays;

    return Scaffold(
      appBar: AppBar(
        leading: IconButton(
          tooltip: 'Atrás',
          icon: const Icon(Icons.arrow_back),
          onPressed: () => Navigator.pop(context),
        ),
      ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(Gap.m),
          children: [
            const ScreenTitle('Días anteriores',
                subtitle: 'Lo que marcaste como tomado cada día.'),
            const SizedBox(height: Gap.m),
            if (days.isEmpty)
              Container(
                padding: const EdgeInsets.all(Gap.m),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(Gap.radius),
                  border: Border.all(color: p.border, width: 1.5),
                ),
                child: Text(
                    'Todavía no hay días anteriores. Mañana podrás ver aquí lo '
                    'que te tomaste hoy.',
                    style: t.bodyLarge),
              ),
            for (final (day, records) in days) ...[
              _DayHeader(day: day, records: records),
              const SizedBox(height: Gap.xs),
              // semanticContainer: false → cada toma es un elemento propio
              // para TalkBack (si no, Card las leería todas de golpe).
              Card(
                semanticContainer: false,
                child: Column(children: [
                  for (var i = 0; i < records.length; i++) ...[
                    if (i > 0) const Divider(height: 1),
                    _RecordRow(r: records[i]),
                  ],
                ]),
              ),
              const SizedBox(height: Gap.l),
            ],
          ],
        ),
      ),
    );
  }
}

class _DayHeader extends StatelessWidget {
  const _DayHeader({required this.day, required this.records});
  final DateTime day;
  final List<DoseRecord> records;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final p = AppPalette.of(context);
    final done = records.where((r) => r.isTaken).length;
    final today = AppScope.of(context).today();
    final yesterday = DateTime(today.year, today.month, today.day - 1);
    final isYesterday = day.year == yesterday.year &&
        day.month == yesterday.month &&
        day.day == yesterday.day;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Semantics(
          header: true,
          container: true,
          child: Text(
              isYesterday ? 'Ayer, ${spanishDate(day)}' : spanishDate(day),
              style: t.titleLarge),
        ),
        Text('$done de ${records.length} tomas marcadas',
            style: t.bodyMedium!.copyWith(color: p.textSecondary)),
      ],
    );
  }
}

/// Una toma de ese día. Estado con icono + texto + color (RNF-A05) y una
/// sola frase para TalkBack.
class _RecordRow extends StatelessWidget {
  const _RecordRow({required this.r});
  final DoseRecord r;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final p = AppPalette.of(context);
    final status =
        r.isTaken ? 'Tomado a las ${hhmm(r.takenAt!)}' : 'Sin marcar';
    // «Sin marcar» no significa «no tomado»: ámbar, no rojo de error.
    final color = r.isTaken ? p.success : p.pending;
    return Semantics(
      container: true,
      label: '${r.name}: ${r.dose} a las ${hhmm(r.time)}. $status.',
      excludeSemantics: true,
      child: Padding(
        padding: const EdgeInsets.all(Gap.m),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Icon(r.isTaken ? Icons.check_circle : Icons.radio_button_unchecked,
              color: color, size: 28),
          const SizedBox(width: Gap.s),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(r.name, style: t.titleMedium),
                Text('${r.dose} · ${hhmm(r.time)}', style: t.bodySmall),
                const SizedBox(height: 4),
                Text(status, style: t.labelMedium!.copyWith(color: color)),
              ],
            ),
          ),
        ]),
      ),
    );
  }
}
