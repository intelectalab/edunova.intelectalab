# App de Edunova (Flutter)

Reemplaza a la app de React Native (`apps/movil`); mientras convivan se instala como `pe.edunova.app.flutter`.

```sh
flutter pub get
flutter test
flutter run --dart-define=API_URL=http://10.0.2.2:8100/api/v1   # emulador contra la API local
flutter build apk --release --dart-define=API_URL=https://edunova.intelectalab.com/api/v1
```

- Colores: `lib/tema/tokens.dart` se genera desde `packages/tokens/tokens.json` con `dart run tool/generar_tokens.dart`
  (el CI falla si no está al día).
- Letras: Lexend y Source Sans 3 en `assets/fuentes` (licencia OFL).

## Estructura

- `lib/logica`: reglas sin Flutter, portadas de la app de React Native con sus mismas pruebas (pestañas por rol,
  marca del colegio, vista de la app, avisos, letra grande y contraste, y lo de la familia: pensión, asistencia,
  notas, calendario, horario, trámites, tienda y movilidad).
- `lib/nucleo`: cliente de la API (`dio`, errores de Laravel en mensajes legibles), sesión y preferencias con
  Riverpod, y lo que se usa del teléfono (token en el llavero seguro, huella o rostro).
- `lib/pantallas` y `lib/widgets`: ingreso, recuperar contraseña, dos pasos, elegir colegio, pestañas por rol y perfil.
- `lib/pantallas/familia`: inicio, pagos, académico, avisos y servicios del colegio (movilidad con mapa de
  OpenStreetMap; el proveedor de mosaicos se cambia con `--dart-define=MAPA_MOSAICOS=…`).
- `lib/pantallas/alumno.dart`, `aula.dart` y `docente.dart`: inicio del alumno, aula (lecturas, tareas con foto,
  cuestionarios, encuesta), notas y avisos; inicio del docente, tomar asistencia, revisar entregas y conducta.
- `lib/pantallas/mensajes.dart`: bandeja, mensaje nuevo de la familia y conversación con fotos (familia y docente).
- `lib/logica/cola.dart`, `lib/nucleo/cola.dart` y `lib/pantallas/operacion.dart`: cola sin conexión cifrada
  (XChaCha20-Poly1305, clave en el llavero) que se envía sola al volver la señal, y la operación: puerta con el QR del
  carné, portería con la lista del turno, recorrido de movilidad con ubicación mientras dura, tópico y comedor.
  Sin señal la app abre con la última sesión, y al cerrar sesión se envía lo pendiente y se borra lo guardado.
- `lib/pantallas/oficina.dart`: dirección y oficina (asistencia del día, recaudación y deuda vencida, justificaciones y
  salidas anticipadas por resolver, trámites, conducta y admisión), cada bloque según los permisos de la persona.
- La versión final solo funciona con una API `https` (`--dart-define=API_URL=…`); en Android no hay copia de seguridad
  de los datos de la app.
- `test/apoyo.dart`: servidor y teléfono falsos para probar la sesión y las pantallas sin red.
