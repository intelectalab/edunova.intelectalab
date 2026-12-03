# Edunova · App móvil

Una sola app (React Native + Expo SDK 57) para todos los colegios: toma el logo y el color del
colegio activo. Esta primera versión trae la base (EDUN-195, 196 y 200):

- Ingreso con DNI o correo, segundo factor cuando el rol lo exige y elección de colegio.
- Token guardado solo en el almacén seguro del teléfono (Keychain / Keystore).
- Biometría opcional (huella o rostro) para volver a entrar.
- Notificaciones push con Expo Notifications: registro del token en la API, preferencias por
  tipo y apertura de la pantalla relacionada al tocar el aviso.

## Navegación según el rol (S36)

Pestañas inferiores con React Navigation (`navegacion.tsx`); la regla de qué ve cada rol está en
`navegacionLogica.ts` (con pruebas):

| Grupo | Roles | Pestañas |
|---|---|---|
| Familia | apoderado | Inicio · Pagos · Académico · Avisos · Perfil |
| Alumno (S37) | alumno | Inicio · Aula · Notas · Avisos · Perfil |
| Docente (S37) | docente, tutor, coordinador | Inicio · Asistencia · Revisar · Conducta · Perfil |
| Operación, oficina | el resto | Inicio (funciones del rol) · Perfil — se rehacen en S38–S39 |

- **Alumno** (`alumnoApp.tsx`, diseño `MOB/inicio_alumno`): saludo, clases de hoy con la que está en curso,
  pendientes de la semana (tareas y cuestionarios, `GET /app/alumno`) que abren su curso en Aula, préstamos de
  biblioteca y notas recientes; Notas reúne notas del periodo, libretas, asistencia y horario (`GET /mi/horario`).
- **Docente** (`docenteApp.tsx`): clases de hoy con «Tomar asistencia», aviso de secciones sin asistencia,
  entregas por revisar de todos sus cursos (`GET /aula/por-revisar`) con nota y comentario desde el celular, mi
  horario, y méritos o incidencias de los alumnos de sus secciones con aviso opcional a la familia.

- Quien tiene varios roles (p. ej. docente y apoderado) elige el modo en **Perfil**; se recuerda en el teléfono.
- **Inicio de la familia** (`familiaApp.tsx`, diseño `MOB/inicio_familia` del kit): selector de hijo con foto,
  pensión por vencer con «Pagar en línea», asistencia de hoy, notas recientes y libreta, tareas pendientes,
  comunicado importante con «Confirmar lectura» y los servicios de los módulos encendidos. Todo sale de
  una sola llamada, `GET /app/familia`; deslizar hacia abajo recarga.
- **Académico:** notas y libreta, asistencia del mes en calendario (`GET /familia/asistencia`) con justificar,
  tareas y horario de la sección (`GET /familia/horario`). **Pagos** y **Avisos** filtran por el hijo elegido.
- **Perfil:** tamaño de letra y alto contraste para toda la app (comparten la preferencia con el aula),
  avisos por tipo, huella o rostro, cambiar de colegio y cerrar sesión.
- Un aviso push abre su pestaña según su `pantalla` (`pestanaDeAviso`).

## Imagen de la plataforma y vista de la app

- **Colores y tipografías de la plataforma:** `tokens.ts` copia `packages/tokens/tokens.json` (una prueba
  verifica que no se desalineen): fondo, textos, líneas y estados son los de la web; el acento es el color del
  colegio (o el azul de la plataforma). Lexend para títulos y Source Sans 3 para textos, cargadas en `App.tsx`
  con `@expo-google-fonts` (`familia()` elige el peso; en Android cada peso es una familia).
- **Logo:** el del colegio (el mismo de la web) o, si no subió uno, el de Edunova: `assets/logo.png`, el
  mismo dibujo que `apps/web/src/recursos/logo-edunova.svg`. El ícono de la app (`assets/icon.png`, ícono
  adaptativo sobre el azul de la plataforma) y el de las notificaciones también son ese logo.
- **Lo que cambia en la web llega a la app:** al volver al frente (o deslizando hacia abajo) la app vuelve a
  leer `/auth/yo` (roles, módulos, color, logo) y `GET /app/vista`, y recarga los datos de la familia.
- **Vista de la app** (web: Configuración → Vista de la app): mensaje de bienvenida en la cabecera, orden y
  visibilidad de las tarjetas del inicio de la familia, servicios visibles y un banner de anuncios con imagen,
  enlace y fechas (`BannerAnuncio`, también en el inicio de los demás roles). Se guarda en
  `instituciones.configuracion.app` (`VistaApp` en la API).

## Desarrollo

Está fuera del workspace de pnpm (React Native necesita `node_modules` sin enlaces).

```bash
cd apps/movil
npm ci
cp .env.example .env.local   # EXPO_PUBLIC_API_URL apunta a la API
npx expo start               # abre en Expo Go o en un build de desarrollo
```

Verificaciones: `npm run typecheck`, `npm run lint`, `npm test`.

Las notificaciones push reales necesitan un build de desarrollo (no Expo Go) y el `projectId`
de EAS en `app.json` (`expo.extra.eas.projectId`); se configura al publicar en las tiendas (MOB-H04).

## Sin conexión (EDUN-197, 215, 217, 218)

La asistencia y las lecturas de QR del carné se guardan en el teléfono cuando no hay señal:
cifradas con XChaCha20-Poly1305 (la clave vive en el almacén seguro, nunca junto a los datos),
y se envían solas al recuperar la conexión, en orden y en bloques (`POST /asistencias/lote`).
Un error del servidor se reintenta hasta 5 veces; un rechazo por datos queda «con error» para
reintentar o descartar. El indicador de la pantalla de inicio muestra en línea / sin conexión y
cuántos registros esperan. Los conflictos los resuelve la hora real de cada registro.

## Justificar inasistencias (EDUN-96)

Los apoderados envían la justificación con una foto del sustento (cámara o galería, con
`expo-image-picker`); el tutor la acepta o rechaza en la web y la falta pasa de F a J.

## Puerta, portería, tópico y movilidad (EDUN-186, 214, 176, 163, 165)

- **Puerta:** además del QR del carné, se registra la asistencia con el DNI del alumno si olvidó el carné.
- **Portería:** al inicio del turno se descarga (cifrada) la lista de quién puede recoger a cada
  alumno; la salida se verifica con el documento de quien recoge, también sin señal, y se envía sola.
- **Tópico:** si el alumno se va, se elige quién lo retira entre sus apoderados y autorizados.
- **Movilidad:** las marcas de subida y bajada, la ubicación y el fin del recorrido se guardan en la
  cola cifrada y salen al volver la señal con su hora real. La ubicación sigue en segundo plano
  (`src/ubicacion.ts`, `expo-task-manager`) solo mientras el recorrido está en curso; en Android
  muestra un aviso fijo. Necesita un build (no funciona en Expo Go).

## Fases 3 y 4 en la app

- **Familia:** trámites con fotos de los requisitos y descarga del documento firmado; autorizaciones y
  documentos del colegio; autorizados a recoger y salidas anticipadas; tareas del aula de los hijos;
  movilidad en vivo (llegada estimada y mapa del teléfono); ficha de salud; menú del comedor;
  biblioteca (reservas y libros digitales); tienda del colegio (opcional).
- **Alumno:** aula virtual (avance en orden, entregas con foto, cuestionarios, encuesta) con letra
  grande y alto contraste; «Entrar a Moodle» si el colegio lo usa; biblioteca.
- **Personal:** pase de comedor con QR; marca de subida y bajada con el QR del carné (también sin
  señal, con la ruta guardada); atención básica del tópico sin señal. Al cerrar sesión se envía lo
  pendiente y se borra la base local cifrada.
- Los videos subidos al aula registran el porcentaje visto en la web; en la app se abren aparte.

## APK de pruebas (Android)

Para instalar en un celular sin pasar por la tienda. Se compila en la PC con Android Studio
(su JDK y el SDK de Android), sin cuenta de Expo:

```bash
npx expo prebuild --platform android --no-install
```

En `android/gradle.properties` (la carpeta `android/` no se sube a git):

```properties
org.gradle.jvmargs=-Xmx4096m -XX:MaxMetaspaceSize=1536m
reactNativeArchitectures=arm64-v8a
```

Luego, con `JAVA_HOME` apuntando al `jbr` de Android Studio y la dirección de la API:

```bash
cd android && EXPO_PUBLIC_API_URL=https://<servidor>/api/v1 NODE_ENV=production ./gradlew assembleRelease
```

El APK queda en `android/app/build/outputs/apk/release/app-release.apk`, firmado con la clave de
depuración: sirve para pruebas, no para Google Play. Con cuenta de Expo, `eas build -p android
--profile pruebas` hace lo mismo en la nube. Las notificaciones push necesitan el `projectId` de EAS.

`npx expo prebuild` cambia los scripts `android` e `ios` de `package.json`: no subas ese cambio.

## Tiendas y actualizaciones OTA (EDUN-198)

Perfiles de EAS en `eas.json` y `expo-updates` por versión de la app. Los pasos que dependen de
las cuentas de la empresa y las fichas de tienda están en `tienda/`.
