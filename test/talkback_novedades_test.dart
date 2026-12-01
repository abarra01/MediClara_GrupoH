// TalkBack en todo lo añadido tras la semana 5: cada elemento nuevo tiene
// nombre, estado y orden de lectura correctos, y pasa las guías de Flutter
// (48×48, nombre accesible y contraste) también con «Colores para daltonismo».
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mediclara/routes.dart';
import 'package:mediclara/state/app_state.dart';
import 'package:mediclara/theme/app_palette.dart';

import 'notificaciones_test.dart' show FakeNotifier;
import 'semantics_utils.dart';
import 'test_utils.dart';

// ignore: deprecated_member_use
bool flag(SemanticsNode n, SemanticsFlag f) => n.getSemanticsData().hasFlag(f);

Future<void> guidelines(WidgetTester t) async {
  await expectLater(t, meetsGuideline(androidTapTargetGuideline));
  await expectLater(t, meetsGuideline(labeledTapTargetGuideline));
  await expectLater(t, meetsGuideline(textContrastGuideline));
}

AppState at(int h, int m) => AppState.demo(
    clock: () => TimeOfDay(hour: h, minute: m),
    today: () => DateTime(2026, 11, 10));

const tall = Size(412, 2000);

void main() {
  setUpAll(loadAppFonts);

  // ------------------------------------------------ Colores para daltonismo
  testWidgets('«Colores para daltonismo»: interruptor con nombre y estado',
      (t) async {
    final h = t.ensureSemantics();
    final s = await pumpApp(t, route: Routes.settings, size: tall);
    final sw = find.widgetWithText(SwitchListTile, 'Colores para daltonismo');
    var node = t.getSemantics(sw);
    expect(node.label, contains('Colores para daltonismo'));
    expect(node.label, contains('Desactivado'));
    expect(flag(node, SemanticsFlag.isToggled), isFalse);

    await t.tap(sw);
    await t.pumpAndSettle();
    node = t.getSemantics(sw);
    expect(flag(node, SemanticsFlag.isToggled), isTrue);
    expect(node.label, contains('Activado'));
    expect(s.colorblind, isTrue);
    expect(AppPalette.of(t.element(sw)).success,
        AppPalette.lightColorblind.success);
    h.dispose();
  });

  for (final dark in [false, true]) {
    testWidgets(
        'Daltonismo ${dark ? 'oscuro' : 'claro'}: «Hoy» con tomas '
        'hechas y pendientes pasa las guías', (t) async {
      final h = t.ensureSemantics();
      await pumpApp(t, dark: dark, colorblind: true, size: tall);
      await guidelines(t);
      h.dispose();
    });
  }

  // ------------------------------------------------ Alertas
  testWidgets('La alerta es una pantalla con nombre para TalkBack', (t) async {
    final h = t.ensureSemantics();
    await pumpApp(t, route: Routes.alert);
    final header = t.getSemantics(find.text('Es la hora de tu medicación'));
    expect(flag(header, SemanticsFlag.isHeader), isTrue);
    expect(flag(header, SemanticsFlag.namesRoute), isTrue);
    h.dispose();
  });

  testWidgets('Alerta con más tomas pendientes: se lee tras el medicamento',
      (t) async {
    final h = t.ensureSemantics();
    var now = const TimeOfDay(hour: 8, minute: 0);
    final s =
        AppState.demo(clock: () => now, today: () => DateTime(2026, 11, 10));
    s.add(
        name: 'Vitamina D',
        type: MedType.pastilla,
        time: const TimeOfDay(hour: 9, minute: 30),
        dose: '1 pastilla');
    now = const TimeOfDay(hour: 10, minute: 0);
    await pumpApp(t, route: Routes.alert, state: s, size: tall);
    final order = readingOrder(t);
    final name =
        order.indexWhere((l) => l.contains('Paracetamol · 1 pastilla'));
    final more = order.indexWhere((l) => l.contains('Después verás el aviso'));
    final btn = order.indexWhere((l) => l.contains('Ya me lo he tomado:'));
    expect(name, greaterThanOrEqualTo(0));
    expect(more, greaterThan(name));
    expect(btn, greaterThan(more));
    await guidelines(t);
    h.dispose();
  });

  testWidgets('Demostración: el aviso de simulación se lee primero', (t) async {
    final h = t.ensureSemantics();
    await pumpApp(t, size: tall);
    await t.tap(find.text('Demostración: simular aviso de toma'));
    await t.pumpAndSettle();
    final order = readingOrder(t);
    final demo =
        order.indexWhere((l) => l.contains('Demostración: los botones'));
    final header = order.indexWhere((l) => l.contains('Es la hora'));
    expect(demo, greaterThanOrEqualTo(0));
    expect(demo, lessThan(header));
    await guidelines(t);
    h.dispose();
  });

  // ------------------------------------------------ Hoy
  testWidgets('«Próximo aviso» es un elemento propio tras el progreso',
      (t) async {
    final h = t.ensureSemantics();
    await pumpApp(t);
    final order = readingOrder(t);
    final progress = order.indexWhere((l) => l.contains('tomas hechas hoy'));
    expect(order[progress + 1],
        '«Próximo aviso: hoy a las 22:00 · Atorvastatina»');
    h.dispose();
  });

  testWidgets('«Avisos desactivados»: se anuncia solo y el botón tiene nombre',
      (t) async {
    final h = t.ensureSemantics();
    final s = demoState()..reminders = (FakeNotifier()..allowed = false);
    await t.runAsync(s.refreshPermission);
    await pumpApp(t, state: s, size: tall);
    final msg = t.getSemantics(find.textContaining('Los avisos están'));
    expect(flag(msg, SemanticsFlag.isLiveRegion), isTrue);
    expect(find.bySemanticsLabel('Activar avisos'), findsOneWidget);
    await guidelines(t);
    h.dispose();
  });

  testWidgets('Sin medicamentos: el mensaje guía se lee y pasa las guías',
      (t) async {
    final h = t.ensureSemantics();
    await pumpApp(t,
        state: AppState(
            clock: () => const TimeOfDay(hour: 9, minute: 0),
            today: () => DateTime(2026, 11, 10)));
    expect(readingOrder(t).any((l) => l.contains('Aún no tienes')), isTrue);
    await guidelines(t);
    h.dispose();
  });

  testWidgets('«Desmarcar»: botón con nombre y diálogo accesible', (t) async {
    final h = t.ensureSemantics();
    final s = at(10, 33);
    s.markTaken(s.byId(3));
    await pumpApp(t, state: s, size: tall);
    final btn =
        find.bySemanticsLabel('Desmarcar Atorvastatina: vuelve a pendiente');
    expect(btn, findsOneWidget);
    await t.tap(btn);
    await t.pumpAndSettle();
    expect(find.text('¿Desmarcar Atorvastatina?'), findsOneWidget);
    await guidelines(t);
    h.dispose();
  });

  // ------------------------------------------------ Añadir y Ajustes
  testWidgets('Horas rápidas: nombre visible y estado «seleccionado»',
      (t) async {
    final h = t.ensureSemantics();
    await pumpApp(t, route: Routes.add, size: tall);
    final order = readingOrder(t);
    expect(order, contains('«Mañana · 09:00» — botón, seleccionado'));
    expect(order, contains('«Noche · 21:00» — botón'));
    await guidelines(t);
    h.dispose();
  });

  testWidgets('Ayuda «Cómo se usa»: anuncia si está desplegada', (t) async {
    final h = t.ensureSemantics();
    await pumpApp(t, route: Routes.settings, size: tall);
    final tile = find.widgetWithText(ListTile, 'Cómo se usa MediClara');
    expect(flag(t.getSemantics(tile), SemanticsFlag.hasExpandedState), isTrue);
    expect(flag(t.getSemantics(tile), SemanticsFlag.isExpanded), isFalse);
    await t.tap(tile);
    await t.pumpAndSettle();
    expect(flag(t.getSemantics(tile), SemanticsFlag.isExpanded), isTrue);
    expect(readingOrder(t).any((l) => l.contains('Con TalkBack')), isTrue);
    await guidelines(t);
    h.dispose();
  });
}
