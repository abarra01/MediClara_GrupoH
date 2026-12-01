import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../state/app_state.dart';
import '../theme/app_palette.dart';
import '../widgets/components.dart';
import '../widgets/vision_simulator.dart';

// ============================================================
// Pantalla 6 · AJUSTES (accesibilidad y notificaciones)
// ============================================================
class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final p = AppPalette.of(context);
    final t = Theme.of(context).textTheme;
    final isDark = s.themeMode == ThemeMode.dark ||
        (s.themeMode == ThemeMode.system &&
            MediaQuery.platformBrightnessOf(context) == Brightness.dark);

    // semanticContainer: false → cada fila es un elemento propio para TalkBack
    // y se lee en el orden visual (antes la tarjeta absorbía el texto de
    // «Sonido de la alarma» y lo anunciaba primero).
    Widget group(List<Widget> children) => Card(
          semanticContainer: false,
          clipBehavior: Clip.antiAlias,
          child: Column(children: children),
        );

    return Scaffold(
      appBar: AppBar(
        leading: IconButton(
          tooltip: 'Atrás',
          icon: const Icon(Icons.arrow_back),
          onPressed: () => Navigator.pop(context),
        ),
      ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(Gap.m),
          children: [
            const ScreenTitle('Ajustes'),
            const SizedBox(height: Gap.m),
            group([
              SwitchListTile(
                value: s.soundOn,
                onChanged: s.setSound,
                title: const Text('Avisos con sonido'),
                subtitle: Text(
                    '${s.soundOn ? 'Activados' : 'Desactivados'}. La vibración y el aviso en pantalla siempre están activos.'),
              ),
              const Divider(height: 1),
              // Estado DESHABILITADO: se explica por qué y cómo activarlo.
              ListTile(
                title: Text('Sonido de la alarma',
                    style: t.titleMedium!
                        .copyWith(color: s.soundOn ? p.text : p.disabledText)),
                subtitle: Text(s.soundOn
                    ? s.alarmSound
                    : 'No disponible: activa «Avisos con sonido» para elegirlo.'),
                trailing: OutlinedButton(
                  onPressed: s.soundOn ? s.cycleAlarmSound : null,
                  child: const Text('Cambiar',
                      semanticsLabel: 'Cambiar sonido de la alarma'),
                ),
              ),
            ]),
            const SizedBox(height: Gap.m),
            group([
              Padding(
                padding: const EdgeInsets.all(Gap.m),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Semantics(
                        header: true,
                        child:
                            Text('Tamaño de la letra', style: t.titleMedium)),
                    const SizedBox(height: 4),
                    Text(
                        'Se suma al tamaño elegido en los ajustes del teléfono.',
                        style: t.bodySmall),
                    const SizedBox(height: Gap.s),
                    SizedBox(
                      width: double.infinity,
                      child: SegmentedButton<double>(
                        segments: const [
                          ButtonSegment(
                              value: 1.0,
                              label: Text('Normal',
                                  semanticsLabel: 'Letra normal')),
                          ButtonSegment(
                              value: 1.3,
                              label: Text('Grande',
                                  semanticsLabel: 'Letra grande')),
                          ButtonSegment(
                              value: 1.6,
                              label: Text('Muy grande',
                                  semanticsLabel: 'Letra muy grande')),
                        ],
                        selected: {s.textScale},
                        onSelectionChanged: (v) => s.setTextScale(v.first),
                      ),
                    ),
                  ],
                ),
              ),
              const Divider(height: 1),
              SwitchListTile(
                value: isDark,
                onChanged: s.setDark,
                title: const Text('Modo oscuro'),
                subtitle: Text(
                    '${isDark ? 'Activado' : 'Desactivado'}. Reduce el brillo por la noche.'),
              ),
              const Divider(height: 1),
              // Para personas con daltonismo: los estados ya se distinguen por
              // icono y texto; esta opción hace que el color también ayude.
              SwitchListTile(
                value: s.colorblind,
                onChanged: s.setColorblind,
                title: const Text('Colores para daltonismo'),
                subtitle: Text('${s.colorblind ? 'Activado' : 'Desactivado'}. '
                    'Cambia el verde, el naranja y el rojo por colores que se '
                    'distinguen con cualquier tipo de daltonismo.'),
              ),
            ]),
            // Ayuda breve (tema 1: «guiado»; tema 7: las funciones de acceso
            // deben estar documentadas). Desplegable para no cargar Ajustes.
            const SizedBox(height: Gap.l),
            group([
              const _HelpSection(),
            ]),
            // Herramienta del EQUIPO para las evidencias (no aparece en la
            // versión publicada: solo en modo depuración).
            if (kDebugMode) ...[
              const SizedBox(height: Gap.l),
              Semantics(
                header: true,
                child: Text('Revisión de accesibilidad (solo equipo)',
                    style: t.titleLarge),
              ),
              const SizedBox(height: Gap.xs),
              group([
                for (final v in VisionSim.values)
                  ListTile(
                    title: Text(v.label),
                    selected: s.simulation == v,
                    trailing: s.simulation == v
                        ? const Icon(Icons.check)
                        : const SizedBox.shrink(),
                    onTap: () => s.setSimulation(v),
                  ),
              ]),
            ],
          ],
        ),
      ),
    );
  }
}

/// Ayuda breve y desplegable. Se usa un ListTile propio en lugar de
/// ExpansionTile porque este añade un elemento suelto «Contraído» que
/// TalkBack leía por separado. Aquí el estado va en el mismo elemento.
class _HelpSection extends StatefulWidget {
  const _HelpSection();

  @override
  State<_HelpSection> createState() => _HelpSectionState();
}

class _HelpSectionState extends State<_HelpSection> {
  bool _open = false;

  static const _lines = [
    '1. Para añadir un medicamento, pulsa «Añadir medicamento» en la pantalla Hoy.',
    '2. Cuando sea la hora, el móvil vibrará y verás un aviso. Pulsa «Ya me lo he tomado».',
    '3. En Hoy ves lo que te toca cada momento del día y lo que ya has tomado.',
    'Si te equivocas, pulsa «Deshacer» o «Desmarcar».',
    'Con TalkBack: desliza a la derecha para pasar de un elemento a otro y toca dos veces para pulsar.',
    'Con un teclado: usa Tab para moverte e Intro para pulsar. El elemento elegido se marca con un borde grueso.',
  ];

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(
          expanded: _open,
          child: ListTile(
            leading: const Icon(Icons.help_outline),
            title: const Text('Cómo se usa MediClara'),
            trailing: Icon(_open ? Icons.expand_less : Icons.expand_more),
            onTap: () => setState(() => _open = !_open),
          ),
        ),
        if (_open)
          Padding(
            padding: const EdgeInsets.fromLTRB(Gap.m, 0, Gap.m, Gap.m),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                for (final line in _lines) ...[
                  Text(line, style: t.bodyLarge),
                  const SizedBox(height: Gap.xs),
                ],
              ],
            ),
          ),
      ],
    );
  }
}
