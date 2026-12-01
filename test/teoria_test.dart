import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mediclara/main.dart' show AppTextScaler;
import 'package:mediclara/routes.dart';
import 'package:mediclara/state/app_state.dart';

import 'notificaciones_test.dart' show FakeNotifier;
import 'test_utils.dart';

/// Cambios de la revisión con la teoría de la asignatura (temas 1–7).
void main() {
  // ---------------------------------------------------------------- Tema 7
  // Diap. 27: con control por voz (Voice Access) se dice lo que se VE, así
  // que el nombre accesible de cada botón debe contener su texto visible.
  for (final route in [
    Routes.home,
    Routes.add,
    Routes.alert,
    Routes.settings,
    Routes.cabinet,
  ]) {
    testWidgets('El nombre accesible contiene el texto visible · $route',
        (t) async {
      final h = t.ensureSemantics();
      await pumpApp(t, route: route, size: const Size(412, 2000));
      // Los segmentos de «Tamaño de la letra» tienen su propio nombre
      // («Letra normal»…), comprobado en semana5_test.
      final buttons = find.byWidgetPredicate((w) => w is ButtonStyleButton);
      final inSegmented = find
          .descendant(
              of: find.byType(SegmentedButton<double>),
              matching: find.byWidgetPredicate((w) => w is ButtonStyleButton))
          .evaluate()
          .map((e) => e.widget)
          .toSet();
      for (final b
          in buttons.evaluate().where((e) => !inSegmented.contains(e.widget))) {
        final texts = find
            .descendant(
                of: find.byWidget(b.widget), matching: find.byType(Text))
            .evaluate()
            .map((e) => (e.widget as Text).data ?? '')
            .where((s) => s.isNotEmpty);
        if (texts.isEmpty) continue;
        final visible = texts.first.toLowerCase();
        final label =
            t.getSemantics(find.byWidget(b.widget)).label.toLowerCase();
        expect(label, contains(visible),
            reason: 'Botón «$visible» se anuncia como «$label»');
      }
      h.dispose();
    });
  }

  // Diap. 23 y 37: la interfaz debe poder usarse solo con teclado.
  Future<bool> tabTo(WidgetTester t, Finder target, {int max = 40}) async {
    for (var i = 0; i < max; i++) {
      await t.sendKeyEvent(LogicalKeyboardKey.tab);
      await t.pump();
      final ctx = FocusManager.instance.primaryFocus?.context;
      if (ctx != null &&
          find
              .ancestor(
                  of: find.byElementPredicate((e) => e == ctx),
                  matching: target)
              .evaluate()
              .isNotEmpty) {
        return true;
      }
    }
    return false;
  }

  testWidgets('Teclado: confirmar la toma desde la alerta con Tab + Intro',
      (t) async {
    final s = await pumpApp(t, route: Routes.alert);
    expect(
        await tabTo(t, find.widgetWithText(FilledButton, 'Ya me lo he tomado')),
        isTrue);
    await t.sendKeyEvent(LogicalKeyboardKey.enter);
    await t.pumpAndSettle();
    expect(s.byId(2).isTaken, isTrue);
    await t.pump(const Duration(seconds: 11));
  });

  testWidgets('Teclado: marcar una toma desde «Hoy»', (t) async {
    final s = await pumpApp(t, size: const Size(412, 1600));
    expect(
        await tabTo(t, find.widgetWithText(FilledButton, 'Marcar como tomado')),
        isTrue);
    await t.sendKeyEvent(LogicalKeyboardKey.enter);
    await t.pumpAndSettle();
    expect(s.byId(2).isTaken, isTrue);
    await t.pump(const Duration(seconds: 11));
  });

  testWidgets('Teclado: añadir un medicamento sin tocar la pantalla',
      (t) async {
    final s = await pumpApp(t, route: Routes.add, size: const Size(412, 1600));
    expect(await tabTo(t, find.byType(TextField).first), isTrue);
    t.testTextInput.enterText('Omeprazol');
    await t.pump();
    expect(await tabTo(t, find.widgetWithText(ChoiceChip, 'Noche · 21:00')),
        isTrue);
    await t.sendKeyEvent(LogicalKeyboardKey.enter);
    await t.pump();
    expect(
        await tabTo(
            t, find.widgetWithText(FilledButton, 'Guardar medicamento')),
        isTrue);
    await t.sendKeyEvent(LogicalKeyboardKey.enter);
    await t.pumpAndSettle();
    // «Noche» se suma a la hora por defecto: dos tomas (varias veces al día).
    final times = s.meds
        .where((m) => m.name == 'Omeprazol')
        .map((m) => hhmm(m.time))
        .toList();
    expect(times, unorderedEquals(['09:00', '21:00']));
  });

  testWidgets('El foco de teclado se ve: borde grueso en el botón enfocado',
      (t) async {
    await pumpApp(t, route: Routes.alert);
    final btn = find.widgetWithText(FilledButton, 'Ya me lo he tomado');
    expect(await tabTo(t, btn), isTrue);
    await t.pump();
    final style = t.widget<FilledButton>(btn).style;
    final theme = Theme.of(t.element(btn)).filledButtonTheme.style!;
    final side = (style?.side ?? theme.side)!.resolve({WidgetState.focused});
    expect(side!.width, greaterThanOrEqualTo(3));
  });

  // Diap. 37: probar tamaños de letra extremos (sistema 200 % × «Muy grande»).
  for (final route in [Routes.home, Routes.add, Routes.alert]) {
    testWidgets(
        'Letra del sistema al 200 % + «Muy grande» sin desbordes · '
        '$route', (t) async {
      final s = demoState()..textScale = 1.6;
      await pumpApp(t, route: route, state: s, systemTextScale: 2.0);
      expect(t.takeException(), isNull);
    });
  }

  // ---------------------------------------------------------------- Tema 3
  testWidgets('Hora: elegir un momento del día en lugar de recordarla',
      (t) async {
    await pumpApp(t, route: Routes.add, size: const Size(412, 1600));
    await t.tap(find.text('Tarde · 15:00'));
    await t.pump();
    expect(find.text('15:00'), findsOneWidget);
    expect(t.getSemantics(find.widgetWithText(ChoiceChip, 'Tarde · 15:00')),
        isSemantics(isSelected: true, isButton: true));
  });

  // ---------------------------------------------------------------- Tema 4
  testWidgets('«Hoy» muestra cuándo será el próximo aviso', (t) async {
    await pumpApp(t);
    expect(find.text('Próximo aviso: hoy a las 22:00 · Atorvastatina'),
        findsOneWidget);
  });

  // ---------------------------------------------------------------- Tema 2
  testWidgets('Si los avisos están desactivados, se dice y se pueden activar',
      (t) async {
    final fake = FakeNotifier()..allowed = false;
    final s = demoState()..reminders = fake;
    await t.runAsync(s.refreshPermission);
    await pumpApp(t, state: s, size: const Size(412, 1600));
    expect(
        find.textContaining('Los avisos están desactivados'), findsOneWidget);

    fake.allowed = true;
    await t.tap(find.text('Activar avisos'));
    await t.pumpAndSettle();
    expect(find.textContaining('Los avisos están desactivados'), findsNothing);
    expect(find.text('Avisos activados'), findsOneWidget);
    await t.pump(const Duration(seconds: 11));
  });

  // ---------------------------------------------------------------- Tema 1
  testWidgets('Sin medicamentos, «Hoy» explica cómo empezar', (t) async {
    final s = AppState(
        clock: () => const TimeOfDay(hour: 9, minute: 0),
        today: () => DateTime(2026, 11, 10));
    await pumpApp(t, state: s);
    expect(find.textContaining('Aún no tienes medicamentos'), findsOneWidget);
  });

  testWidgets('Ajustes incluye una ayuda «Cómo se usa»', (t) async {
    await pumpApp(t, route: Routes.settings, size: const Size(412, 2000));
    await t.tap(find.text('Cómo se usa MediClara'));
    await t.pumpAndSettle();
    expect(find.textContaining('Con TalkBack'), findsOneWidget);
    expect(find.textContaining('Con un teclado'), findsOneWidget);
  });

  test(
      'Escala de texto: el texto normal llega a ×2 y los títulos no se '
      'disparan', () {
    const s200 = AppTextScaler(TextScaler.linear(2.0), 1.0);
    expect(s200.scale(18), 36); // texto normal al 200 % (RNF-A03)
    expect(s200.scale(16), 32); // texto de apoyo al 200 %
    expect(s200.scale(26), 52); // título: también ×2 al 200 %
    const s300 = AppTextScaler(TextScaler.linear(2.0), 1.6);
    expect(s300.scale(16), closeTo(48, 0.01)); // ×3 tope
    expect(s300.scale(18), 48);
    expect(s300.scale(26), 52); // más allá de ×2 los títulos no crecen
    const normal = AppTextScaler(TextScaler.noScaling, 1.0);
    expect(normal.scale(18), 18);
  });
}
