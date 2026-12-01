import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mediclara/routes.dart';
import 'package:mediclara/screens/dose_alert_screen.dart';
import 'package:mediclara/state/app_state.dart';

import 'test_utils.dart';

/// RF-05: la alerta de toma se abre sola al llegar la hora, o al abrir la app
/// si la hora ya pasó y la toma sigue sin marcar.
void main() {
  late TimeOfDay now;

  AppState reminderState() => AppState.demo(
        clock: () => now,
        today: () => DateTime(2026, 11, 10),
      )..remindersEnabled = true;

  Finder alert() => find.byType(DoseAlertScreen);

  testWidgets('Antes de la hora no salta ninguna alerta', (t) async {
    now = const TimeOfDay(hour: 8, minute: 30);
    await pumpApp(t, state: reminderState());
    expect(alert(), findsNothing);
  });

  testWidgets('Salta sola cuando llega la hora (app abierta)', (t) async {
    final h = t.ensureSemantics();
    now = const TimeOfDay(hour: 8, minute: 59);
    await pumpApp(t, state: reminderState());
    expect(alert(), findsNothing);

    now = const TimeOfDay(hour: 9, minute: 0);
    await t.pump(const Duration(seconds: 21));
    await t.pumpAndSettle();
    expect(alert(), findsOneWidget);
    expect(find.text('Es la hora de tu medicación'), findsOneWidget);
    // El medicamento se ve en grande y TalkBack lo lee en una frase.
    expect(find.text('Paracetamol'), findsOneWidget);
    expect(find.text('1 pastilla · 09:00'), findsOneWidget);
    expect(find.bySemanticsLabel('Paracetamol · 1 pastilla · 09:00'),
        findsOneWidget);
    h.dispose();
  });

  testWidgets('Al abrir la app con una toma atrasada, avisa y lo explica',
      (t) async {
    now = const TimeOfDay(hour: 11, minute: 30);
    await pumpApp(t, state: reminderState());
    expect(alert(), findsOneWidget);
    expect(find.text('Tienes una toma sin marcar'), findsOneWidget);
    expect(find.textContaining('Era a las 09:00'), findsOneWidget);
  });

  testWidgets('Una toma ya marcada no avisa', (t) async {
    now = const TimeOfDay(hour: 9, minute: 30);
    final s = reminderState();
    s.markTaken(s.byId(2));
    await pumpApp(t, state: s);
    expect(alert(), findsNothing);
  });

  testWidgets('«Ya me lo he tomado» la marca y no vuelve a saltar', (t) async {
    now = const TimeOfDay(hour: 9, minute: 0);
    final s = await pumpApp(t, state: reminderState());
    await t.tap(find.text('Ya me lo he tomado'));
    await t.pumpAndSettle();
    expect(s.byId(2).isTaken, isTrue);

    await t.pump(const Duration(seconds: 21));
    await t.pumpAndSettle();
    expect(alert(), findsNothing);
    await t.pump(const Duration(seconds: 11)); // cierra el aviso «Deshacer»
  });

  testWidgets('«Recordar en 15 min» vuelve a avisar a los 15 minutos',
      (t) async {
    now = const TimeOfDay(hour: 9, minute: 0);
    await pumpApp(t, state: reminderState());
    await t.tap(find.text('Recordar en 15 min'));
    await t.pumpAndSettle();
    expect(find.text('Te lo recordaremos a las 09:15'), findsOneWidget);

    now = const TimeOfDay(hour: 9, minute: 10);
    await t.pump(const Duration(seconds: 21));
    await t.pumpAndSettle();
    expect(alert(), findsNothing, reason: 'aún no han pasado 15 min');

    now = const TimeOfDay(hour: 9, minute: 15);
    await t.pump(const Duration(seconds: 21));
    await t.pumpAndSettle();
    expect(alert(), findsOneWidget);
  });

  testWidgets('Cerrar con «Atrás» no pierde el aviso: se aplaza 15 min',
      (t) async {
    now = const TimeOfDay(hour: 9, minute: 0);
    final s = await pumpApp(t, state: reminderState());
    await t.binding.handlePopRoute();
    await t.pumpAndSettle();
    expect(alert(), findsNothing);
    expect(find.text('Te lo recordaremos a las 09:15'), findsOneWidget);
    expect(s.byId(2).isTaken, isFalse);
    await t.pump(const Duration(seconds: 11));
  });

  testWidgets(
      'Desde la alerta, la toma de la noche por la mañana pide confirmar (T4)',
      (t) async {
    now = const TimeOfDay(hour: 10, minute: 33);
    final s =
        AppState.demo(clock: () => now, today: () => DateTime(2026, 11, 10));
    s.markTaken(s.byId(2));
    await pumpApp(t, route: Routes.alert, state: s);
    expect(find.textContaining('Atorvastatina'), findsOneWidget);
    // Paracetamol (09:00) ya hecho → la demostración abre Atorvastatina 22:00.
    await t.tap(find.text('Ya me lo he tomado'));
    await t.pumpAndSettle();
    expect(find.text('Aún no es la hora'), findsOneWidget);
    await t.tap(find.text('No, esperar'));
    await t.pumpAndSettle();
    expect(s.byId(3).isTaken, isFalse);
  });

  testWidgets('Si se adelanta, la etiqueta dice que fue antes de su hora',
      (t) async {
    now = const TimeOfDay(hour: 10, minute: 33);
    final s =
        AppState.demo(clock: () => now, today: () => DateTime(2026, 11, 10));
    s.markTaken(s.byId(3)); // Atorvastatina, programada a las 22:00
    await pumpApp(t, state: s);
    await t.scrollUntilVisible(
        find.text('Tomado a las 10:33, antes de su hora (22:00)'), 200);
    expect(find.text('Tomado a las 10:33, antes de su hora (22:00)'),
        findsOneWidget);
  });

  test('Un medicamento añadido con la hora ya pasada no avisa hasta mañana',
      () {
    now = const TimeOfDay(hour: 15, minute: 0);
    final s = reminderState();
    s.markTaken(s.byId(2)); // Paracetamol ya tomado
    s.add(
        name: 'Omeprazol',
        type: MedType.pastilla,
        time: const TimeOfDay(hour: 8, minute: 0),
        dose: '1 pastilla');
    expect(s.dueForAlert, isNull);
  });
}
