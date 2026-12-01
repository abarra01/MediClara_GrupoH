# MediClara · Grupo H · Accesibilidad 2026/27

App Flutter para registrar, consultar y confirmar la medicación diaria, diseñada
para personas mayores con vista cansada y para usuarios de TalkBack.

## Recorridos críticos (semana 1)

1. **Añadir un medicamento**: «Añadir medicamento» → formulario → «Guardar medicamento».
2. **Confirmar una toma**: alerta «Es la hora de tu medicación» → «Ya me lo he tomado»
   (o «Marcar como tomado» en la tarjeta) → aviso superior con «Deshacer».
3. **Consultar el resumen del día**: pantalla «Medicación de hoy» (Mañana / Tarde / Noche).

Los datos se guardan solo en el móvil (sin servidor ni Internet) y se conservan
al cerrar la app. La primera vez arranca con cuatro medicamentos de ejemplo.
La alerta salta sola a la hora de cada toma (o al abrir la app si ya pasó), y con
la app cerrada llega como notificación del sistema. Para probarla sin esperar:
«Demostración: simular aviso de toma» (solo enseña la alerta: no marca nada).

Cada medicamento puede tomarse todos los días, un día sí y otro no o algunos
días de la semana, y a una o varias horas. Las notificaciones llevan el botón
«Ya me lo he tomado» y se repiten cada 10 minutos durante una hora si nadie
responde. «Ver días anteriores» muestra lo que se marcó cada día.

## Ejecutar

```bash
flutter pub get
flutter run                 # móvil/emulador Android (o -d chrome)
flutter build apk --release # APK instalable para la prueba con TalkBack
```

## Pruebas

```bash
flutter test                # 176 pruebas: 48×48, etiquetas, contraste, texto al 200 %,
                            # recorridos, orden de lectura, semántica, teclado,
                            # guardado, avisos, frecuencias, días anteriores y
                            # colores para daltonismo
flutter test test_evidencias --update-goldens   # regenera capturas y orden de lectura
```

## Estructura

| Carpeta | Contenido |
|---|---|
| `lib/theme/` | Paleta medida (claro/oscuro) y tema: tipografía Atkinson Hyperlegible, botones ≥ 48×48 |
| `lib/screens/` | Las 6 pantallas del mapa de navegación de la semana 3 |
| `lib/widgets/components.dart` | Componentes reutilizables con su semántica (tarjeta de toma, estado, avisos) |
| `lib/state/` | Estado de la app y guardado local (`app_storage.dart`) |
| `lib/services/` | Avisos del sistema con la app cerrada (`flutter_local_notifications`) |
| `test/` | Pruebas automáticas de accesibilidad y de los recorridos |
| `test_evidencias/` | Generadores de capturas y del orden de lectura de TalkBack |
| `docs/pdf/` | Memoria del proyecto (`Grupo_H-Memoria_v5.pdf`) |

## Compilar el APK con un SDK de Android mínimo

`shared_preferences_android` está fijado por debajo de 2.5 (las 2.5.x necesitan
CMake y NDK) y `flutter_local_notifications` en la 22.x (la 23 exige `compileSdk 37`).
