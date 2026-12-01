import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mediclara/services/reminder_notifications.dart';
import 'package:mediclara/state/app_state.dart';

import 'test_utils.dart';

/// Desmarcar una toma ya hecha (cuando el aviso «Deshacer» ha desaparecido),
/// siempre con confirmación.
void main() {
  AppState state(TimeOfDay now) =>
      AppState.demo(clock: () => now, today: () => DateTime(2026, 11, 10));

  Future<void> tapUnmark(WidgetTester t) async {
    final f = find.bySemanticsLabel(RegExp('Desmarcar Atorvastatina'));
    await t.ensureVisible(f);
    await t.pumpAndSettle();
    await t.tap(f);
    await t.pumpAndSettle();
  }

  Future<AppState> openWithNightTaken(WidgetTester t) async {
    final s = state(const TimeOfDay(hour: 10, minute: 33));
    s.markTaken(s.byId(3)); // Atorvastatina 22:00, marcada por error
    await pumpApp(t, state: s, size: const Size(412, 1600));
    return s;
  }

  testWidgets('Las tomas hechas tienen «Desmarcar» con nombre accesible',
      (t) async {
    final h = t.ensureSemantics();
    await openWithNightTaken(t);
    expect(find.bySemanticsLabel('Desmarcar Atorvastatina: vuelve a pendiente'),
        findsOneWidget);
    // Las pendientes no lo tienen.
    expect(
        find.bySemanticsLabel(RegExp('Desmarcar Paracetamol')), findsNothing);
    h.dispose();
  });

  testWidgets('Pide confirmación y «No» no cambia nada', (t) async {
    final s = await openWithNightTaken(t);
    await tapUnmark(t);
    expect(find.text('¿Desmarcar Atorvastatina?'), findsOneWidget);
    await t.tap(find.text('No, dejarlo como tomado'));
    await t.pumpAndSettle();
    expect(s.byId(3).isTaken, isTrue);
  });

  testWidgets('«Sí, desmarcar» la deja pendiente y lo dice', (t) async {
    final s = await openWithNightTaken(t);
    await tapUnmark(t);
    await t.tap(find.text('Sí, desmarcar'));
    await t.pumpAndSettle();
    expect(s.byId(3).isTaken, isFalse);
    expect(find.text('Atorvastatina vuelve a estar pendiente'), findsOneWidget);
    await t.pump(const Duration(seconds: 11));
  });

  testWidgets('El diálogo funciona con la letra al 200 %', (t) async {
    final s = state(const TimeOfDay(hour: 10, minute: 33));
    s.markTaken(s.byId(3));
    await pumpApp(t,
        state: s, systemTextScale: 2.0, size: const Size(412, 4000));
    await tapUnmark(t);
    expect(t.takeException(), isNull);
    expect(find.text('Sí, desmarcar'), findsOneWidget);
  });

  test('Desmarcar antes de su hora avisa a su hora, no en 15 min', () {
    final s = state(const TimeOfDay(hour: 10, minute: 33));
    s.markTaken(s.byId(3));
    s.undoTaken(s.byId(3));
    expect(s.byId(3).snoozedUntil, isNull);
    final plan = planReminders(s).where((r) => r.medId == 3).toList();
    expect(plan.first.at, DateTime(2026, 11, 10, 22, 0));
    expect(plan.any((r) => r.snoozed), isFalse);
  });

  test('Desmarcar una toma ya vencida vuelve a avisar en 15 min', () {
    final s = state(const TimeOfDay(hour: 10, minute: 0));
    s.markTaken(s.byId(2)); // Paracetamol 09:00
    s.undoTaken(s.byId(2));
    expect(s.byId(2).snoozedUntil, DateTime(2026, 11, 10, 10, 15));
  });
}
