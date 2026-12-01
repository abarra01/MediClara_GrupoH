import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mediclara/screens/dose_alert_screen.dart';
import 'package:mediclara/state/app_state.dart';

import 'test_utils.dart';

/// Cada medicamento pendiente tiene SU alerta. Si hay varios, salen de uno
/// en uno: al cerrar una (tomado, recordar o «Atrás») salta la siguiente, y
/// «Ya me lo he tomado» marca solo el medicamento de esa alerta.
void main() {
  late TimeOfDay now;

  /// Demo: Enalapril 08:00 (tomado), Paracetamol 09:00, Atorvastatina 22:00.
  /// Se añade Vitamina D a las 09:30: a las 10:00 hay DOS tomas pendientes.
  (AppState, Medication) twoDue() {
    final s =
        AppState.demo(clock: () => now, today: () => DateTime(2026, 11, 10))
          ..remindersEnabled = true;
    now = const TimeOfDay(hour: 8, minute: 0); // añadida antes de su hora
    final vit = s.add(
        name: 'Vitamina D',
        type: MedType.pastilla,
        time: const TimeOfDay(hour: 9, minute: 30),
        dose: '1 pastilla');
    now = const TimeOfDay(hour: 10, minute: 0);
    return (s, vit);
  }

  String? alertFor(WidgetTester t) {
    final f = find.byType(DoseAlertScreen);
    if (f.evaluate().isEmpty) return null;
    return t.widget<DoseAlertScreen>(f).medId.toString();
  }

  Future<void> tapAndSettle(WidgetTester t, String text) async {
    await t.tap(find.text(text));
    await t.pumpAndSettle();
  }

  testWidgets('Dos pendientes: una alerta por medicamento, de una en una',
      (t) async {
    final (s, vit) = twoDue();
    await pumpApp(t, state: s);

    // 1.ª alerta: Paracetamol (09:00), y avisa de que queda otra.
    expect(alertFor(t), '2');
    expect(find.text('Paracetamol'), findsOneWidget);
    expect(find.text('Después verás el aviso de 1 medicamento más.'),
        findsOneWidget);
    await tapAndSettle(t, 'Ya me lo he tomado');
    expect(s.byId(2).isTaken, isTrue);
    expect(vit.isTaken, isFalse, reason: 'solo se marca el de la alerta');

    // 2.ª alerta, enseguida: Vitamina D.
    expect(alertFor(t), '${vit.id}');
    expect(find.text('Vitamina D'), findsOneWidget);
    expect(find.textContaining('Después verás'), findsNothing);
    await tapAndSettle(t, 'Ya me lo he tomado');
    expect(vit.isTaken, isTrue);

    // No quedan más; el resto no se ha tocado.
    expect(alertFor(t), isNull);
    expect(s.byId(3).isTaken, isFalse); // Atorvastatina (22:00)
    expect(hhmm(s.byId(1).takenAt!), '08:05'); // Enalapril, como estaba
    await t.pump(const Duration(seconds: 11));
  });

  testWidgets(
      'Aplazar la primera: sale la segunda; la primera vuelve a los '
      '15 min', (t) async {
    final (s, vit) = twoDue();
    await pumpApp(t, state: s);
    expect(alertFor(t), '2');
    await tapAndSettle(t, 'Recordar en 15 min');
    expect(s.byId(2).isTaken, isFalse);

    expect(alertFor(t), '${vit.id}');
    await tapAndSettle(t, 'Ya me lo he tomado');
    expect(vit.isTaken, isTrue);
    expect(s.byId(2).isTaken, isFalse);
    expect(alertFor(t), isNull, reason: 'Paracetamol está aplazado');

    now = const TimeOfDay(hour: 10, minute: 15);
    await t.pump(const Duration(seconds: 21));
    await t.pumpAndSettle();
    expect(alertFor(t), '2');
    await tapAndSettle(t, 'Ya me lo he tomado');
    expect(s.byId(2).isTaken, isTrue);
    await t.pump(const Duration(seconds: 11));
  });

  testWidgets('«Atrás» en la primera también da paso a la segunda', (t) async {
    final (s, vit) = twoDue();
    await pumpApp(t, state: s);
    await t.binding.handlePopRoute();
    await t.pumpAndSettle();
    expect(alertFor(t), '${vit.id}');
    expect(s.byId(2).isTaken, isFalse);
    expect(s.byId(2).snoozedUntil, isNotNull);
    await t.pump(const Duration(seconds: 11));
  });

  testWidgets('Tres pendientes: tres alertas seguidas, cada una la suya',
      (t) async {
    final (s, vit) = twoDue();
    now = const TimeOfDay(hour: 8, minute: 0);
    final omep = s.add(
        name: 'Omeprazol',
        type: MedType.pastilla,
        time: const TimeOfDay(hour: 9, minute: 45),
        dose: '1 pastilla');
    now = const TimeOfDay(hour: 10, minute: 0);
    await pumpApp(t, state: s);
    expect(find.text('Después verás el aviso de 2 medicamentos más.'),
        findsOneWidget);
    final seen = <String>[];
    for (var i = 0; i < 3; i++) {
      seen.add(alertFor(t)!);
      await tapAndSettle(t, 'Ya me lo he tomado');
    }
    expect(seen, ['2', '${vit.id}', '${omep.id}']);
    expect([s.byId(2), vit, omep].every((m) => m.isTaken), isTrue);
    expect(alertFor(t), isNull);
    await t.pump(const Duration(seconds: 11));
  });

  testWidgets(
      '«Deshacer» de la primera, con la segunda abierta, solo '
      'desmarca la primera', (t) async {
    final (s, vit) = twoDue();
    await pumpApp(t, state: s);
    await tapAndSettle(t, 'Ya me lo he tomado');
    expect(alertFor(t), '${vit.id}');
    // El aviso de la primera se ve encima de la segunda alerta.
    expect(find.text('Paracetamol marcado como tomado a las 10:00'),
        findsOneWidget);
    await tapAndSettle(t, 'Deshacer');
    expect(s.byId(2).isTaken, isFalse);
    expect(vit.isTaken, isFalse);
    expect(alertFor(t), '${vit.id}', reason: 'la segunda sigue abierta');
    await tapAndSettle(t, 'Ya me lo he tomado');
    expect(vit.isTaken, isTrue);
    expect(s.byId(2).isTaken, isFalse);
    await t.pump(const Duration(seconds: 11));
  });

  testWidgets(
      'Al abrir desde la notificación de un medicamento, su alerta '
      'va primero', (t) async {
    final (s, vit) = twoDue();
    s.preferredAlert = vit.id; // pulsó la notificación de Vitamina D
    await pumpApp(t, state: s);
    expect(alertFor(t), '${vit.id}');
    await tapAndSettle(t, 'Ya me lo he tomado');
    expect(vit.isTaken, isTrue);
    expect(s.byId(2).isTaken, isFalse);
    expect(alertFor(t), '2');
    await t.pump(const Duration(seconds: 11));
  });
}
