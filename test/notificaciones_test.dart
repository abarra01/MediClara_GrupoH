import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mediclara/services/reminder_notifications.dart';
import 'package:mediclara/state/app_state.dart';

/// RF-05: avisos del sistema con la app cerrada. Se comprueba qué avisos
/// quedan programados (la notificación real se prueba en el móvil).
class FakeNotifier implements ReminderNotifier {
  int syncs = 0;
  bool allowed = true;
  @override
  Future<void> sync(AppState state) async => syncs++;
  @override
  Future<bool> isAllowed() async => allowed;
  @override
  Future<bool> askToAllow() async => allowed;
}

void main() {
  late TimeOfDay now;
  AppState state() => AppState.demo(
        clock: () => now,
        today: () => DateTime(2026, 11, 10),
      );
  Iterable<PlannedReminder> forMed(AppState s, int id) =>
      planReminders(s).where((r) => r.medId == id);

  test('Programa las tomas de hoy que faltan y las de los próximos días', () {
    now = const TimeOfDay(hour: 8, minute: 30);
    final s = state();
    // Avisos a su hora (sin contar repeticiones ni aplazamientos).
    final para =
        forMed(s, 2).where((r) => r.repeat == 0 && !r.snoozed).toList();
    expect(para.first.at, DateTime(2026, 11, 10, 9, 0));
    expect(para.first.title, 'Es la hora de tu medicación');
    expect(para.first.body, 'Paracetamol · 1 pastilla · 09:00');
    expect(para, hasLength(reminderDays));
    expect(para.last.at, DateTime(2026, 11, 16, 9, 0));
  });

  test('Una toma ya hecha hoy no avisa hoy, pero sí mañana', () {
    now = const TimeOfDay(hour: 8, minute: 30);
    final enalapril = forMed(state(), 1).toList(); // tomado a las 08:05
    expect(enalapril.first.at, DateTime(2026, 11, 11, 8, 0));
  });

  test('Los tratamientos terminados no avisan', () {
    now = const TimeOfDay(hour: 8, minute: 0);
    expect(forMed(state(), 4), isEmpty); // Amoxicilina, terminado
  });

  test('«Recordar en 15 min» programa un aviso a esa hora', () {
    now = const TimeOfDay(hour: 9, minute: 0);
    final s = state();
    s.snooze(s.byId(2));
    final snoozeId = notificationId(2, snoozed: true);
    final r = forMed(s, 2).firstWhere((r) => r.id == snoozeId);
    expect(r.at, DateTime(2026, 11, 10, 9, 15));
    expect(r.title, 'Tienes una toma sin marcar');

    s.markTaken(s.byId(2));
    expect(forMed(s, 2).any((r) => r.snoozed), isFalse,
        reason: 'al marcarla, el aviso aplazado desaparece');
  });

  test('Añadir un medicamento con la hora ya pasada avisa desde mañana', () {
    now = const TimeOfDay(hour: 15, minute: 0);
    final s = state();
    final m = s.add(
        name: 'Omeprazol',
        type: MedType.pastilla,
        time: const TimeOfDay(hour: 8, minute: 0),
        dose: '1 pastilla');
    final plan = forMed(s, m.id).toList();
    expect(plan.first.at, DateTime(2026, 11, 11, 8, 0));
    expect(plan.any((r) => r.snoozed), isFalse);
  });

  test('Cada cambio reprograma los avisos (agrupando cambios seguidos)',
      () async {
    now = const TimeOfDay(hour: 9, minute: 0);
    final fake = FakeNotifier();
    final s = state()..reminders = fake;
    s
      ..markTaken(s.byId(2))
      ..setSound(false);
    await Future<void>.delayed(Duration.zero);
    expect(fake.syncs, 1);
  });
}
