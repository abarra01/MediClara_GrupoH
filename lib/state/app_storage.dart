import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

/// Dónde se guarda el estado de la app entre una sesión y otra.
///
/// RNF-O03: los datos de salud se guardan íntegramente en el dispositivo.
/// No hay ninguna llamada a servidores ni a APIs externas.
/// RNF-O02: al ser local, funciona igual en «Modo avión».
abstract class AppStorage {
  /// Devuelve los datos guardados, o `null` si es la primera vez que se abre.
  Future<Map<String, dynamic>?> load();

  Future<void> save(Map<String, dynamic> data);
}

/// Almacenamiento real: SharedPreferences (en Android, un fichero privado de
/// la app al que no puede acceder ninguna otra aplicación).
class PrefsStorage implements AppStorage {
  PrefsStorage(this._prefs);

  static const _key = 'mediclara.estado.v1';
  final SharedPreferences _prefs;

  static Future<PrefsStorage> open() async =>
      PrefsStorage(await SharedPreferences.getInstance());

  @override
  Future<Map<String, dynamic>?> load() async {
    final raw = _prefs.getString(_key);
    if (raw == null) return null;
    try {
      return json.decode(raw) as Map<String, dynamic>;
    } catch (_) {
      // Datos dañados: se conservan aparte para no perderlos del todo y la
      // app arranca igualmente (no se bloquea al usuario).
      await _prefs.setString('$_key.danado', raw);
      return null;
    }
  }

  @override
  Future<void> save(Map<String, dynamic> data) =>
      _prefs.setString(_key, json.encode(data));
}

/// Almacenamiento en memoria (pruebas automáticas).
class MemoryStorage implements AppStorage {
  Map<String, dynamic>? data;
  int saves = 0;

  @override
  Future<Map<String, dynamic>?> load() async => data == null
      ? null
      : json.decode(json.encode(data)) as Map<String, dynamic>;

  @override
  Future<void> save(Map<String, dynamic> d) async {
    data = json.decode(json.encode(d)) as Map<String, dynamic>;
    saves++;
  }
}
