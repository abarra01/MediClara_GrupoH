import 'dart:async';

import 'package:flutter/material.dart';

import '../services/reminder_notifications.dart';
import '../widgets/vision_simulator.dart';
import 'app_storage.dart';

/// Tipos de medicamento con pictograma estándar + nombre visible (RF-01).
enum MedType {
  pastilla('Pastilla', Icons.medication),
  jarabe('Jarabe', Icons.water_drop_outlined),
  inyeccion('Inyección', Icons.vaccines_outlined);

  const MedType(this.label, this.icon);
  final String label;
  final IconData icon;
}

/// Momento del día en el que se agrupa una toma en «Medicación de hoy».
enum DayMoment {
  manana('Mañana', Icons.wb_sunny_outlined),
  tarde('Tarde', Icons.wb_twilight),
  noche('Noche', Icons.bedtime_outlined);

  const DayMoment(this.label, this.icon);
  final String label;
  final IconData icon;

  static DayMoment of(TimeOfDay t) => t.hour < 14
      ? DayMoment.manana
      : t.hour < 20
          ? DayMoment.tarde
          : DayMoment.noche;
}

/// Cada cuánto se toma un medicamento.
enum Frequency {
  daily('Todos los días'),
  alternate('Un día sí y otro no'),
  weekdays('Algunos días de la semana');

  const Frequency(this.label);
  final String label;
}

/// Nombres de los días (DateTime.weekday: 1 = lunes … 7 = domingo).
const weekdayNames = [
  'lunes',
  'martes',
  'miércoles',
  'jueves',
  'viernes',
  'sábado',
  'domingo'
];

/// Abreviaturas visibles; el nombre completo se lee con TalkBack y contiene
/// siempre la abreviatura (control por voz).
const weekdayShort = ['Lun', 'Mar', 'Mié', 'Jue', 'Vie', 'Sáb', 'Dom'];

int _daysBetween(DateTime a, DateTime b) => DateTime.utc(b.year, b.month, b.day)
    .difference(DateTime.utc(a.year, a.month, a.day))
    .inDays;

class Medication {
  Medication({
    required this.id,
    required this.name,
    required this.type,
    required this.time,
    required this.dose,
    this.note,
    this.active = true,
    this.takenAt,
    this.takenDay,
    this.snoozedUntil,
    this.frequency = Frequency.daily,
    Set<int>? weekdays,
    this.startDay,
  }) : weekdays = weekdays ?? {};

  final int id;
  String name;
  MedType type;
  TimeOfDay time;
  String dose;
  String? note;
  bool active;

  /// Hora a la que se marcó como tomada hoy (null = pendiente).
  TimeOfDay? takenAt;

  /// Día en que se marcó como tomada. Al cambiar de día la toma vuelve a
  /// «Pendiente», porque el resumen es solo de hoy (RF-03).
  DateTime? takenDay;

  bool get isTaken => takenAt != null;

  /// Hasta cuándo está aplazado el aviso («Recordar en 15 min»).
  DateTime? snoozedUntil;

  /// Cada cuánto se toma. «Un día sí y otro no» cuenta desde [startDay].
  Frequency frequency;
  Set<int> weekdays;
  DateTime? startDay;

  /// ¿Toca tomarlo ese día?
  bool takesOn(DateTime day) => switch (frequency) {
        Frequency.daily => true,
        Frequency.alternate =>
          _daysBetween(startDay ?? day, day).abs() % 2 == 0,
        Frequency.weekdays => weekdays.contains(day.weekday),
      };

  /// «Todos los días», «Un día sí y otro no» o «Lunes, miércoles y viernes».
  String get frequencyLabel {
    if (frequency != Frequency.weekdays) return frequency.label;
    final names =
        (weekdays.toList()..sort()).map((d) => weekdayNames[d - 1]).toList();
    if (names.isEmpty) return frequency.label;
    final text = names.length == 1
        ? names.first
        : '${names.sublist(0, names.length - 1).join(', ')} y ${names.last}';
    return text[0].toUpperCase() + text.substring(1);
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'type': type.name,
        'time': _minutes(time),
        'dose': dose,
        'note': note,
        'active': active,
        'takenAt': takenAt == null ? null : _minutes(takenAt!),
        'takenDay': takenDay == null ? null : _dayKey(takenDay!),
        'snoozedUntil': snoozedUntil?.toIso8601String(),
        'frequency': frequency.name,
        'weekdays': weekdays.toList()..sort(),
        'startDay': startDay == null ? null : _dayKey(startDay!),
      };

  factory Medication.fromJson(Map<String, dynamic> j) => Medication(
        id: j['id'] as int,
        name: j['name'] as String,
        type: MedType.values.firstWhere((t) => t.name == j['type'],
            orElse: () => MedType.pastilla),
        time: _fromMinutes(j['time'] as int),
        dose: j['dose'] as String,
        note: j['note'] as String?,
        active: j['active'] as bool? ?? true,
        takenAt:
            j['takenAt'] == null ? null : _fromMinutes(j['takenAt'] as int),
        takenDay: j['takenDay'] == null
            ? null
            : DateTime.tryParse(j['takenDay'] as String),
        snoozedUntil: j['snoozedUntil'] == null
            ? null
            : DateTime.tryParse(j['snoozedUntil'] as String),
        frequency: Frequency.values.firstWhere((f) => f.name == j['frequency'],
            orElse: () => Frequency.daily),
        weekdays: {
          for (final d in (j['weekdays'] as List? ?? const [])) d as int
        },
        startDay: j['startDay'] == null
            ? null
            : DateTime.tryParse(j['startDay'] as String),
      );
}

/// Una toma de un día pasado, tal como quedó (registro de días anteriores).
class DoseRecord {
  const DoseRecord(
      {required this.name,
      required this.dose,
      required this.time,
      this.takenAt});

  final String name;
  final String dose;
  final TimeOfDay time;
  final TimeOfDay? takenAt;

  bool get isTaken => takenAt != null;

  Map<String, dynamic> toJson() => {
        'name': name,
        'dose': dose,
        'time': _minutes(time),
        'takenAt': takenAt == null ? null : _minutes(takenAt!),
      };

  factory DoseRecord.fromJson(Map<String, dynamic> j) => DoseRecord(
        name: j['name'] as String,
        dose: j['dose'] as String,
        time: _fromMinutes(j['time'] as int),
        takenAt:
            j['takenAt'] == null ? null : _fromMinutes(j['takenAt'] as int),
      );
}

int _minutes(TimeOfDay t) => t.hour * 60 + t.minute;
TimeOfDay _fromMinutes(int m) => TimeOfDay(hour: m ~/ 60, minute: m % 60);
String _dayKey(DateTime d) =>
    '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
bool _sameDay(DateTime a, DateTime b) =>
    a.year == b.year && a.month == b.month && a.day == b.day;

String hhmm(TimeOfDay t) =>
    '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';

/// Estado local de la aplicación. Todo se guarda en el dispositivo
/// (RNF-O03: sin llamadas a servicios externos).
class AppState extends ChangeNotifier {
  AppState({
    List<Medication>? meds,
    TimeOfDay Function()? clock,
    DateTime Function()? today,
    this.storage,
  })  : meds = meds ?? [],
        clock = clock ?? TimeOfDay.now,
        today = today ?? DateTime.now;

  /// Abre la app con lo que el usuario dejó guardado la última vez.
  /// Si es la primera vez, arranca con los datos de ejemplo.
  static Future<AppState> restore(AppStorage storage,
      {TimeOfDay Function()? clock, DateTime Function()? today}) async {
    final state = AppState.demo(clock: clock, today: today)
      ..storage = storage
      ..remindersEnabled = true;
    final data = await storage.load();
    if (data == null) {
      state._save(); // primera vez: se guardan los datos de ejemplo
    } else {
      state._fromJson(data);
      state._pruneHistory();
    }
    state.refreshDay();
    return state;
  }

  /// Datos de demostración usados en el prototipo y en las pruebas.
  factory AppState.demo(
          {TimeOfDay Function()? clock, DateTime Function()? today}) =>
      AppState(
        clock: clock,
        today: today,
        meds: [
          Medication(
              id: 1,
              name: 'Enalapril',
              type: MedType.pastilla,
              time: const TimeOfDay(hour: 8, minute: 0),
              dose: '1 pastilla',
              note: 'para la tensión',
              takenAt: const TimeOfDay(hour: 8, minute: 5),
              takenDay: (today ?? DateTime.now)()),
          Medication(
              id: 2,
              name: 'Paracetamol',
              type: MedType.pastilla,
              time: const TimeOfDay(hour: 9, minute: 0),
              dose: '1 pastilla'),
          Medication(
              id: 3,
              name: 'Atorvastatina',
              type: MedType.pastilla,
              time: const TimeOfDay(hour: 22, minute: 0),
              dose: '1 pastilla',
              note: 'para el colesterol'),
          Medication(
              id: 4,
              name: 'Amoxicilina',
              type: MedType.jarabe,
              time: const TimeOfDay(hour: 13, minute: 0),
              dose: '5 ml',
              active: false),
        ],
      );

  final List<Medication> meds;
  final TimeOfDay Function() clock;
  final DateTime Function() today;

  /// Si es null (pruebas), el estado vive solo en memoria.
  AppStorage? storage;

  /// Si es true, la alerta de toma se abre sola al llegar la hora (RF-05).
  /// Activado en la app real; en las pruebas se activa cuando se necesita.
  bool remindersEnabled = false;

  /// Medicamento cuya alerta está abierta ahora mismo (evita abrir dos).
  int? alertShowingFor;

  /// Medicamento de la notificación que pulsó el usuario: su alerta va
  /// primero, aunque haya otra toma pendiente antes.
  int? preferredAlert;

  /// La app (main.dart) pone aquí cómo comprobar si hay que abrir una alerta.
  void Function()? requestAlertCheck;

  /// La app (main.dart) pone aquí cómo cerrar la alerta de un medicamento que
  /// se ha marcado desde fuera (botón de la notificación).
  void Function(int medId)? closeAlertFor;

  /// «Ya me lo he tomado» pulsado en la notificación: marca SOLO ese
  /// medicamento (si sigue pendiente hoy) y cierra su alerta si estaba abierta.
  void takenFromNotification(int medId) {
    refreshDay();
    final m = meds.where((x) => x.id == medId).firstOrNull;
    if (m == null || !m.active || m.isTaken || !m.takesOn(today())) return;
    markTaken(m);
    if (alertShowingFor == medId) closeAlertFor?.call(medId);
  }

  /// Espera a que se haya guardado todo y reprogramado los avisos (el
  /// proceso de la notificación termina justo después).
  Future<void> flush() async {
    await Future<void>.delayed(Duration.zero);
    await _lastSave;
    await reminders?.sync(this);
  }

  /// Avisos del sistema con la app cerrada (null en pruebas y en web).
  ReminderNotifier? reminders;
  bool _syncQueued = false;

  /// null = no se sabe (o no hay avisos del sistema, p. ej. en pruebas);
  /// false = el usuario los ha desactivado: «Hoy» lo avisa (tema 2: toda
  /// interacción crítica necesita una vía alternativa clara).
  bool? remindersAllowed;

  Future<void> refreshPermission() async {
    final r = reminders;
    if (r == null) return;
    final allowed = await r.isAllowed();
    if (allowed != remindersAllowed) {
      remindersAllowed = allowed;
      notifyListeners();
    }
  }

  /// Botón «Activar avisos». Devuelve si quedaron activados.
  Future<bool> askReminders() async {
    final r = reminders;
    if (r == null) return true;
    final ok = await r.askToAllow();
    remindersAllowed = ok;
    notifyListeners();
    return ok;
  }

  /// Próximo aviso programado, para mostrarlo en «Hoy» (tema 4: lo que la
  /// app hace en segundo plano no debe ser opaco para el usuario).
  /// (La siguiente toma o aplazamiento; no las repeticiones de insistencia.)
  PlannedReminder? get nextReminder {
    final plan = planReminders(this).where((r) => r.repeat == 0);
    if (plan.isEmpty) return null;
    return plan.reduce((a, b) => a.at.isBefore(b.at) ? a : b);
  }

  /// Reprograma los avisos del sistema (agrupa varios cambios seguidos).
  void syncReminders() {
    if (reminders == null || _syncQueued) return;
    _syncQueued = true;
    scheduleMicrotask(() {
      _syncQueued = false;
      reminders?.sync(this);
    });
  }

  // ---- Ajustes ----
  bool soundOn = true;
  String alarmSound = 'Campana suave';
  ThemeMode themeMode = ThemeMode.system;

  /// «Colores para daltonismo»: paleta de estados distinguible con
  /// protanopía, deuteranopía y tritanopía (ver AppPalette.lightColorblind).
  bool colorblind = false;

  /// Factor de letra interno; se MULTIPLICA por el del sistema (RNF-A03).
  double textScale = 1.0;

  /// Solo para el equipo: simulación de visión cromática (evidencias S4).
  VisionSim simulation = VisionSim.none;

  List<Medication> get active =>
      meds.where((m) => m.active).toList()..sort(_byTime);
  List<Medication> get finished => meds.where((m) => !m.active).toList();

  /// Tomas de HOY: tratamientos en uso que tocan este día (frecuencia).
  List<Medication> get todayMeds =>
      active.where((m) => m.takesOn(today())).toList();
  List<Medication> todayAt(DayMoment moment) =>
      todayMeds.where((m) => DayMoment.of(m.time) == moment).toList();
  int get takenCount => todayMeds.where((m) => m.isTaken).length;
  Medication? get nextPending => todayMeds.where((m) => !m.isTaken).firstOrNull;
  Medication byId(int id) => meds.firstWhere((m) => m.id == id);

  static int _byTime(Medication a, Medication b) =>
      (a.time.hour * 60 + a.time.minute) - (b.time.hour * 60 + b.time.minute);

  // ---- Persistencia local ----

  /// Cada cambio (añadir, marcar, deshacer, eliminar, ajustes) se guarda
  /// al momento: si el usuario cierra la app, lo encuentra igual al volver.
  @override
  void notifyListeners() {
    _logToday();
    super.notifyListeners();
    _save();
    syncReminders();
  }

  // ---- Registro de días anteriores ----

  /// Día (aaaa-mm-dd) → tomas de ese día tal como quedaron.
  final Map<String, List<DoseRecord>> history = {};

  /// Solo se guardan las dos últimas semanas en el móvil.
  static const historyDays = 14;

  /// Copia el estado de las tomas de hoy en el registro. Una toma marcada
  /// otro día (la app se quedó abierta de noche) no cuenta como de hoy.
  void _logToday() {
    final d = today();
    history[_dayKey(d)] = [
      for (final m in todayMeds)
        DoseRecord(
          name: m.name,
          dose: m.dose,
          time: m.time,
          takenAt:
              m.takenDay != null && _sameDay(m.takenDay!, d) ? m.takenAt : null,
        )
    ];
    _pruneHistory();
  }

  /// Borra del móvil los días de hace más de dos semanas.
  String get _oldestKept =>
      _dayKey(today().subtract(const Duration(days: historyDays)));
  void _pruneHistory() =>
      history.removeWhere((k, _) => k.compareTo(_oldestKept) < 0);

  /// Días anteriores con registro, del más reciente al más antiguo.
  List<(DateTime, List<DoseRecord>)> get pastDays {
    final todayKey = _dayKey(today());
    final oldest = _oldestKept;
    final keys = history.keys
        .where((k) => k.compareTo(todayKey) < 0 && k.compareTo(oldest) >= 0)
        .toList()
      ..sort((a, b) => b.compareTo(a));
    return [
      for (final k in keys)
        if (history[k]!.isNotEmpty) (DateTime.parse(k), history[k]!)
    ];
  }

  Future<void> _lastSave = Future.value();
  void _save() {
    final s = storage;
    if (s != null) _lastSave = s.save(toJson());
  }

  Map<String, dynamic> toJson() => {
        'version': 1,
        'meds': meds.map((m) => m.toJson()).toList(),
        'soundOn': soundOn,
        'alarmSound': alarmSound,
        'themeMode': themeMode.name,
        'textScale': textScale,
        'colorblind': colorblind,
        'history': {
          for (final e in history.entries)
            e.key: e.value.map((r) => r.toJson()).toList()
        },
        // «simulation» no se guarda: es una herramienta de revisión del equipo.
      };

  void _fromJson(Map<String, dynamic> j) {
    meds
      ..clear()
      ..addAll((j['meds'] as List? ?? const [])
          .map((e) => Medication.fromJson(e as Map<String, dynamic>)));
    soundOn = j['soundOn'] as bool? ?? soundOn;
    alarmSound = j['alarmSound'] as String? ?? alarmSound;
    themeMode = ThemeMode.values
        .firstWhere((m) => m.name == j['themeMode'], orElse: () => themeMode);
    textScale = (j['textScale'] as num?)?.toDouble() ?? textScale;
    colorblind = j['colorblind'] as bool? ?? colorblind;
    history
      ..clear()
      ..addAll({
        for (final e in (j['history'] as Map? ?? const {}).entries)
          e.key as String: [
            for (final r in e.value as List)
              DoseRecord.fromJson(r as Map<String, dynamic>)
          ]
      });
  }

  /// Al empezar un día nuevo, las tomas de ayer vuelven a «Pendiente».
  /// Se llama al abrir la app y cada vez que vuelve a primer plano.
  void refreshDay() {
    final now = today();
    var changed = false;
    for (final m in meds) {
      if (m.takenAt != null &&
          (m.takenDay == null || !_sameDay(m.takenDay!, now))) {
        m
          ..takenAt = null
          ..takenDay = null;
        changed = true;
      }
    }
    if (changed) notifyListeners();
  }

  // ---- Avisos de toma (RF-05) ----

  /// Fecha y hora actuales (combinando los relojes inyectables).
  DateTime now() {
    final d = today();
    final c = clock();
    return DateTime(d.year, d.month, d.day, c.hour, c.minute);
  }

  /// Momento de hoy en el que toca la toma.
  DateTime dueAt(Medication m) {
    final d = today();
    return DateTime(d.year, d.month, d.day, m.time.hour, m.time.minute);
  }

  /// Revisión cruzada T4: marcar con más de 2 h de antelación pide confirmar.
  static const earlyMinutes = 120;

  /// Minutos que faltan para la hora de la toma (negativo si ya pasó).
  int minutesUntil(Medication m) =>
      (m.time.hour * 60 + m.time.minute) - (clock().hour * 60 + clock().minute);

  /// Marcarla ahora sería adelantarse más de 2 h: hay que confirmarlo.
  bool needsEarlyConfirm(Medication m) => minutesUntil(m) > earlyMinutes;

  /// La toma de hoy se marcó más de 2 h antes de su hora.
  static bool takenEarly(Medication m) =>
      m.takenAt != null &&
      (m.time.hour * 60 + m.time.minute) -
              (m.takenAt!.hour * 60 + m.takenAt!.minute) >
          earlyMinutes;

  /// La toma se ha retrasado (15 min o más) y sigue sin marcar.
  bool isLate(Medication m) =>
      !m.isTaken && now().difference(dueAt(m)).inMinutes >= 15;

  /// Tomas que ya han llegado o pasado su hora, siguen sin marcar y no están
  /// aplazadas, por orden de hora. Cada una tiene SU alerta: se muestran de
  /// una en una (al cerrar una, salta la siguiente).
  List<Medication> get dueAlerts {
    final n = now();
    return todayMeds
        .where((m) =>
            !m.isTaken &&
            !n.isBefore(dueAt(m)) &&
            (m.snoozedUntil == null || !n.isBefore(m.snoozedUntil!)))
        .toList();
  }

  /// La alerta que toca mostrar ahora: la de la notificación pulsada si sigue
  /// pendiente; si no, la primera por hora.
  Medication? get dueForAlert {
    final due = dueAlerts;
    return due.where((m) => m.id == preferredAlert).firstOrNull ??
        due.firstOrNull;
  }

  /// «Recordar en 15 min»: 15 minutos desde AHORA. Devuelve la nueva hora.
  TimeOfDay snooze(Medication m) {
    final until = now().add(const Duration(minutes: 15));
    m.snoozedUntil = until;
    notifyListeners();
    return TimeOfDay.fromDateTime(until);
  }

  /// Un medicamento añadido (o cambiado de hora) cuando su hora de hoy ya ha
  /// pasado no avisa hasta mañana: el tratamiento puede empezar mañana o ya
  /// se lo ha tomado. Sigue apareciendo como «Pendiente» por si quiere marcarlo.
  void _skipTodayIfPast(Medication m) {
    if (!m.isTaken && now().isAfter(dueAt(m))) {
      final d = today();
      m.snoozedUntil = DateTime(d.year, d.month, d.day + 1);
    } else {
      m.snoozedUntil = null;
    }
  }

  // ---- Recorrido 2: confirmar una toma ----
  void markTaken(Medication m) {
    m
      ..takenAt = clock()
      ..takenDay = today()
      ..snoozedUntil = null;
    notifyListeners();
  }

  /// RF-06: deshacer (o desmarcar) la confirmación. Si ya era la hora, el
  /// aviso volverá en 15 minutos (y no al instante, que sería molesto justo
  /// tras deshacer). Si aún no es la hora, avisará a su hora normal.
  void undoTaken(Medication m) {
    final n = now();
    m
      ..takenAt = null
      ..takenDay = null
      ..snoozedUntil =
          n.isBefore(dueAt(m)) ? null : n.add(const Duration(minutes: 15));
    notifyListeners();
  }

  // ---- Recorrido 1: añadir medicamento ----
  Medication add({
    required String name,
    required MedType type,
    required TimeOfDay time,
    required String dose,
    Frequency frequency = Frequency.daily,
    Set<int> weekdays = const {},
  }) =>
      addEach(
              name: name,
              type: type,
              times: [time],
              dose: dose,
              frequency: frequency,
              weekdays: weekdays)
          .first;

  /// «Varias veces al día»: una toma (con su alerta) por cada hora.
  List<Medication> addEach({
    required String name,
    required MedType type,
    required List<TimeOfDay> times,
    required String dose,
    Frequency frequency = Frequency.daily,
    Set<int> weekdays = const {},
  }) {
    final created = <Medication>[];
    for (final time in times) {
      final next = meds.isEmpty
          ? 1
          : meds.map((m) => m.id).reduce((a, b) => a > b ? a : b) + 1;
      final m = Medication(
          id: next,
          name: name,
          type: type,
          time: time,
          dose: dose,
          frequency: frequency,
          weekdays: {...weekdays},
          startDay: today());
      _skipTodayIfPast(m);
      meds.add(m);
      created.add(m);
    }
    lastSaved = [for (final m in created) m.id];
    notifyListeners();
    return created;
  }

  /// Tomas creadas o editadas en el último guardado (pantalla «Guardado»).
  List<int> lastSaved = [];

  void update(Medication m,
      {required String name,
      required MedType type,
      required TimeOfDay time,
      required String dose,
      Frequency? frequency,
      Set<int>? weekdays}) {
    final f = frequency ?? m.frequency;
    if (f == Frequency.alternate && m.frequency != Frequency.alternate) {
      m.startDay = today(); // «un día sí y otro no» empieza hoy
    }
    m
      ..name = name
      ..type = type
      ..time = time
      ..dose = dose
      ..frequency = f
      ..weekdays = {...(weekdays ?? m.weekdays)};
    _skipTodayIfPast(m);
    lastSaved = [m.id];
    notifyListeners();
  }

  void remove(Medication m) {
    meds.remove(m);
    notifyListeners();
  }

  // ---- Ajustes ----
  void setSound(bool v) {
    soundOn = v;
    notifyListeners();
  }

  void cycleAlarmSound() {
    const sounds = ['Campana suave', 'Timbre', 'Melodía'];
    alarmSound = sounds[(sounds.indexOf(alarmSound) + 1) % sounds.length];
    notifyListeners();
  }

  void setDark(bool v) {
    themeMode = v ? ThemeMode.dark : ThemeMode.light;
    notifyListeners();
  }

  void setColorblind(bool v) {
    colorblind = v;
    notifyListeners();
  }

  void setTextScale(double v) {
    textScale = v;
    notifyListeners();
  }

  void setSimulation(VisionSim v) {
    simulation = v;
    notifyListeners();
  }
}

/// Da acceso al estado desde cualquier widget sin paquetes externos.
class AppScope extends InheritedNotifier<AppState> {
  const AppScope({super.key, required AppState state, required super.child})
      : super(notifier: state);

  static AppState of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<AppScope>()!.notifier!;
}

/// Fecha en español sin dependencias («Martes, 10 de noviembre»).
String spanishDate(DateTime d) {
  const days = [
    'Lunes',
    'Martes',
    'Miércoles',
    'Jueves',
    'Viernes',
    'Sábado',
    'Domingo'
  ];
  const months = [
    'enero',
    'febrero',
    'marzo',
    'abril',
    'mayo',
    'junio',
    'julio',
    'agosto',
    'septiembre',
    'octubre',
    'noviembre',
    'diciembre'
  ];
  return '${days[d.weekday - 1]}, ${d.day} de ${months[d.month - 1]}';
}
