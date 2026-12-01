import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mediclara/state/app_state.dart';
import 'package:mediclara/state/app_storage.dart';

import 'test_utils.dart';

/// Persistencia local: lo que el usuario cambia se mantiene al cerrar y
/// volver a abrir la app (RNF-O02 sin conexión, RNF-O03 datos en local).
void main() {
  TimeOfDay nine() => const TimeOfDay(hour: 9, minute: 0);
  DateTime day10() => DateTime(2026, 11, 10);
  DateTime day11() => DateTime(2026, 11, 11);

  /// «Cerrar y volver a abrir» = crear un estado nuevo desde lo guardado.
  Future<AppState> reopen(MemoryStorage storage,
          {DateTime Function()? today}) =>
      AppState.restore(storage, clock: nine, today: today ?? day10);

  test('La primera vez arranca con los datos de ejemplo y los guarda',
      () async {
    final storage = MemoryStorage();
    final s = await reopen(storage);
    expect(s.meds.map((m) => m.name),
        containsAll(['Enalapril', 'Paracetamol', 'Atorvastatina']));
    expect(storage.data, isNotNull);
  });

  test('Una toma marcada sigue marcada al volver a abrir', () async {
    final storage = MemoryStorage();
    final s = await reopen(storage);
    s.markTaken(s.byId(2));

    final again = await reopen(storage);
    expect(again.byId(2).isTaken, isTrue);
    expect(hhmm(again.byId(2).takenAt!), '09:00');
  });

  test('«Deshacer» también se guarda', () async {
    final storage = MemoryStorage();
    final s = await reopen(storage);
    s.markTaken(s.byId(2));
    s.undoTaken(s.byId(2));

    expect((await reopen(storage)).byId(2).isTaken, isFalse);
  });

  test('Añadir, editar y eliminar medicamentos se conserva', () async {
    final storage = MemoryStorage();
    final s = await reopen(storage);
    final m = s.add(
        name: 'Omeprazol',
        type: MedType.jarabe,
        time: const TimeOfDay(hour: 20, minute: 30),
        dose: '10 ml');
    s.remove(s.byId(3));

    final again = await reopen(storage);
    final o = again.byId(m.id);
    expect(o.name, 'Omeprazol');
    expect(o.type, MedType.jarabe);
    expect(hhmm(o.time), '20:30');
    expect(o.dose, '10 ml');
    expect(again.meds.any((x) => x.name == 'Atorvastatina'), isFalse);
  });

  test('Los ajustes de accesibilidad se conservan', () async {
    final storage = MemoryStorage();
    final s = await reopen(storage);
    s
      ..setDark(true)
      ..setTextScale(1.6)
      ..setSound(false);

    final again = await reopen(storage);
    expect(again.themeMode, ThemeMode.dark);
    expect(again.textScale, 1.6);
    expect(again.soundOn, isFalse);
  });

  test('Al día siguiente las tomas vuelven a «Pendiente»', () async {
    final storage = MemoryStorage();
    final s = await reopen(storage);
    s.markTaken(s.byId(2));

    final tomorrow = await reopen(storage, today: day11);
    expect(tomorrow.takenCount, 0);
    // Los tratamientos siguen ahí; solo se reinicia el registro del día.
    expect(tomorrow.byId(2).name, 'Paracetamol');
  });

  testWidgets('Recorrido 1 completo: lo añadido aparece al reabrir la app',
      (t) async {
    final storage = MemoryStorage();
    final s = await t.runAsync(() => reopen(storage));
    // Sin avisos automáticos: a las 09:00 saltaría la alerta del Paracetamol.
    await pumpApp(t, state: s!..remindersEnabled = false);

    await t.tap(find.text('Añadir medicamento'));
    await t.pumpAndSettle();
    await t.enterText(find.byType(TextField).first, 'Omeprazol');
    await t.ensureVisible(find.text('Guardar medicamento'));
    await t.tap(find.text('Guardar medicamento'));
    await t.pumpAndSettle();

    final again = await t.runAsync(() => reopen(storage));
    expect(again!.meds.any((m) => m.name == 'Omeprazol'), isTrue);
  });
}
