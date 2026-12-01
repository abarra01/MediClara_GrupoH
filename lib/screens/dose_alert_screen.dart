import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../state/app_state.dart';
import '../theme/app_palette.dart';
import '../widgets/components.dart';
import 'home_shell.dart' show confirmEarly;

// ============================================================
// Pantalla 4 · ALERTA DE TOMA (recorrido 2: confirmar una toma)
// Se abre sola a pantalla completa cuando llega la hora de una toma (o al
// abrir la app si ya pasó y sigue sin marcar), con vibración, sonido si está
// activado y aviso visual (RF-05). También desde «Demostración».
// ============================================================
class DoseAlertScreen extends StatefulWidget {
  const DoseAlertScreen({super.key, required this.medId, this.demo = false});

  /// Medicamento cuyo aviso ha saltado: solo ESE se marca como tomado.
  final int medId;

  /// Abierta desde «Demostración: simular aviso de toma»: es una simulación
  /// para enseñar la alerta, así que no marca ni aplaza nada.
  final bool demo;

  @override
  State<DoseAlertScreen> createState() => _DoseAlertScreenState();
}

class _DoseAlertScreenState extends State<DoseAlertScreen> {
  AppState? _state;
  final _buzz = <Timer>[];

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_state != null) return;
    _state = AppScope.of(context)..alertShowingFor = widget.medId;
    // Riesgo 2 (alerta solo sonora): el aviso no depende del sonido. Se
    // combina vibración + pantalla completa, y sonido si está activado.
    if (_state!.soundOn) SystemSound.play(SystemSoundType.alert);
    HapticFeedback.vibrate();
    for (var i = 1; i <= 3; i++) {
      _buzz.add(Timer(Duration(milliseconds: 600 * i), HapticFeedback.vibrate));
    }
  }

  @override
  void dispose() {
    for (final b in _buzz) {
      b.cancel();
    }
    if (_state?.alertShowingFor == widget.medId) _state!.alertShowingFor = null;
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final p = AppPalette.of(context);
    final t = Theme.of(context).textTheme;
    final m = state.byId(widget.medId);
    final overdue = state.isLate(m);
    // Otras tomas pendientes ahora mismo: tendrán su propia alerta después.
    final others =
        widget.demo ? 0 : state.dueAlerts.where((x) => x.id != m.id).length;

    // Libera la alerta al cerrarla para que la del siguiente medicamento
    // pueda saltar enseguida (sin esperar a que acabe la animación).
    void close() {
      if (state.alertShowingFor == widget.medId) state.alertShowingFor = null;
      Navigator.pop(context);
    }

    Future<void> take() async {
      if (widget.demo) {
        close();
        showInfoBanner(context, 'Demostración: no se ha marcado ninguna toma.');
        return;
      }
      // T4: igual que en la tarjeta, adelantar más de 2 h pide confirmación
      // (p. ej. si se abre la alerta de una toma lejana).
      if (state.needsEarlyConfirm(m)) {
        final ok = await confirmEarly(context, m);
        if (ok != true || !context.mounted) return;
      }
      state.markTaken(m);
      HapticFeedback.mediumImpact(); // confirmación táctil (tema 2)
      close();
      showUndoBanner(context, state, m);
    }

    void snooze() {
      if (widget.demo) {
        close();
        showInfoBanner(
            context, 'Demostración: no se ha aplazado ningún aviso.');
        return;
      }
      // 15 minutos desde AHORA (antes se sumaban a la hora programada y, si
      // la alerta se abría tarde, el aviso indicaba una hora ya pasada).
      final h = state.snooze(m);
      close();
      showInfoBanner(context, 'Te lo recordaremos a las ${hhmm(h)}');
    }

    // El aviso pide una acción explícita (plan de mitigación, riesgo 2): si se
    // cierra con «Atrás», no se pierde: equivale a «Recordar en 15 min».
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) snooze();
      },
      child: _content(context, m, overdue, others, p, t, take, snooze),
    );
  }

  Widget _content(BuildContext context, Medication m, bool overdue, int others,
      AppPalette p, TextTheme t, VoidCallback take, VoidCallback snooze) {
    // La alerta es una «ruta» propia para TalkBack (como un diálogo): al
    // abrirse, también cuando sale justo después de otra, se anuncia su
    // título («Es la hora de tu medicación»).
    return Semantics(
      scopesRoute: true,
      explicitChildNodes: true,
      child: Scaffold(
        backgroundColor: p.surface,
        body: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(Gap.l),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (widget.demo) ...[
                    // Se dice claramente para que nadie crea que ha registrado
                    // una toma de verdad (RNF-A05: icono + texto, no solo color).
                    Container(
                      padding: const EdgeInsets.all(Gap.s),
                      decoration: BoxDecoration(
                        color: p.background,
                        borderRadius: BorderRadius.circular(Gap.radius),
                        border: Border.all(color: p.border, width: 2),
                      ),
                      child: Row(children: [
                        ExcludeSemantics(
                            child: Icon(Icons.info_outline, color: p.text)),
                        const SizedBox(width: Gap.s),
                        Expanded(
                          child: Text(
                              'Demostración: los botones no marcan ni aplazan '
                              'ninguna toma.',
                              style: t.bodyLarge),
                        ),
                      ]),
                    ),
                    const SizedBox(height: Gap.l),
                  ],
                  ExcludeSemantics(
                    child: Center(
                      child: Container(
                        width: 120,
                        height: 120,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          border: Border.all(color: p.primary, width: 4),
                        ),
                        child: Icon(m.type.icon, size: 64, color: p.primary),
                      ),
                    ),
                  ),
                  const SizedBox(height: Gap.l),
                  Semantics(
                    header: true,
                    namesRoute: true,
                    child: Text(
                        overdue
                            ? 'Tienes una toma sin marcar'
                            : 'Es la hora de tu medicación',
                        style: t.displaySmall,
                        textAlign: TextAlign.center),
                  ),
                  const SizedBox(height: Gap.m),
                  // QUÉ medicamento hay que tomar, bien grande. TalkBack lo lee
                  // en una sola frase: «Paracetamol · 1 pastilla · 09:00».
                  Semantics(
                    label: '${m.name} · ${m.dose} · ${hhmm(m.time)}',
                    excludeSemantics: true,
                    child: Column(children: [
                      Text(m.name,
                          style: t.headlineSmall, textAlign: TextAlign.center),
                      const SizedBox(height: Gap.xs),
                      Text('${m.dose} · ${hhmm(m.time)}',
                          style: t.titleLarge!.copyWith(color: p.textSecondary),
                          textAlign: TextAlign.center),
                    ]),
                  ),
                  if (others > 0) ...[
                    const SizedBox(height: Gap.s),
                    Text(
                        'Después verás el aviso de $others '
                        '${others == 1 ? 'medicamento' : 'medicamentos'} más.',
                        style: t.bodyLarge,
                        textAlign: TextAlign.center),
                  ],
                  if (overdue) ...[
                    const SizedBox(height: Gap.s),
                    Text(
                        'Era a las ${hhmm(m.time)}. Si ya te la has tomado, '
                        'pulsa «Ya me lo he tomado».',
                        style: t.bodyLarge,
                        textAlign: TextAlign.center),
                  ],
                  const SizedBox(height: Gap.xl),
                  // Acción principal: un BOTÓN grande (RNF-A06). Deslizar a la
                  // derecha es solo un atajo secundario (decisión S3).
                  GestureDetector(
                    onHorizontalDragEnd: (d) {
                      if ((d.primaryVelocity ?? 0) > 300) take();
                    },
                    child: FilledButton.icon(
                      style: FilledButton.styleFrom(
                        minimumSize: const Size.fromHeight(88),
                        textStyle: t.headlineSmall,
                      ),
                      onPressed: take,
                      icon: const Icon(Icons.check, size: 34),
                      label: Text('Ya me lo he tomado',
                          semanticsLabel: 'Ya me lo he tomado: ${m.name}'),
                    ),
                  ),
                  // 24 px entre las dos acciones para evitar pulsaciones erróneas.
                  const SizedBox(height: Gap.l),
                  OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                        minimumSize: const Size.fromHeight(64)),
                    onPressed: snooze,
                    icon: const Icon(Icons.snooze),
                    label: const Text('Recordar en 15 min'),
                  ),
                  const SizedBox(height: Gap.m),
                  Text(
                    'También puedes deslizar «Ya me lo he tomado» hacia la derecha.',
                    style: t.bodySmall,
                    textAlign: TextAlign.center,
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
