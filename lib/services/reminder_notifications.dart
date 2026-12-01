import 'dart:isolate';
import 'dart:ui';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/timezone.dart' as tz;

import '../state/app_state.dart';
import '../state/app_storage.dart';

/// Programa los avisos de toma en el sistema para que lleguen aunque la app
/// esté cerrada o el móvil bloqueado (RF-05, riesgo 2).
///
/// Cada aviso combina vibración, aviso visual (notificación a pantalla
/// completa) y sonido si «Avisos con sonido» está activado. Al pulsarlo se
/// abre la app y aparece la alerta «Es la hora de tu medicación». Además lleva
/// el botón «Ya me lo he tomado», que marca la toma sin abrir la app (también
/// desde la pantalla de bloqueo). Si nadie responde, el aviso se repite cada
/// 10 minutos durante una hora.
///
/// Todo es local: Android guarda las alarmas en el propio móvil (RNF-O03).
abstract class ReminderNotifier {
  /// Ajusta los avisos programados al estado actual de la app.
  Future<void> sync(AppState state);

  /// ¿Permite el sistema mostrar los avisos de MediClara?
  Future<bool> isAllowed();

  /// Vuelve a pedir el permiso (Android 13+). Devuelve si quedó permitido.
  Future<bool> askToAllow();
}

/// Botón «Ya me lo he tomado» de la notificación.
const takenActionId = 'ya_me_lo_he_tomado';

/// Nombre con el que la app abierta escucha ese botón (ver más abajo).
const _appPortName = 'mediclara.ya_me_lo_he_tomado';

/// Se ejecuta cuando se pulsa «Ya me lo he tomado» en una notificación y la
/// app no está en primer plano (o está cerrada): Android arranca un proceso
/// aparte solo para esto.
///
/// Si la app sigue viva, se le pasa el aviso y es ELLA quien marca la toma
/// (un único dueño de los datos, para que nadie sobrescriba a nadie). Si está
/// cerrada, se marca aquí: se abren los datos guardados, se marca la toma de
/// ese medicamento, se guarda y se reprograman sus avisos.
@pragma('vm:entry-point')
Future<void> onNotificationActionInBackground(NotificationResponse r) async {
  if (r.actionId != takenActionId) return;
  final medId = int.tryParse(r.payload ?? '');
  if (medId == null) return;
  final app = IsolateNameServer.lookupPortByName(_appPortName);
  if (app != null) {
    app.send(medId);
    return;
  }
  WidgetsFlutterBinding.ensureInitialized();
  DartPluginRegistrant.ensureInitialized();
  final state = await AppState.restore(await PrefsStorage.open());
  state.reminders = await LocalReminderNotifier.init(askPermission: false);
  state.takenFromNotification(medId);
  await state.flush();
}

class LocalReminderNotifier implements ReminderNotifier {
  LocalReminderNotifier._(this._plugin, this._android);

  final FlutterLocalNotificationsPlugin _plugin;
  final AndroidFlutterLocalNotificationsPlugin? _android;
  Future<void> _last = Future.value();
  static ReceivePort? _appPort;

  /// [onTap]: el usuario pulsó la notificación de ese medicamento (se abre
  /// su alerta). [onTaken]: pulsó «Ya me lo he tomado» en ella.
  static Future<LocalReminderNotifier?> init({
    void Function(int medId)? onTap,
    void Function(int medId)? onTaken,
    bool askPermission = true,
  }) async {
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) return null;
    int? medOf(String? payload) => int.tryParse(payload ?? '');

    void response(NotificationResponse r) {
      final id = medOf(r.payload);
      if (id == null) return;
      if (r.actionId == takenActionId) {
        onTaken?.call(id);
      } else {
        onTap?.call(id);
      }
    }

    try {
      final plugin = FlutterLocalNotificationsPlugin();
      await plugin.initialize(
        settings: const InitializationSettings(
          android: AndroidInitializationSettings('@mipmap/ic_launcher'),
        ),
        onDidReceiveNotificationResponse: response,
        onDidReceiveBackgroundNotificationResponse:
            onNotificationActionInBackground,
      );
      if (onTaken != null) {
        // La app abierta escucha el botón «Ya me lo he tomado» que se pulsa
        // desde la barra de notificaciones o la pantalla de bloqueo.
        _appPort?.close();
        final port = _appPort = ReceivePort();
        IsolateNameServer.removePortNameMapping(_appPortName);
        IsolateNameServer.registerPortWithName(port.sendPort, _appPortName);
        port.listen((m) {
          if (m is int) onTaken(m);
        });
      }
      // Si la app estaba cerrada y se abrió al pulsar una notificación.
      final launch = await plugin.getNotificationAppLaunchDetails();
      if (launch?.didNotificationLaunchApp ?? false) {
        final r = launch!.notificationResponse;
        if (r != null) response(r);
      }
      final android = plugin.resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin>();
      // Android 13+: el sistema pregunta (en español) si se permiten avisos.
      if (askPermission) await android?.requestNotificationsPermission();
      return LocalReminderNotifier._(plugin, android);
    } catch (e) {
      debugPrint('No se pudieron iniciar los avisos: $e');
      return null;
    }
  }

  @override
  Future<bool> isAllowed() async =>
      await _android?.areNotificationsEnabled() ?? true;

  @override
  Future<bool> askToAllow() async =>
      await _android?.requestNotificationsPermission() ?? await isAllowed();

  @override
  Future<void> sync(AppState state) =>
      _last = _last.then((_) => _sync(state)).catchError((Object e) {
        debugPrint('Error al programar avisos: $e');
      });

  Future<void> _sync(AppState state) async {
    // Se quitan los avisos programados (no los que ya están en pantalla) y
    // se vuelven a crear a partir del estado actual.
    await _plugin.cancelAllPendingNotifications();

    // Si ya está tomada (o terminada), se quita el aviso de hoy que pudiera
    // seguir en la barra de notificaciones (y sus repeticiones).
    for (final m in state.meds.where((m) => m.isTaken || !m.active)) {
      for (final id in todayNotificationIds(m.id)) {
        await _plugin.cancel(id: id);
      }
    }

    final exact = await _android?.canScheduleExactNotifications() ?? false;
    final mode = exact
        ? AndroidScheduleMode.exactAllowWhileIdle
        : AndroidScheduleMode.inexactAllowWhileIdle;
    for (final r in planReminders(state)) {
      await _schedule(r, state.soundOn, mode);
    }
  }

  Future<void> _schedule(
      PlannedReminder r, bool sound, AndroidScheduleMode mode) {
    return _plugin.zonedSchedule(
      id: r.id,
      // Hora absoluta: el móvil la muestra en su hora local, también con
      // cambio de horario de verano.
      scheduledDate: tz.TZDateTime.from(r.at, tz.UTC),
      notificationDetails: _details(sound, r.body, r.timeout),
      androidScheduleMode: mode,
      title: r.title,
      body: r.body,
      payload: '${r.medId}',
    );
  }

  static NotificationDetails _details(
          bool sound, String body, Duration? timeout) =>
      NotificationDetails(
        android: AndroidNotificationDetails(
          // El sonido de un canal no se puede cambiar después de crearlo,
          // por eso hay un canal con sonido y otro solo con vibración.
          sound ? 'tomas_con_sonido' : 'tomas_sin_sonido',
          sound ? 'Avisos de toma con sonido' : 'Avisos de toma sin sonido',
          channelDescription:
              'Te avisa cuando es la hora de tomar un medicamento.',
          importance: Importance.max,
          priority: Priority.high,
          category: AndroidNotificationCategory.alarm,
          // Riesgo 2: nunca solo sonido. Vibración larga y aviso a pantalla
          // completa siempre activos.
          playSound: sound,
          enableVibration: true,
          vibrationPattern: Int64List.fromList([0, 800, 400, 800, 400, 800]),
          fullScreenIntent: true,
          visibility: NotificationVisibility.public,
          // Texto completo, sin cortar, para letra grande.
          styleInformation: BigTextStyleInformation(body),
          ticker: 'Es la hora de tu medicación',
          // Cada repetición quita la anterior: un solo aviso por toma.
          timeoutAfter: timeout?.inMilliseconds,
          // Confirmar la toma sin abrir la app (también con el móvil
          // bloqueado). El texto es el mismo que el botón de la alerta.
          actions: const [
            AndroidNotificationAction(
              takenActionId,
              'Ya me lo he tomado',
              showsUserInterface: false,
              cancelNotification: true,
            ),
          ],
        ),
      );
}

/// Un aviso que hay que dejar programado en el sistema.
class PlannedReminder {
  const PlannedReminder(
    this.id,
    this.at,
    this.title,
    this.body,
    this.medId, {
    this.repeat = 0,
    this.snoozed = false,
    this.timeout,
  });
  final int id;
  final DateTime at;
  final String title;
  final String body;
  final int medId;

  /// 0 = aviso a su hora; 1..6 = repetición (cada 10 min) si nadie responde.
  final int repeat;

  /// Aviso de «Recordar en 15 min».
  final bool snoozed;

  /// Tiempo tras el que el aviso se quita solo (lo sustituye la repetición).
  final Duration? timeout;

  @override
  String toString() => '$id @ $at: $title — $body';
}

/// Días por adelantado que se dejan programados. Cada vez que se abre la app
/// se vuelven a programar, así que basta con una semana.
const reminderDays = 7;

/// Si nadie responde, el aviso se repite cada [repeatEvery], [repeats] veces
/// (una hora en total). Solo hoy y mañana, para no pasar del límite de
/// alarmas de Android; se reprograman cada vez que se abre la app.
const repeatEvery = Duration(minutes: 10);
const repeats = 6;
const _repeatDays = 2;

/// Identificadores: 1000 por medicamento. Día k (0..6) y repetición r
/// (0..6) → k·10 + r; «Recordar en 15 min» → 900 + r.
int notificationId(int medId,
        {int day = 0, int repeat = 0, bool snoozed = false}) =>
    medId * 1000 + (snoozed ? 900 : day * 10) + repeat;

/// Avisos de HOY de un medicamento (para quitarlos de la barra al tomarlo).
List<int> todayNotificationIds(int medId) => [
      for (var r = 0; r <= repeats; r++) notificationId(medId, repeat: r),
      for (var r = 0; r <= repeats; r++)
        notificationId(medId, repeat: r, snoozed: true),
    ];

/// Calcula qué avisos deben quedar programados según el estado de la app.
List<PlannedReminder> planReminders(AppState state) {
  final now = state.now();
  final tomorrow = DateTime(now.year, now.month, now.day + 1);
  final plan = <PlannedReminder>[];

  void chain(Medication m, DateTime start, String title, String body,
      {required int day, bool snoozed = false, int count = repeats}) {
    for (var r = 0; r <= count; r++) {
      final at = start.add(repeatEvery * r);
      if (!at.isAfter(now)) continue;
      // Un aplazamiento sustituye a los avisos que caen antes de él.
      if (!snoozed && m.snoozedUntil != null && m.snoozedUntil!.isAfter(at)) {
        continue;
      }
      plan.add(PlannedReminder(
        notificationId(m.id, day: day, repeat: r, snoozed: snoozed),
        at,
        r == 0 ? title : 'Aún no has marcado tu toma',
        body,
        m.id,
        repeat: r,
        snoozed: snoozed,
        timeout: r < count ? repeatEvery : null,
      ));
    }
  }

  for (final m in state.meds.where((m) => m.active)) {
    final body = '${m.name} · ${m.dose} · ${hhmm(m.time)}';
    for (var k = 0; k < reminderDays; k++) {
      final day = DateTime(now.year, now.month, now.day + k);
      if (!m.takesOn(day)) continue; // frecuencia: ese día no toca
      if (k == 0 && m.isTaken) continue;
      final at =
          DateTime(day.year, day.month, day.day, m.time.hour, m.time.minute);
      chain(m, at, 'Es la hora de tu medicación', body,
          day: k, count: k < _repeatDays ? repeats : 0);
    }

    // «Recordar en 15 min» (solo aplazamientos de hoy, después de la hora de
    // la toma; el «hasta mañana» de un medicamento recién añadido con la
    // hora ya pasada no genera aviso).
    final s = m.snoozedUntil;
    if (!m.isTaken &&
        m.takesOn(now) &&
        s != null &&
        s.isAfter(now) &&
        s.isAfter(state.dueAt(m)) &&
        s.isBefore(tomorrow)) {
      chain(m, s, 'Tienes una toma sin marcar', body, day: 0, snoozed: true);
    }
  }
  return plan;
}
