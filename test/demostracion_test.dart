import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mediclara/routes.dart';
import 'package:mediclara/screens/dose_alert_screen.dart';
import 'package:mediclara/state/app_state.dart';

import 'test_utils.dart';

/// «Demostración: simular aviso de toma» solo enseña la alerta: no marca ni
/// aplaza nada. Las alertas reales marcan SOLO el medicamento que avisó.
void main() {
  AppState state(TimeOfDay now) =>
      AppState.demo(clock: () => now, today: () => DateTime(2026, 11, 10));

  Map<int, bool> taken(AppState s) => {for (final m in s.meds) m.id: m.isTaken};

  Future<void> openDemo(WidgetTester t) async {
    await t.tap(find.text('Demostración: simular aviso de toma'));
    await t.pumpAndSettle();
    expect(find.byType(DoseAlertScreen), findsOneWidget);
    expect(find.textContaining('Demostración: los botones no marcan'),
        findsOneWidget);
  }

  testWidgets('Demostración: «Ya me lo he tomado» no marca ninguna toma',
      (t) async {
    final s = state(const TimeOfDay(hour: 9, minute: 0));
    final before = taken(s);
    await pumpApp(t, state: s);
    await openDemo(t);
    await t.tap(find.text('Ya me lo he tomado'));
    await t.pumpAndSettle();
    expect(taken(s), before);
    expect(find.text('Demostración: no se ha marcado ninguna toma.'),
        findsOneWidget);
    await t.pump(const Duration(seconds: 11));
  });

  testWidgets('Demostración con un medicamento de tarde añadido: no lo marca',
      (t) async {
    final s = state(const TimeOfDay(hour: 10, minute: 0));
    s.markTaken(s.byId(2)); // Paracetamol ya tomado
    final ibu = s.add(
        name: 'Ibuprofeno',
        type: MedType.pastilla,
        time: const TimeOfDay(hour: 15, minute: 0),
        dose: '1 pastilla');
    final before = taken(s);
    await pumpApp(t, state: s);
    await openDemo(t);
    expect(find.textContaining('Ibuprofeno'), findsOneWidget);
    await t.tap(find.text('Ya me lo he tomado'));
    await t.pumpAndSettle();
    expect(s.byId(ibu.id).isTaken, isFalse);
    expect(taken(s), before);
    await t.pump(const Duration(seconds: 11));
  });

  testWidgets('Demostración: «Recordar en 15 min» y «Atrás» no aplazan nada',
      (t) async {
    final s = state(const TimeOfDay(hour: 9, minute: 0));
    await pumpApp(t, state: s);
    await openDemo(t);
    await t.tap(find.text('Recordar en 15 min'));
    await t.pumpAndSettle();
    expect(s.meds.every((m) => m.snoozedUntil == null), isTrue);
    await openDemo(t);
    await t.binding.handlePopRoute();
    await t.pumpAndSettle();
    expect(find.byType(DoseAlertScreen), findsNothing);
    expect(s.meds.every((m) => m.snoozedUntil == null), isTrue);
    await t.pump(const Duration(seconds: 11));
  });

  testWidgets('Una alerta real marca SOLO el medicamento que avisó', (t) async {
    final s = state(const TimeOfDay(hour: 9, minute: 0))
      ..remindersEnabled = true;
    // Otro medicamento a la misma hora y uno de tarde: no deben marcarse.
    final vit = s.add(
        name: 'Vitamina D',
        type: MedType.pastilla,
        time: const TimeOfDay(hour: 9, minute: 0),
        dose: '1 pastilla');
    final ibu = s.add(
        name: 'Ibuprofeno',
        type: MedType.pastilla,
        time: const TimeOfDay(hour: 15, minute: 0),
        dose: '1 pastilla');
    await pumpApp(t, state: s);
    final alert = t.widget<DoseAlertScreen>(find.byType(DoseAlertScreen));
    expect(alert.demo, isFalse);
    final shown = s.byId(alert.medId);
    await t.tap(find.text('Ya me lo he tomado'));
    await t.pumpAndSettle();
    expect(shown.isTaken, isTrue);
    final others = [2, vit.id, ibu.id, 3].where((id) => id != shown.id);
    for (final id in others) {
      expect(s.byId(id).isTaken, isFalse, reason: s.byId(id).name);
    }
    await t.pump(const Duration(seconds: 11));
  });

  testWidgets('La alerta real (sin demostración) no muestra el aviso de demo',
      (t) async {
    await pumpApp(t, route: Routes.alert);
    expect(find.textContaining('Demostración'), findsNothing);
  });
}
