// Frecuencias (todos los días / un día sí y otro no / algunos días y varias
// horas), registro de días anteriores, repetición del aviso y botón
// «Ya me lo he tomado» de la notificación.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mediclara/routes.dart';
import 'package:mediclara/screens/dose_alert_screen.dart';
import 'package:mediclara/services/reminder_notifications.dart';
import 'package:mediclara/state/app_state.dart';
import 'package:mediclara/state/app_storage.dart';

import 'semantics_utils.dart';
import 'test_utils.dart';

// 10/11/2026 es martes.
final tue = DateTime(2026, 11, 10);

void main() {
  late TimeOfDay now;
  late DateTime day;
  setUp(() {
    now = const TimeOfDay(hour: 8, minute: 30);
    day = tue;
  });
  AppState state() => AppState.demo(clock: () => now, today: () => day);

  // ================================================================ (7)
  group('Frecuencias', () {
    test('Cada frecuencia toca los días que debe', () {
      final daily = Medication(
          id: 1, name: 'a', type: MedType.pastilla, time: now, dose: '1');
      final alt = Medication(
          id: 2,
          name: 'b',
          type: MedType.pastilla,
          time: now,
          dose: '1',
          frequency: Frequency.alternate,
          startDay: tue);
      final wk = Medication(
          id: 3,
          name: 'c',
          type: MedType.pastilla,
          time: now,
          dose: '1',
          frequency: Frequency.weekdays,
          weekdays: {1, 3, 5});
      final days = [for (var i = 0; i < 4; i++) tue.add(Duration(days: i))];
      expect(days.map(daily.takesOn), [true, true, true, true]);
      expect(days.map(alt.takesOn), [true, false, true, false]);
      expect(days.map(wk.takesOn), [false, true, false, true]); // X y V
      expect(wk.frequencyLabel, 'Lunes, miércoles y viernes');
      expect(alt.frequencyLabel, 'Un día sí y otro no');
    });

    testWidgets('«Hoy» solo muestra (y cuenta) lo que toca hoy', (t) async {
      final s = state();
      s.add(
          name: 'Metotrexato',
          type: MedType.pastilla,
          time: const TimeOfDay(hour: 10, minute: 0),
          dose: '1 pastilla',
          frequency: Frequency.weekdays,
          weekdays: {3}); // miércoles
      await pumpApp(t, state: s, size: const Size(412, 1800));
      expect(find.text('Metotrexato'), findsNothing);
      expect(find.text('1 de 3 tomas hechas hoy'), findsOneWidget);

      await t.tap(find.text('Mi botiquín'));
      await t.pumpAndSettle();
      expect(find.text('Metotrexato'), findsOneWidget);
      expect(find.text('Pastilla · miércoles a las 10:00'), findsOneWidget);
    });

    test('Sin alerta ni aviso los días que no toca', () {
      now = const TimeOfDay(hour: 11, minute: 0);
      final s = state();
      final m = s.add(
          name: 'Metotrexato',
          type: MedType.pastilla,
          time: const TimeOfDay(hour: 10, minute: 0),
          dose: '1 pastilla',
          frequency: Frequency.weekdays,
          weekdays: {3});
      m.snoozedUntil = null;
      expect(s.dueAlerts.any((x) => x.id == m.id), isFalse);
      final plan = planReminders(s).where((r) => r.medId == m.id);
      expect(plan.every((r) => r.at.weekday == DateTime.wednesday), isTrue);
      expect(plan.where((r) => r.repeat == 0).first.at,
          DateTime(2026, 11, 11, 10, 0));
    });

    testWidgets(
        'Formulario: «Algunos días» sin días marcados da un error '
        'claro y no guarda', (t) async {
      final s =
          await pumpApp(t, route: Routes.add, size: const Size(412, 2200));
      await t.enterText(find.byType(TextField).first, 'Metotrexato');
      await t.tap(find.text('Algunos días de la semana'));
      await t.pumpAndSettle();
      await t.tap(find.text('Guardar medicamento'));
      await t.pumpAndSettle();
      expect(find.text('Faltan los días. Marca al menos un día de la semana.'),
          findsOneWidget);
      expect(s.meds.any((m) => m.name == 'Metotrexato'), isFalse);

      await t.tap(find.text('Mié'));
      await t.pumpAndSettle();
      await t.tap(find.text('Guardar medicamento'));
      await t.pumpAndSettle();
      final m = s.meds.firstWhere((m) => m.name == 'Metotrexato');
      expect(m.frequency, Frequency.weekdays);
      expect(m.weekdays, {3});
      expect(find.text('Miércoles'), findsOneWidget); // resumen «Días»
    });

    testWidgets('Formulario: varias horas crean una toma por hora', (t) async {
      final s =
          await pumpApp(t, route: Routes.add, size: const Size(412, 2200));
      await t.enterText(find.byType(TextField).first, 'Amoxicilina');
      await t.tap(find.text('Tarde · 15:00'));
      await t.tap(find.text('Noche · 21:00'));
      await t.pumpAndSettle();
      expect(find.text('Horas de las tomas'), findsOneWidget);
      // «Quitar» la de la tarde.
      await t.tap(find.bySemanticsLabel('Quitar la toma de las 15:00'));
      await t.pumpAndSettle();
      await t.tap(find.text('Guardar medicamento'));
      await t.pumpAndSettle();
      final times = s.meds
          .where((m) => m.name == 'Amoxicilina' && m.active)
          .map((m) => hhmm(m.time))
          .toList();
      expect(times, unorderedEquals(['09:00', '21:00']));
      expect(find.text('09:00, 21:00'), findsOneWidget); // resumen «Horas»
    });

    testWidgets('Formulario: frecuencia, días y horas con nombre para TalkBack',
        (t) async {
      final h = t.ensureSemantics();
      await pumpApp(t, route: Routes.add, size: const Size(412, 2200));
      await t.tap(find.text('Algunos días de la semana'));
      await t.tap(find.text('Tarde · 15:00'));
      await t.pumpAndSettle();
      final order = readingOrder(t);
      expect(order.any((l) => l.startsWith('«Algunos días de la semana»')),
          isTrue);
      expect(order, contains('«miércoles» — botón'));
      expect(order.any((l) => l.startsWith('«Toma 2: 15:00')), isTrue);
      expect(order, contains('«Quitar la toma de las 15:00» — botón'));
      expect(order, contains('«Añadir otra hora» — botón'));
      await expectLater(t, meetsGuideline(androidTapTargetGuideline));
      await expectLater(t, meetsGuideline(labeledTapTargetGuideline));
      await expectLater(t, meetsGuideline(textContrastGuideline));
      h.dispose();
    });

    test('La frecuencia se guarda al cerrar la app', () async {
      final storage = MemoryStorage();
      final s =
          await AppState.restore(storage, clock: () => now, today: () => day);
      s.add(
          name: 'X',
          type: MedType.pastilla,
          time: now,
          dose: '1',
          frequency: Frequency.weekdays,
          weekdays: {2, 4});
      final again =
          await AppState.restore(storage, clock: () => now, today: () => day);
      final m = again.meds.firstWhere((m) => m.name == 'X');
      expect(m.frequency, Frequency.weekdays);
      expect(m.weekdays, {2, 4});
    });
  });

  // ================================================================ (5)
  group('Días anteriores', () {
    test('Lo tomado ayer queda registrado y se conserva', () async {
      final storage = MemoryStorage();
      now = const TimeOfDay(hour: 9, minute: 5);
      final s =
          await AppState.restore(storage, clock: () => now, today: () => day);
      s.markTaken(s.byId(2)); // Paracetamol, martes 09:05

      day = tue.add(const Duration(days: 1)); // miércoles
      final next =
          await AppState.restore(storage, clock: () => now, today: () => day);
      expect(next.byId(2).isTaken, isFalse, reason: 'hoy vuelve a pendiente');
      final (d, records) = next.pastDays.first;
      expect(d, tue);
      final para = records.firstWhere((r) => r.name == 'Paracetamol');
      expect(hhmm(para.takenAt!), '09:05');
      expect(records.firstWhere((r) => r.name == 'Atorvastatina').isTaken,
          isFalse);
    });

    testWidgets(
        'Pantalla «Días anteriores»: estado con icono y texto, y '
        'frase completa para TalkBack', (t) async {
      final h = t.ensureSemantics();
      now = const TimeOfDay(hour: 9, minute: 5);
      final s = state();
      s.markTaken(s.byId(2));
      day = tue.add(const Duration(days: 1));
      s.refreshDay();
      await pumpApp(t,
          state: s, route: Routes.history, size: const Size(412, 1600));
      expect(find.text('Ayer, Martes, 10 de noviembre'), findsOneWidget);
      expect(find.text('3 de 3 tomas marcadas'), findsNothing);
      expect(find.text('2 de 3 tomas marcadas'), findsOneWidget);
      final order = readingOrder(t);
      expect(order, contains('«Ayer, Martes, 10 de noviembre» — encabezado'));
      expect(
          order,
          contains(
              '«Paracetamol: 1 pastilla a las 09:00. Tomado a las 09:05.»'));
      expect(order,
          contains('«Atorvastatina: 1 pastilla a las 22:00. Sin marcar.»'));
      await expectLater(t, meetsGuideline(androidTapTargetGuideline));
      await expectLater(t, meetsGuideline(labeledTapTargetGuideline));
      await expectLater(t, meetsGuideline(textContrastGuideline));
      h.dispose();
    });

    test('Solo se guardan las dos últimas semanas', () async {
      final storage = MemoryStorage();
      now = const TimeOfDay(hour: 9, minute: 5);
      for (var i = 0; i < 20; i++) {
        day = tue.add(Duration(days: i));
        final s =
            await AppState.restore(storage, clock: () => now, today: () => day);
        s.markTaken(s.byId(2));
      }
      // Hoy es el día 20: quedan los 14 días anteriores, ni uno más.
      final s =
          await AppState.restore(storage, clock: () => now, today: () => day);
      expect(s.pastDays, hasLength(14));
      expect(s.pastDays.last.$1, day.subtract(const Duration(days: 14)));
      final saved = (storage.data!['history'] as Map).keys;
      expect(saved.length, lessThanOrEqualTo(15), reason: '14 + hoy');
      // Abrir la app tras un mes sin usarla también borra lo antiguo.
      day = day.add(const Duration(days: 30));
      final later =
          await AppState.restore(storage, clock: () => now, today: () => day);
      expect(later.pastDays, isEmpty);
    });

    testWidgets('Se llega desde «Hoy» y, sin datos, explica por qué',
        (t) async {
      await pumpApp(t, size: const Size(412, 1800));
      await t.tap(find.text('Ver días anteriores'));
      await t.pumpAndSettle();
      expect(find.text('Días anteriores'), findsOneWidget);
      expect(find.textContaining('Todavía no hay días anteriores'),
          findsOneWidget);
    });
  });

  // ================================================================ (3)
  group('Repetir el aviso si nadie responde', () {
    test('Cada 10 min durante 1 h; cada repetición quita la anterior', () {
      final s = state(); // 08:30, Paracetamol a las 09:00
      final today = planReminders(s)
          .where((r) => r.medId == 2 && r.at.day == 10)
          .toList();
      expect(today.map((r) => hhmm(TimeOfDay.fromDateTime(r.at))),
          ['09:00', '09:10', '09:20', '09:30', '09:40', '09:50', '10:00']);
      expect(today.first.title, 'Es la hora de tu medicación');
      expect(today[1].title, 'Aún no has marcado tu toma');
      expect(today.take(6).every((r) => r.timeout == repeatEvery), isTrue);
      expect(today.last.timeout, isNull);
    });

    test('Si ya pasó la hora, siguen las repeticiones que faltan', () {
      now = const TimeOfDay(hour: 9, minute: 25);
      final s = state();
      final today = planReminders(s)
          .where((r) => r.medId == 2 && r.at.day == 10)
          .map((r) => hhmm(TimeOfDay.fromDateTime(r.at)));
      expect(today, ['09:30', '09:40', '09:50', '10:00']);
    });

    test('Al marcarla, no hay más repeticiones', () {
      now = const TimeOfDay(hour: 9, minute: 25);
      final s = state();
      s.markTaken(s.byId(2));
      expect(
          planReminders(s).any((r) => r.medId == 2 && r.at.day == 10), isFalse);
    });

    test('No se pasa del límite de alarmas de Android', () {
      final s = state();
      for (var i = 0; i < 12; i++) {
        s.add(
            name: 'M$i',
            type: MedType.pastilla,
            time: TimeOfDay(hour: 9 + i ~/ 2, minute: 0),
            dose: '1');
      }
      expect(planReminders(s).length, lessThan(500));
    });
  });

  // ================================================================ (2)
  group('«Ya me lo he tomado» desde la notificación', () {
    test('Marca SOLO ese medicamento y lo guarda', () async {
      final storage = MemoryStorage();
      now = const TimeOfDay(hour: 9, minute: 2);
      final s =
          await AppState.restore(storage, clock: () => now, today: () => day);
      s.takenFromNotification(2);
      await s.flush();
      final again =
          await AppState.restore(storage, clock: () => now, today: () => day);
      expect(again.byId(2).isTaken, isTrue);
      expect(again.byId(3).isTaken, isFalse);
      expect(hhmm(again.byId(1).takenAt!), '08:05'); // sin cambios
    });

    test('No hace nada si ya estaba tomado, no toca hoy o no existe', () {
      final s = state();
      final wk = s.add(
          name: 'Semanal',
          type: MedType.pastilla,
          time: now,
          dose: '1',
          frequency: Frequency.weekdays,
          weekdays: {5});
      s.takenFromNotification(1); // Enalapril ya tomado a las 08:05
      expect(hhmm(s.byId(1).takenAt!), '08:05');
      s.takenFromNotification(wk.id);
      expect(wk.isTaken, isFalse);
      s.takenFromNotification(999);
    });

    testWidgets(
        'Con su alerta abierta en la app: se cierra y sale la '
        'siguiente', (t) async {
      now = const TimeOfDay(hour: 8, minute: 0);
      final s = state()..remindersEnabled = true;
      final vit = s.add(
          name: 'Vitamina D',
          type: MedType.pastilla,
          time: const TimeOfDay(hour: 9, minute: 30),
          dose: '1 pastilla');
      now = const TimeOfDay(hour: 10, minute: 0);
      await pumpApp(t, state: s);
      expect(t.widget<DoseAlertScreen>(find.byType(DoseAlertScreen)).medId, 2);

      s.takenFromNotification(2); // pulsado en la notificación
      await t.pumpAndSettle();
      expect(s.byId(2).isTaken, isTrue);
      expect(vit.isTaken, isFalse);
      expect(t.widget<DoseAlertScreen>(find.byType(DoseAlertScreen)).medId,
          vit.id);
      await t.pump(const Duration(seconds: 11));
    });
  });
}
