import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../routes.dart';
import '../state/app_state.dart';
import '../theme/app_palette.dart';
import '../widgets/components.dart';

// ============================================================
// Pantalla 2 · AÑADIR / EDITAR MEDICAMENTO (recorrido 1)
// ============================================================
class AddMedicationScreen extends StatefulWidget {
  const AddMedicationScreen(
      {super.key, this.editId, this.showErrorsOnStart = false});

  /// Si no es null, se edita un medicamento existente.
  final int? editId;

  /// Solo para generar la evidencia del estado de error.
  final bool showErrorsOnStart;

  @override
  State<AddMedicationScreen> createState() => _AddMedicationScreenState();
}

class _AddMedicationScreenState extends State<AddMedicationScreen> {
  final _name = TextEditingController();
  final _dose = TextEditingController(text: '1 pastilla');
  final _nameFocus = FocusNode();
  final _doseFocus = FocusNode();
  MedType _type = MedType.pastilla;

  /// Una o varias horas («varias veces al día»): cada una es una toma con su
  /// propia alerta.
  List<TimeOfDay> _times = [const TimeOfDay(hour: 9, minute: 0)];
  Frequency _frequency = Frequency.daily;
  Set<int> _weekdays = {};
  String? _nameError;
  String? _doseError;
  String? _daysError;
  bool _dirty = false;
  Medication? _editing;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (widget.editId != null && _editing == null) {
      _editing = AppScope.of(context).byId(widget.editId!);
      _name.text = _editing!.name;
      _dose.text = _editing!.dose;
      _type = _editing!.type;
      _times = [_editing!.time];
      _frequency = _editing!.frequency;
      _weekdays = {..._editing!.weekdays};
    }
    if (widget.showErrorsOnStart && _nameError == null) _validate();
  }

  @override
  void dispose() {
    _name.dispose();
    _dose.dispose();
    _nameFocus.dispose();
    _doseFocus.dispose();
    super.dispose();
  }

  /// Mensajes de error: qué ha pasado + cómo corregirlo (sin jerga).
  bool _validate() {
    final n = _name.text.trim();
    final d = _dose.text.trim();
    _nameError = n.isEmpty
        ? 'Falta el nombre. Escríbelo como aparece en la caja, por ejemplo «Paracetamol».'
        : n.length > 60
            ? 'El nombre es demasiado largo. Usa como máximo 60 letras.'
            : null;
    _doseError = d.isEmpty
        ? 'Falta la cantidad. Escribe cuánto tomas cada vez, por ejemplo «1 pastilla».'
        : null;
    _daysError = _frequency == Frequency.weekdays && _weekdays.isEmpty
        ? 'Faltan los días. Marca al menos un día de la semana.'
        : null;
    return _nameError == null && _doseError == null && _daysError == null;
  }

  void _save() {
    final state = AppScope.of(context);
    if (!_validate()) {
      // Los datos escritos NO se borran (RF-02 / RNF-O04); el foco va al
      // primer campo con error para TalkBack y teclado.
      setState(() {});
      if (_nameError != null) {
        _nameFocus.requestFocus();
      } else if (_doseError != null) {
        _doseFocus.requestFocus();
      }
      return;
    }
    final times = [..._times]..sort((a, b) => _min(a) - _min(b));
    final Medication m;
    if (_editing != null) {
      state.update(_editing!,
          name: _name.text.trim(),
          type: _type,
          time: times.first,
          dose: _dose.text.trim(),
          frequency: _frequency,
          weekdays: _weekdays);
      m = _editing!;
      // Si al editar se añaden horas, cada una es una toma nueva.
      if (times.length > 1) {
        state.addEach(
            name: _name.text.trim(),
            type: _type,
            times: times.sublist(1),
            dose: _dose.text.trim(),
            frequency: _frequency,
            weekdays: _weekdays);
        state.lastSaved = [m.id, ...state.lastSaved];
      }
    } else {
      m = state
          .addEach(
              name: _name.text.trim(),
              type: _type,
              times: times,
              dose: _dose.text.trim(),
              frequency: _frequency,
              weekdays: _weekdays)
          .first;
    }
    _dirty = false;
    HapticFeedback.mediumImpact(); // confirmación táctil (tema 2)
    Navigator.pushReplacementNamed(context, Routes.saved, arguments: m.id);
  }

  static int _min(TimeOfDay t) => t.hour * 60 + t.minute;

  /// Cambia la hora [index]; si [index] es null, añade una hora nueva.
  Future<void> _pickTime([int? index]) async {
    final t = await showTimePicker(
      context: context,
      initialTime:
          index == null ? const TimeOfDay(hour: 21, minute: 0) : _times[index],
      // Entrada por teclado: evita el gesto de arrastre preciso del reloj.
      initialEntryMode: TimePickerEntryMode.input,
      helpText: 'Hora de la toma',
      cancelText: 'Cancelar',
      // Verbo de la acción en lugar de «Aceptar» (tema 1: consistencia).
      confirmText: 'Usar esta hora',
      builder: (c, child) => MediaQuery(
        data: MediaQuery.of(c).copyWith(alwaysUse24HourFormat: true),
        child: child!,
      ),
    );
    if (t == null) return;
    setState(() {
      if (index == null) {
        if (!_times.contains(t)) _times.add(t);
      } else {
        _times[index] = t;
      }
      _dirty = true;
    });
  }

  void _toggleQuickTime(TimeOfDay t) => setState(() {
        if (_times.contains(t)) {
          if (_times.length > 1) _times.remove(t); // siempre queda una hora
        } else {
          _times.add(t);
        }
        _dirty = true;
      });

  /// Salir sin guardar: si hay datos escritos se pide confirmación.
  Future<bool> _confirmDiscard() async {
    if (!_dirty) return true;
    final r = await showDialog<bool>(
      context: context,
      builder: (d) => AlertDialog(
        title: const Text('¿Salir sin guardar?'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text('Lo que has escrito se perderá.'),
            const SizedBox(height: Gap.l),
            FilledButton(
                onPressed: () => Navigator.pop(d, false),
                child: const Text('Seguir editando')),
            const SizedBox(height: Gap.s),
            OutlinedButton(
                onPressed: () => Navigator.pop(d, true),
                child: const Text('Salir sin guardar')),
          ],
        ),
      ),
    );
    return r ?? false;
  }

  Future<void> _leave() async {
    if (await _confirmDiscard() && mounted) {
      _dirty = false;
      Navigator.pop(context);
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = AppPalette.of(context);
    final t = Theme.of(context).textTheme;
    final hasErrors =
        _nameError != null || _doseError != null || _daysError != null;
    final errorCount =
        [_nameError, _doseError, _daysError].whereType<String>().length;

    return PopScope(
      canPop: !_dirty,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _leave();
      },
      child: Scaffold(
        appBar: AppBar(
          // Decisión S3: «Atrás» + «Cancelar» visible con texto.
          leading: IconButton(
            tooltip: 'Atrás',
            icon: const Icon(Icons.arrow_back),
            onPressed: _leave,
          ),
          actions: [
            // La barra superior tiene un ancho fijo: a más de ×2 «Cancelar»
            // no cabría. Se limita a ×2 (comprobado al 200 %) en vez de
            // cortarse; el contenido de la pantalla sí crece sin límite.
            MediaQuery.withClampedTextScaling(
              maxScaleFactor: 2.0,
              child: Padding(
                padding: const EdgeInsets.only(right: Gap.m),
                child: OutlinedButton.icon(
                  onPressed: _leave,
                  icon: const Icon(Icons.close),
                  label: const Text('Cancelar'),
                ),
              ),
            ),
          ],
        ),
        body: SafeArea(
          // SingleChildScrollView (no ListView): todos los campos están
          // siempre construidos, así el foco puede ir al campo con error
          // aunque esté fuera de la pantalla (TB8), también al 200 %.
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(Gap.m),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Semantics(
                  header: true,
                  child: Text(
                    _editing == null
                        ? 'Añadir medicamento'
                        : 'Editar ${_editing!.name}',
                    style: t.headlineSmall,
                  ),
                ),
                const SizedBox(height: Gap.m),
                if (hasErrors) ...[
                  _ErrorSummary(count: errorCount),
                  const SizedBox(height: Gap.m),
                ],
                _Field(
                  label: 'Nombre del medicamento',
                  requiredField: true,
                  child: TextField(
                    controller: _name,
                    focusNode: _nameFocus,
                    textCapitalization: TextCapitalization.sentences,
                    textInputAction: TextInputAction.next,
                    style: t.bodyLarge,
                    onChanged: (_) => setState(() {
                      _dirty = true;
                      if (_nameError != null) _validate();
                    }),
                    decoration: InputDecoration(
                      hintText: 'Ej.: Paracetamol',
                      // `error` (widget) en lugar de `errorText`: con errorText
                      // Flutter añade además el mensaje como «pista» y, al
                      // fusionar etiqueta y campo, TalkBack lo leía dos veces.
                      error: _nameError == null ? null : Text(_nameError!),
                      suffixIcon: _nameError != null
                          ? Icon(Icons.error_outline, color: p.error)
                          : null,
                    ),
                  ),
                ),
                const SizedBox(height: Gap.l),
                _TypeSelector(
                  value: _type,
                  onChanged: (v) => setState(() {
                    _type = v;
                    _dirty = true;
                  }),
                ),
                const SizedBox(height: Gap.l),
                _FrequencySelector(
                  value: _frequency,
                  weekdays: _weekdays,
                  error: _daysError,
                  onChanged: (f) => setState(() {
                    _frequency = f;
                    _dirty = true;
                    if (_daysError != null) _validate();
                  }),
                  onToggleDay: (d) => setState(() {
                    _weekdays.contains(d)
                        ? _weekdays.remove(d)
                        : _weekdays.add(d);
                    _dirty = true;
                    if (_daysError != null) _validate();
                  }),
                ),
                const SizedBox(height: Gap.l),
                // Sin MergeSemantics: con varias horas, cada una tiene su
                // propio botón para TalkBack («Toma 2: 21:00…»).
                Semantics(
                    header: false,
                    child: Text(
                        _times.length == 1
                            ? 'Hora de la toma'
                            : 'Horas de las tomas',
                        style: t.titleMedium)),
                const SizedBox(height: Gap.xs),
                for (var i = 0; i < _times.length; i++) ...[
                  Row(children: [
                    Expanded(
                      child: _TimeButton(
                        time: _times[i],
                        label: _times.length == 1
                            ? '${hhmm(_times[i])}. Pulsa para cambiar la hora'
                            : 'Toma ${i + 1}: ${hhmm(_times[i])}. Pulsa para cambiar la hora',
                        onPressed: () => _pickTime(i),
                      ),
                    ),
                    if (_times.length > 1) ...[
                      const SizedBox(width: Gap.xs),
                      OutlinedButton(
                        onPressed: () => setState(() {
                          _times.removeAt(i);
                          _dirty = true;
                        }),
                        child: Text('Quitar',
                            semanticsLabel:
                                'Quitar la toma de las ${hhmm(_times[i])}'),
                      ),
                    ],
                  ]),
                  const SizedBox(height: Gap.xs),
                ],
                Text(
                    'Te avisaremos con sonido, vibración y un mensaje en pantalla.',
                    style: t.bodySmall),
                const SizedBox(height: Gap.s),
                _QuickTimes(
                  selected: _times.toSet(),
                  onToggle: _toggleQuickTime,
                ),
                const SizedBox(height: Gap.xs),
                OutlinedButton.icon(
                  onPressed: () => _pickTime(),
                  icon: const Icon(Icons.add_alarm),
                  label: const Text('Añadir otra hora'),
                ),
                const SizedBox(height: Gap.l),
                _Field(
                  label: 'Cantidad en cada toma',
                  requiredField: true,
                  child: TextField(
                    controller: _dose,
                    focusNode: _doseFocus,
                    style: t.bodyLarge,
                    onChanged: (_) => setState(() {
                      _dirty = true;
                      if (_doseError != null) _validate();
                    }),
                    decoration: InputDecoration(
                      hintText: 'Ej.: 1 pastilla',
                      // `error` (widget) en lugar de `errorText`: con errorText
                      // Flutter añade además el mensaje como «pista» y, al
                      // fusionar etiqueta y campo, TalkBack lo leía dos veces.
                      error: _doseError == null ? null : Text(_doseError!),
                      suffixIcon: _doseError != null
                          ? Icon(Icons.error_outline, color: p.error)
                          : null,
                    ),
                  ),
                ),
                const SizedBox(height: Gap.xl),
              ],
            ),
          ),
        ),
        bottomNavigationBar: SafeArea(
          child: Container(
            decoration: BoxDecoration(
              color: p.surface,
              border: Border(top: BorderSide(color: p.divider)),
            ),
            padding: const EdgeInsets.all(Gap.m),
            child: FilledButton.icon(
              style: FilledButton.styleFrom(
                  minimumSize: const Size.fromHeight(64)),
              onPressed: _save,
              icon: const Icon(Icons.check),
              label: Text(
                  _editing == null ? 'Guardar medicamento' : 'Guardar cambios'),
            ),
          ),
        ),
      ),
    );
  }
}

/// Resumen de errores arriba del formulario: icono + título + explicación.
class _ErrorSummary extends StatelessWidget {
  const _ErrorSummary({required this.count});
  final int count;

  @override
  Widget build(BuildContext context) {
    final p = AppPalette.of(context);
    final t = Theme.of(context).textTheme;
    return Semantics(
      liveRegion: true,
      child: Container(
        padding: const EdgeInsets.all(Gap.m),
        decoration: BoxDecoration(
          color: p.errorContainer,
          borderRadius: BorderRadius.circular(Gap.radius),
          border: Border.all(color: p.error, width: 2),
        ),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Icon(Icons.warning_amber_rounded, color: p.error, size: 28),
          const SizedBox(width: Gap.s),
          Expanded(
            child:
                Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('No se ha podido guardar',
                  style: t.titleMedium!.copyWith(color: p.error)),
              const SizedBox(height: 4),
              Text(
                count == 1
                    ? 'Revisa el campo marcado abajo. Lo demás que has escrito se ha conservado.'
                    : 'Revisa los $count campos marcados abajo. Lo demás que has escrito se ha conservado.',
                style: t.bodyLarge!.copyWith(color: p.error),
              ),
            ]),
          ),
        ]),
      ),
    );
  }
}

/// Campo con etiqueta VISIBLE y persistente encima (no un placeholder que
/// desaparece). MergeSemantics une la etiqueta con el campo para TalkBack.
class _Field extends StatelessWidget {
  const _Field({
    required this.label,
    required this.child,
    this.requiredField = false,
  });
  final String label;
  final bool requiredField;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return MergeSemantics(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text.rich(TextSpan(children: [
            TextSpan(text: label, style: t.titleMedium),
            if (requiredField)
              TextSpan(text: ' (obligatorio)', style: t.bodySmall),
          ])),
          const SizedBox(height: Gap.xs),
          child,
        ],
      ),
    );
  }
}

class _TimeButton extends StatelessWidget {
  const _TimeButton(
      {required this.time, required this.onPressed, required this.label});
  final TimeOfDay time;
  final VoidCallback onPressed;
  final String label;

  @override
  Widget build(BuildContext context) {
    final p = AppPalette.of(context);
    final t = Theme.of(context).textTheme;
    return Semantics(
      button: true,
      label: label,
      excludeSemantics: true,
      child: FocusHighlight(
        builder: (context, focused, onFocusChange) => Material(
          color: p.surface,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(Gap.radius),
            side: focused
                ? BorderSide(color: p.text, width: 3)
                : BorderSide(color: p.border, width: 2),
          ),
          child: InkWell(
            borderRadius: BorderRadius.circular(Gap.radius),
            onFocusChange: onFocusChange,
            onTap: onPressed,
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 56),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                    horizontal: Gap.m, vertical: Gap.s),
                // Wrap: con letra muy grande, «Cambiar» baja a otra línea
                // en lugar de cortarse.
                child: SizedBox(
                  width: double.infinity,
                  child: Wrap(
                    alignment: WrapAlignment.spaceBetween,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    spacing: Gap.s,
                    children: [
                      Row(mainAxisSize: MainAxisSize.min, children: [
                        Icon(Icons.schedule, color: p.text),
                        const SizedBox(width: Gap.s),
                        Flexible(child: Text(hhmm(time), style: t.titleLarge)),
                      ]),
                      Text('Cambiar',
                          style: t.labelLarge!.copyWith(color: p.primary)),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Accesos rápidos a la hora (tema 3: reconocer es más fácil que recordar).
/// Se mantiene la hora exacta con teclado con el botón «Cambiar».
class _QuickTimes extends StatelessWidget {
  const _QuickTimes({required this.selected, required this.onToggle});
  final Set<TimeOfDay> selected;
  final ValueChanged<TimeOfDay> onToggle;

  static const options = [
    ('Mañana', TimeOfDay(hour: 9, minute: 0)),
    ('Tarde', TimeOfDay(hour: 15, minute: 0)),
    ('Noche', TimeOfDay(hour: 21, minute: 0)),
  ];

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final p = AppPalette.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('O elige uno o varios momentos del día:', style: t.bodySmall),
        const SizedBox(height: Gap.xs),
        Wrap(
          spacing: Gap.xs,
          runSpacing: Gap.xs,
          children: [
            // ChoiceChip: componente estándar de «elige una opción»; anuncia
            // «seleccionado» a TalkBack y muestra la marca ✓ (no solo color).
            for (final (label, time) in options)
              ChoiceChip(
                selected: selected.contains(time),
                onSelected: (_) => onToggle(time),
                label: Text('$label · ${hhmm(time)}'),
                labelStyle: t.labelLarge,
                padding: const EdgeInsets.symmetric(
                    horizontal: Gap.xs, vertical: Gap.xs),
                side: WidgetStateBorderSide.resolveWith((s) => BorderSide(
                      color: s.contains(WidgetState.focused)
                          ? p.text
                          : s.contains(WidgetState.selected)
                              ? p.primary
                              : p.border,
                      width: s.contains(WidgetState.focused) ? 3 : 2,
                    )),
              ),
          ],
        ),
      ],
    );
  }
}

/// ¿Qué días lo tomas? Botones de opción estándar (TalkBack: «Todos los
/// días, botón de opción, seleccionado») y, si son algunos días, los días de
/// la semana con su nombre completo para TalkBack.
class _FrequencySelector extends StatelessWidget {
  const _FrequencySelector({
    required this.value,
    required this.weekdays,
    required this.error,
    required this.onChanged,
    required this.onToggleDay,
  });
  final Frequency value;
  final Set<int> weekdays;
  final String? error;
  final ValueChanged<Frequency> onChanged;
  final ValueChanged<int> onToggleDay;

  @override
  Widget build(BuildContext context) {
    final p = AppPalette.of(context);
    final t = Theme.of(context).textTheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('¿Qué días lo tomas?', style: t.titleMedium),
        RadioGroup<Frequency>(
          groupValue: value,
          onChanged: (f) {
            if (f != null) onChanged(f);
          },
          child: Column(children: [
            for (final f in Frequency.values)
              RadioListTile<Frequency>(
                value: f,
                contentPadding: EdgeInsets.zero,
                title: Text(f.label, style: t.bodyLarge),
              ),
          ]),
        ),
        if (value == Frequency.weekdays) ...[
          Wrap(
            spacing: Gap.xs,
            runSpacing: Gap.xs,
            children: [
              for (var d = 1; d <= 7; d++)
                FilterChip(
                  selected: weekdays.contains(d),
                  onSelected: (_) => onToggleDay(d),
                  label: Text(weekdayShort[d - 1],
                      semanticsLabel: weekdayNames[d - 1]),
                  labelStyle: t.labelLarge,
                  side: WidgetStateBorderSide.resolveWith((s) => BorderSide(
                        color: s.contains(WidgetState.focused)
                            ? p.text
                            : error != null
                                ? p.error
                                : s.contains(WidgetState.selected)
                                    ? p.primary
                                    : p.border,
                        width: s.contains(WidgetState.focused) ? 3 : 2,
                      )),
                ),
            ],
          ),
          if (error != null) ...[
            const SizedBox(height: Gap.xs),
            Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              ExcludeSemantics(
                  child: Icon(Icons.error_outline, color: p.error, size: 22)),
              const SizedBox(width: Gap.xs),
              Expanded(
                  child: Text(error!,
                      style: t.labelMedium!.copyWith(color: p.error))),
            ]),
          ],
        ],
      ],
    );
  }
}

/// Selector del tipo: tarjetas con pictograma + nombre. La opción elegida
/// se distingue por borde grueso, marca ✓ y negrita, no solo por el color.
class _TypeSelector extends StatelessWidget {
  const _TypeSelector({required this.value, required this.onChanged});
  final MedType value;
  final ValueChanged<MedType> onChanged;

  @override
  Widget build(BuildContext context) {
    final p = AppPalette.of(context);
    final t = Theme.of(context).textTheme;
    final big = MediaQuery.textScalerOf(context).scale(1) > 1.4;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Semantics(
            header: false,
            child: Text('Tipo de medicamento', style: t.titleMedium)),
        const SizedBox(height: Gap.xs),
        LayoutBuilder(builder: (context, c) {
          // Con letra muy grande, una opción por fila para no cortar el texto.
          final w = big ? c.maxWidth : (c.maxWidth - 2 * Gap.xs) / 3;
          return Wrap(
            spacing: Gap.xs,
            runSpacing: Gap.xs,
            children: [
              for (final type in MedType.values)
                SizedBox(
                  width: w,
                  child: Semantics(
                    inMutuallyExclusiveGroup: true,
                    selected: type == value,
                    button: true,
                    label: 'Tipo: ${type.label}',
                    excludeSemantics: true,
                    child: FocusHighlight(
                      builder: (context, focused, onFocusChange) => Material(
                        color: p.surface,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(Gap.radius),
                          side: BorderSide(
                            color: focused
                                ? p.text
                                : type == value
                                    ? p.primary
                                    : p.border,
                            width: type == value || focused ? 4 : 2,
                          ),
                        ),
                        child: InkWell(
                          borderRadius: BorderRadius.circular(Gap.radius),
                          onFocusChange: onFocusChange,
                          onTap: () => onChanged(type),
                          child: ConstrainedBox(
                            constraints: const BoxConstraints(minHeight: 88),
                            child: Stack(children: [
                              Center(
                                child: Padding(
                                  padding: const EdgeInsets.all(Gap.xs),
                                  child: Column(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Icon(type.icon, size: 32, color: p.text),
                                      const SizedBox(height: 4),
                                      Text(type.label,
                                          textAlign: TextAlign.center,
                                          style: type == value
                                              ? t.labelMedium
                                              : t.bodySmall!
                                                  .copyWith(color: p.text)),
                                    ],
                                  ),
                                ),
                              ),
                              if (type == value)
                                Positioned(
                                  top: 6,
                                  right: 6,
                                  child: Container(
                                    decoration: BoxDecoration(
                                        color: p.primary,
                                        shape: BoxShape.circle),
                                    padding: const EdgeInsets.all(2),
                                    child: Icon(Icons.check,
                                        size: 18, color: p.onPrimary),
                                  ),
                                ),
                            ]),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          );
        }),
      ],
    );
  }
}
