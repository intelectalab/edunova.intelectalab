import 'dart:async';

import 'package:flutter/foundation.dart';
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
Future<bool> pedirPermisoUbicacion() async {
  if (!await Geolocator.isLocationServiceEnabled()) return false;
  var p = await Geolocator.checkPermission();
  if (p == LocationPermission.denied) p = await Geolocator.requestPermission();
  return p == LocationPermission.whileInUse || p == LocationPermission.always;
}

typedef RecorridoActivo = ({int recorrido, int ruta, String sentido});

final recorridoProvider = NotifierProvider<RecorridoNotifier, RecorridoActivo?>(RecorridoNotifier.new);

class RecorridoNotifier extends Notifier<RecorridoActivo?> {
  StreamSubscription<Position>? _seguimiento;

  @override
  RecorridoActivo? build() {
    ref.onDispose(() => _seguimiento?.cancel());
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
    await _seguimiento?.cancel();
    final ajustes = defaultTargetPlatform == TargetPlatform.android
        ? AndroidSettings(
            distanceFilter: 25,
            intervalDuration: const Duration(seconds: segundosPosicion),
            foregroundNotificationConfig: const ForegroundNotificationConfig(
              notificationTitle: 'Recorrido en curso',
              notificationText: 'Edunova comparte la ubicación de la movilidad con las familias hasta que finalices el recorrido.',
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
      _seguimiento = Geolocator.getPositionStream(locationSettings: ajustes).listen((p) => _guardar(r.recorrido, p), onError: (Object _) {});
    } on Object {
      // Sin servicio de ubicación: las marcas siguen funcionando.
    }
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
    await _seguimiento?.cancel();
    _seguimiento = null;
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
