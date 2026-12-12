import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:geolocator/geolocator.dart';

import '../logica/cola.dart' show Tipo;
import 'cola.dart';
import 'sesion.dart';

// EDUN-165 · Ubicación del recorrido de movilidad.
//
// - Solo mientras hay un recorrido en curso: al finalizarlo se detiene (las familias no ven la ubicación fuera
//   del recorrido).
// - Cada posición se guarda cifrada en la cola y se envía por lote; sin señal se acumula (con tope) y sale al
//   volver la conexión con su hora real.
// - En Android sigue con la pantalla apagada o la app en segundo plano gracias a un aviso fijo («Recorrido en
//   curso») mientras dure. Si el sistema cierra la app, al abrirla se retoma el recorrido guardado.

const segundosPosicion = 20;

/// Permiso de ubicación: true si se puede seguir el recorrido.
Future<bool> pedirPermisoUbicacion({bool preguntar = true}) async {
  if (!await Geolocator.isLocationServiceEnabled()) return false;
  var p = await Geolocator.checkPermission();
  if (p == LocationPermission.denied && preguntar) p = await Geolocator.requestPermission();
  return p == LocationPermission.whileInUse || p == LocationPermission.always;
}

/// Permiso de notificaciones (Android 13 o más): sin él, el aviso fijo «Recorrido en curso» no se ve y el conductor
/// no sabe que comparte su ubicación. No bloquea el recorrido: el servicio de ubicación funciona igual.
Future<bool> pedirPermisoNotificaciones() async {
  if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) return true;
  try {
    return await const MethodChannel('pe.edunova/permisos').invokeMethod<bool>('notificaciones') ?? false;
  } on MissingPluginException {
    return true;
  } on PlatformException {
    return false;
  }
}

typedef RecorridoActivo = ({int recorrido, int ruta, String sentido});

final recorridoProvider = NotifierProvider<RecorridoNotifier, RecorridoActivo?>(RecorridoNotifier.new);

/// Aviso para el conductor cuando la ubicación no se está compartiendo (GPS apagado o sin permiso).
final avisoUbicacionProvider = NotifierProvider<AvisoUbicacion, String?>(AvisoUbicacion.new);

class AvisoUbicacion extends Notifier<String?> {
  @override
  String? build() => null;

  void poner(String? texto) => state = texto;
}

/// Al abrir la app (operación) se retoma el recorrido que quedó en curso, sin esperar a entrar a su pantalla.
final retomarRecorridoProvider = FutureProvider<void>((ref) async {
  final n = ref.read(recorridoProvider.notifier);
  if (ref.read(recorridoProvider) != null) return;
  final r = await n.guardado();
  if (r != null && await pedirPermisoUbicacion(preguntar: false)) {
    await n.iniciar(r);
    // Un recorrido iniciado antes de que la app pidiera este permiso también debe verse en el aviso fijo.
    await pedirPermisoNotificaciones();
  }
});

class RecorridoNotifier extends Notifier<RecorridoActivo?> {
  StreamSubscription<Position>? _seguimiento;
  Timer? _reintento;

  @override
  RecorridoActivo? build() {
    ref.onDispose(() {
      _seguimiento?.cancel();
      _reintento?.cancel();
    });
    return null;
  }

  /// El recorrido que quedó en curso en el teléfono (si la app se cerró a mitad).
  Future<RecorridoActivo?> guardado() async {
    final t = await ref.read(dispositivoProvider).leerPreferencia(claveRecorrido);
    final p = (t ?? '').split('|');
    if (p.length != 3) return null;
    final recorrido = int.tryParse(p[0]);
    final ruta = int.tryParse(p[1]);
    return recorrido == null || ruta == null ? null : (recorrido: recorrido, ruta: ruta, sentido: p[2]);
  }

  /// Empieza (o retoma) a compartir la ubicación del recorrido.
  Future<void> iniciar(RecorridoActivo r) async {
    await ref.read(dispositivoProvider).guardarPreferencia(claveRecorrido, '${r.recorrido}|${r.ruta}|${r.sentido}');
    state = r;
    _reintento?.cancel();
    await _seguimiento?.cancel();
    // Con el gestor de ubicación de Android y no el de Google: el de Google exige sus ajustes de precisión y, si no
    // están, falla con «servicio desactivado» aunque el GPS esté encendido (pasó en el emulador); también sirve en
    // teléfonos sin servicios de Google.
    final ajustes = defaultTargetPlatform == TargetPlatform.android
        ? AndroidSettings(
            forceLocationManager: true,
            distanceFilter: 25,
            intervalDuration: const Duration(seconds: segundosPosicion),
            foregroundNotificationConfig: const ForegroundNotificationConfig(
              notificationTitle: 'Recorrido en curso',
              notificationText: 'Edunova comparte la ubicación de la movilidad con las familias hasta que finalices el recorrido.',
              // El bus de res/drawable (sin él, Android muestra un cuadrado genérico).
              notificationIcon: AndroidResource(name: 'ic_recorrido'),
              enableWakeLock: true,
            ),
          )
        : AppleSettings(
            distanceFilter: 25,
            activityType: ActivityType.automotiveNavigation,
            pauseLocationUpdatesAutomatically: false,
            showBackgroundLocationIndicator: true,
            allowBackgroundLocationUpdates: true,
          );
    try {
      _seguimiento = Geolocator.getPositionStream(locationSettings: ajustes).listen(
        (p) {
          ref.read(avisoUbicacionProvider.notifier).poner(null);
          _guardar(r.recorrido, p);
        },
        onError: (Object _) => _fallo(r),
        cancelOnError: true,
      );
    } on Object {
      _fallo(r);
    }
  }

  /// Sin ubicación: las marcas siguen funcionando, pero el conductor debe saberlo; se reintenta cada 30 s.
  void _fallo(RecorridoActivo r) {
    ref
        .read(avisoUbicacionProvider.notifier)
        .poner('La ubicación no se está compartiendo con las familias. Enciende la ubicación (GPS) del teléfono y deja el permiso de la app.');
    _reintento?.cancel();
    _reintento = Timer(const Duration(seconds: 30), () {
      if (ref.mounted && state == r) unawaited(iniciar(r));
    });
  }

  Future<void> _guardar(int recorrido, Position p) => ref
      .read(colaProvider.notifier)
      .guardarOperacion(Tipo.movPos, {
        'recorrido_id': recorrido,
        'latitud': p.latitude,
        'longitud': p.longitude,
        'velocidad_kmh': p.speed >= 0 ? (p.speed * 36).round() / 10 : null,
        'precision_m': p.accuracy.round(),
        'registrado_at': p.timestamp.toUtc().toIso8601String(),
      })
      .then<void>((_) {}, onError: (Object _) {});

  /// Finaliza: deja de compartir la ubicación y guarda el fin (se envía solo, también sin señal).
  Future<void> finalizar() async {
    final r = state;
    _reintento?.cancel();
    await _seguimiento?.cancel();
    _seguimiento = null;
    ref.read(avisoUbicacionProvider.notifier).poner(null);
    await ref.read(dispositivoProvider).guardarPreferencia(claveRecorrido, '');
    state = null;
    if (r != null) {
      await ref.read(colaProvider.notifier).guardarOperacion(Tipo.movFin, {
        'recorrido_id': r.recorrido,
        'finalizado_at': DateTime.now().toUtc().toIso8601String(),
      });
    }
  }
}
