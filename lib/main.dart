import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';

import 'routes.dart';
import 'services/reminder_notifications.dart';
import 'state/app_state.dart';
import 'state/app_storage.dart';
import 'theme/app_theme.dart';
import 'widgets/vision_simulator.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // Se recupera lo que el usuario dejó guardado (tratamientos, tomas de hoy y
  // ajustes). Es una lectura local e instantánea, sin conexión (RNF-O01/O02).
  final state = await AppState.restore(await PrefsStorage.open());
  // Avisos con la app cerrada (RF-05). Se programan al abrir y tras cada
  // cambio; así siempre quedan los de los próximos días.
  state.reminders = await LocalReminderNotifier.init(
    // Al pulsar la notificación de un medicamento, se abre SU alerta.
    onTap: (medId) {
      state.preferredAlert = medId;
      state.requestAlertCheck?.call();
    },
    // «Ya me lo he tomado» desde la notificación: marca solo ese medicamento.
    onTaken: state.takenFromNotification,
  );
  state.syncReminders();
  await state.refreshPermission();
  runApp(MediClaraApp(state: state));
}

class MediClaraApp extends StatefulWidget {
  const MediClaraApp(
      {super.key, required this.state, this.initialRoute = Routes.home});

  final AppState state;
  final String initialRoute;

  @override
  State<MediClaraApp> createState() => _MediClaraAppState();
}

class _MediClaraAppState extends State<MediClaraApp> {
  final _navigator = GlobalKey<NavigatorState>();
  Timer? _reminderTimer;

  // Al volver a la app: si ha cambiado el día, las tomas de ayer pasan a
  // «Pendiente», y se comprueba si hay alguna toma que avisar.
  late final AppLifecycleListener _lifecycle = AppLifecycleListener(
    onResume: () {
      widget.state.refreshDay();
      widget.state.refreshPermission(); // por si los activó en el teléfono
      _checkDue();
    },
  );

  @override
  void initState() {
    super.initState();
    _lifecycle; // inicializa el listener
    widget.state
      ..requestAlertCheck = _checkDue
      ..closeAlertFor = _closeAlertFor;
    if (widget.state.remindersEnabled) {
      // RF-05: la alerta se abre sola cuando llega la hora de una toma, o al
      // abrir la app si la hora ya pasó y sigue sin marcar.
      _reminderTimer = Timer.periodic(const Duration(seconds: 20), (_) {
        widget.state.refreshDay(); // por si la app sigue abierta a medianoche
        _checkDue();
      });
      WidgetsBinding.instance.addPostFrameCallback((_) => _checkDue());
    }
  }

  /// La toma se marcó desde la notificación con su alerta abierta: se cierra
  /// (y, si hay otra pendiente, salta la siguiente).
  void _closeAlertFor(int medId) {
    final s = widget.state;
    if (s.alertShowingFor != medId) return;
    s.alertShowingFor = null;
    _navigator.currentState?.pop();
  }

  void _checkDue() {
    final s = widget.state;
    if (!s.remindersEnabled || s.alertShowingFor != null) return;
    final m = s.dueForAlert;
    final nav = _navigator.currentState;
    if (m == null || nav == null) return;
    s.alertShowingFor = m.id; // evita abrir la misma alerta dos veces
    if (s.preferredAlert == m.id) s.preferredAlert = null;
    // Una alerta por medicamento: cuando el usuario cierra esta (tomado,
    // recordar en 15 min o «Atrás»), salta enseguida la del siguiente.
    nav.pushNamed(Routes.alert, arguments: m.id).then((_) {
      if (mounted) _checkDue();
    });
  }

  @override
  void dispose() {
    _reminderTimer?.cancel();
    if (widget.state.requestAlertCheck == _checkDue) {
      widget.state.requestAlertCheck = null;
    }
    _lifecycle.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final state = widget.state;
    final initialRoute = widget.initialRoute;
    return AppScope(
      state: state,
      child: ListenableBuilder(
        listenable: state,
        builder: (context, _) => MaterialApp(
          navigatorKey: _navigator,
          title: 'MediClara',
          debugShowCheckedModeBanner: false,
          theme: state.colorblind ? AppTheme.lightColorblind : AppTheme.light,
          darkTheme: state.colorblind ? AppTheme.darkColorblind : AppTheme.dark,
          // Por defecto sigue el modo oscuro del sistema; Ajustes lo puede forzar.
          themeMode: state.themeMode,
          locale: const Locale('es', 'ES'),
          supportedLocales: const [Locale('es', 'ES')],
          localizationsDelegates: GlobalMaterialLocalizations.delegates,
          initialRoute: initialRoute,
          onGenerateRoute: Routes.onGenerate,
          builder: (context, child) {
            // RNF-A03: se respeta SIEMPRE la escala de texto del sistema y se
            // multiplica por la elegida en Ajustes.
            final mq = MediaQuery.of(context);
            return MediaQuery(
              data: mq.copyWith(
                  textScaler: AppTextScaler(mq.textScaler, state.textScale)),
              child: VisionSimulator(mode: state.simulation, child: child!),
            );
          },
        ),
      ),
    );
  }
}

/// Escala de texto de la app = escala del SISTEMA (sin convertirla en lineal,
/// para conservar el escalado no lineal de Android 14) × ajuste interno
/// «Normal / Grande / Muy grande».
///
/// Todo texto puede crecer SIEMPRE al menos ×2 (200 %, RNF-A03 / WCAG
/// 1.4.4). Lo que pase de ×2 al combinar el 200 % del sistema con «Muy
/// grande» se limita a [maxPx]: así los títulos no parten palabras a la
/// mitad («Añadir me-dicamento») y el texto normal llega a 48 (×2,7)
/// (tema 7: comprobar que con distintos tamaños de letra se sigue viendo bien).
class AppTextScaler extends TextScaler {
  const AppTextScaler(this.system, this.extra);

  final TextScaler system;
  final double extra;
  static const maxPx = 48.0;
  static const maxFactor = 3.0;

  @override
  double scale(double fontSize) {
    final wanted =
        (system.scale(fontSize) * extra).clamp(fontSize, fontSize * maxFactor);
    final limit = fontSize * 2 > maxPx ? fontSize * 2 : maxPx;
    return wanted > limit ? limit : wanted;
  }

  @override
  // ignore: deprecated_member_use
  double get textScaleFactor => scale(14) / 14;

  @override
  bool operator ==(Object other) =>
      other is AppTextScaler && other.system == system && other.extra == extra;

  @override
  int get hashCode => Object.hash(system, extra);
}
