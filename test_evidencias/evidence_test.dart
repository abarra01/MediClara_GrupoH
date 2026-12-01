// Genera las capturas de evidencia de la semana 4 a partir de la app real
// (no de un mockup): escala de grises, simulaciones de visión cromática,
// estados de error / éxito / selección / deshabilitado y texto al 200 %.
//
//   flutter test test_evidencias --update-goldens
//
// Las imágenes quedan en test_evidencias/capturas/.

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mediclara/routes.dart';
import 'package:mediclara/state/app_state.dart';
import 'package:mediclara/widgets/vision_simulator.dart';

import '../test/test_utils.dart';

Future<void> shot(WidgetTester t, String name) => expectLater(
    find.byType(MaterialApp), matchesGoldenFile('capturas/$name.png'));

/// Igual que testWidgets pero con sombras reales (en los tests Flutter las
/// sustituye por un trazo negro). Se restauran antes de acabar la prueba.
void shotTest(String name, Future<void> Function(WidgetTester) body) =>
    testWidgets(name, (t) async {
      debugDisableShadows = false;
      try {
        await body(t);
      } finally {
        debugDisableShadows = true;
      }
    });

void main() {
  setUpAll(loadAppFonts);

  final views = <String, String>{
    '01_hoy': Routes.home,
    '02_anadir': Routes.add,
    '03_anadir_error': Routes.addWithError,
    '04_guardado': Routes.saved,
    '05_alerta': Routes.alert,
    '06_botiquin': Routes.cabinet,
    '07_ajustes': Routes.settings,
  };

  for (final v in views.entries) {
    shotTest('captura ${v.key} claro', (t) async {
      await pumpApp(t, route: v.value);
      await shot(t, '${v.key}_claro');
    });
    shotTest('captura ${v.key} oscuro', (t) async {
      await pumpApp(t, route: v.value, dark: true);
      await shot(t, '${v.key}_oscuro');
    });
  }

  // Escala de grises y daltonismo sobre las pantallas con estados de color.
  for (final sim in VisionSim.values.where((s) => s != VisionSim.none)) {
    shotTest('captura confirmación toma adelantada (T4)', (t) async {
    await pumpApp(t);
    await t.scrollUntilVisible(
        find.bySemanticsLabel('Marcar como tomado: Atorvastatina'), 200);
    await t.pumpAndSettle();
    await t.tap(find.bySemanticsLabel('Marcar como tomado: Atorvastatina'));
    await t.pumpAndSettle();
    await shot(t, '13_confirmar_toma_adelantada');
  });

  shotTest('captura error al 200 %', (t) async {
    await pumpApp(t, route: Routes.addWithError, systemTextScale: 2.0);
    await shot(t, '12_anadir_error_texto200');
  });

  for (final v in {
      '01_hoy': Routes.home,
      '03_anadir_error': Routes.addWithError
    }.entries) {
      shotTest('captura ${v.key} ${sim.name}', (t) async {
        await pumpApp(t, route: v.value, sim: sim);
        await shot(t, '${v.key}_${sim.name}');
      });
    }
  }

  shotTest('captura hoy tras confirmar (aviso Deshacer)', (t) async {
    await pumpApp(t);
    await t.tap(find.text('Marcar como tomado').first);
    await t.pumpAndSettle();
    await shot(t, '08_hoy_deshacer');
    await t.pump(const Duration(seconds: 11));
  });

  shotTest('captura hoy deshacer en grises', (t) async {
    await pumpApp(t, sim: VisionSim.grayscale);
    await t.tap(find.text('Marcar como tomado').first);
    await t.pumpAndSettle();
    await shot(t, '08_hoy_deshacer_grayscale');
    await t.pump(const Duration(seconds: 11));
  });

  shotTest('captura confirmación de borrado', (t) async {
    await pumpApp(t, route: Routes.cabinet);
    await t.tap(find.text('Paracetamol'));
    await t.pumpAndSettle();
    await shot(t, '09_botiquin_opciones');
    await t.tap(find.text('Eliminar tratamiento'));
    await t.pumpAndSettle();
    await shot(t, '10_eliminar_confirmar');
  });

  shotTest('captura ajustes con opción deshabilitada', (t) async {
    await pumpApp(t, route: Routes.settings);
    await t.tap(find.text('Avisos con sonido'));
    await t.pumpAndSettle();
    await shot(t, '11_ajustes_deshabilitado');
  });

  shotTest('captura ajustes deshabilitado en grises', (t) async {
    await pumpApp(t, route: Routes.settings, sim: VisionSim.grayscale);
    await t.tap(find.text('Avisos con sonido'));
    await t.pumpAndSettle();
    await shot(t, '11_ajustes_deshabilitado_grayscale');
  });

  for (final v in {
    '12_hoy_texto200': Routes.home,
    '12_anadir_texto200': Routes.add,
    '12_alerta_texto200': Routes.alert
  }.entries) {
    shotTest('captura ${v.key}', (t) async {
      await pumpApp(t, route: v.value, systemTextScale: 2.0);
      await shot(t, v.key);
    });
  }

  // ---- Revisión con la teoría (temas 1–7) ----
  shotTest('captura 14 desmarcar con confirmación', (t) async {
    final s = AppState.demo(
        clock: () => const TimeOfDay(hour: 10, minute: 33),
        today: () => DateTime(2026, 11, 10));
    s.markTaken(s.byId(3));
    await pumpApp(t, state: s);
    final f = find.widgetWithText(OutlinedButton, 'Desmarcar').last;
    await t.ensureVisible(f);
    await t.pumpAndSettle();
    await t.tap(f);
    await t.pumpAndSettle();
    await shot(t, '14_desmarcar_confirmar');
  });

  shotTest('captura 15 avisos desactivados', (t) async {
    final s = demoState()..remindersAllowed = false;
    await pumpApp(t, state: s);
    await shot(t, '15_hoy_avisos_desactivados');
  });

  shotTest('captura 16 foco de teclado', (t) async {
    await pumpApp(t, route: Routes.add);
    await t.ensureVisible(find.text('Noche · 21:00'));
    await t.pumpAndSettle();
    // Tab hasta el botón «Noche · 21:00» para que se vea el borde de foco.
    for (var i = 0; i < 30; i++) {
      await t.sendKeyEvent(LogicalKeyboardKey.tab);
      await t.pump();
      final ctx = FocusManager.instance.primaryFocus?.context;
      if (ctx != null &&
          find
              .ancestor(
                  of: find.byElementPredicate((e) => e == ctx),
                  matching: find.widgetWithText(ChoiceChip, 'Noche · 21:00'))
              .evaluate()
              .isNotEmpty) break;
    }
    await t.pumpAndSettle();
    await shot(t, '16_anadir_foco_teclado');
  });

  shotTest('captura 17 ayuda en ajustes', (t) async {
    await pumpApp(t, route: Routes.settings);
    await t.ensureVisible(find.text('Cómo se usa MediClara'));
    await t.tap(find.text('Cómo se usa MediClara'));
    await t.pumpAndSettle();
    await t.ensureVisible(find.textContaining('Con un teclado'));
    await t.pumpAndSettle();
    await shot(t, '17_ajustes_ayuda');
  });

  shotTest('captura 18 sin medicamentos', (t) async {
    final s = AppState(
        clock: () => const TimeOfDay(hour: 9, minute: 0),
        today: () => DateTime(2026, 11, 10));
    await pumpApp(t, state: s);
    await shot(t, '18_hoy_sin_medicamentos');
  });

  for (final v in {
    '19_hoy_texto300': Routes.home,
    '19_anadir_texto300': Routes.add,
  }.entries) {
    shotTest('captura ${v.key}', (t) async {
      final s = demoState()..textScale = 1.6;
      await pumpApp(t, route: v.value, state: s, systemTextScale: 2.0);
      await shot(t, v.key);
    });
  }

  // ---- Opción «Colores para daltonismo» ----
  for (final v in <String, (bool, VisionSim)>{
    '20_hoy_daltonismo_claro': (false, VisionSim.none),
    '20_hoy_daltonismo_oscuro': (true, VisionSim.none),
    '20_hoy_daltonismo_protanopia': (false, VisionSim.protanopia),
    '20_hoy_daltonismo_deuteranopia': (false, VisionSim.deuteranopia),
    '20_hoy_daltonismo_tritanopia': (false, VisionSim.tritanopia),
  }.entries) {
    shotTest('captura ${v.key}', (t) async {
      await pumpApp(t, dark: v.value.$1, sim: v.value.$2, colorblind: true);
      await shot(t, v.key);
    });
  }

  // ---- Frecuencias, varias horas y días anteriores ----
  shotTest('captura 21 frecuencia y varias horas', (t) async {
    await pumpApp(t, route: Routes.add, size: const Size(412, 1500));
    await t.tap(find.text('Algunos días de la semana'));
    await t.pumpAndSettle();
    await t.tap(find.text('Lun'));
    await t.tap(find.text('Jue'));
    await t.tap(find.text('Noche · 21:00'));
    await t.pumpAndSettle();
    await shot(t, '21_anadir_frecuencia_varias_horas');
  });

  shotTest('captura 22 días anteriores', (t) async {
    var day = DateTime(2026, 11, 10);
    final s = AppState.demo(
        clock: () => const TimeOfDay(hour: 9, minute: 5), today: () => day);
    s.markTaken(s.byId(2));
    day = DateTime(2026, 11, 11);
    s.refreshDay();
    await pumpApp(t, state: s, route: Routes.history);
    await shot(t, '22_dias_anteriores');
  });
}
