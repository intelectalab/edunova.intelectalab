import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../logica/cifrado.dart';
import '../logica/cola.dart' as cola;
import '../logica/cola.dart' show Operacion;
import '../logica/json.dart';
import 'api.dart';
import 'dispositivo.dart';
import 'sesion.dart';

// EDUN-197 / 217 / 218 · La cola sin conexión en el teléfono: las preferencias guardan lo cifrado con una clave
// del llavero seguro, se sigue el estado de la red y se sincroniza al recuperar la conexión (sin consultar al
// servidor en bucle). Lo usan la operación (puerta, portería, movilidad, tópico) y la asistencia del docente.

/// Datos sensibles descargados para trabajar sin señal (se borran al cerrar sesión, EDUN-216).
const claveRutas = 'edunova.mov.rutas';
const claveListaPorteria = 'edunova.porteria.lista';
const claveRecorrido = 'edunova.recorrido.activo';
const claveMarcasRecorrido = 'edunova.recorrido.marcas';
const claveSecciones = 'edunova.asistencia.secciones';
const claveAlumnosSeccion = 'edunova.asistencia.alumnos';
const _claveLlavero = 'edunova.cola.clave';

/// La red del teléfono: true con alguna conexión (wifi, datos o cable).
final conexionProvider = StreamProvider<bool>((ref) async* {
  final c = Connectivity();
  bool hay(List<ConnectivityResult> r) => r.any((x) => x != ConnectivityResult.none);
  try {
    yield hay(await c.checkConnectivity());
  } on Object {
    yield true;
  }
  yield* c.onConnectivityChanged.map(hay);
});

class _Preferencias implements cola.Almacen {
  _Preferencias(this._disp);

  final Dispositivo _disp;

  @override
  Future<String?> leer(String clave) => _disp.leerPreferencia(clave);

  @override
  Future<void> guardar(String clave, String valor) => _disp.guardarPreferencia(clave, valor);
}

class EstadoCola {
  const EstadoCola({this.enLinea = true, this.pendientes = 0, this.errores = const [], this.sincronizando = false, this.mensaje});

  final bool enLinea;
  final int pendientes;
  final List<Operacion> errores;
  final bool sincronizando;
  final String? mensaje;

  EstadoCola copiar({bool? enLinea, int? pendientes, List<Operacion>? errores, bool? sincronizando, String? mensaje, bool sinMensaje = false}) => EstadoCola(
    enLinea: enLinea ?? this.enLinea,
    pendientes: pendientes ?? this.pendientes,
    errores: errores ?? this.errores,
    sincronizando: sincronizando ?? this.sincronizando,
    mensaje: sinMensaje ? null : mensaje ?? this.mensaje,
  );
}

final colaProvider = NotifierProvider<ColaNotifier, EstadoCola>(ColaNotifier.new);

class ColaNotifier extends Notifier<EstadoCola> {
  Future<Cifrado>? _cifrado;
  bool? _anterior;

  /// Un solo almacén por sesión de la app: las escrituras de la cola se ordenan por almacén.
  late final cola.Almacen _almacen = _Preferencias(ref.read(dispositivoProvider));
  Cliente get _api => ref.read(clienteProvider);

  Timer? _borrarMensaje;

  @override
  EstadoCola build() {
    ref.onDispose(() => _borrarMensaje?.cancel());
    // Al pasar de sin conexión a con conexión (o al abrir la app con red) se envía lo pendiente.
    ref.listen(conexionProvider, (_, r) {
      final enLinea = r.value;
      if (enLinea == null) return;
      state = state.copiar(enLinea: enLinea);
      if (enLinea && _anterior != true) unawaited(sincronizarAhora());
      _anterior = enLinea;
    }, fireImmediately: true);
    unawaited(_leer());
    return const EstadoCola();
  }

  Future<Cifrado> cifrado() => _cifrado ??= () async {
    final disp = ref.read(dispositivoProvider);
    var hex = await disp.leerSecreto(_claveLlavero);
    if (hex == null || hex.length != 64) {
      final r = Random.secure();
      hex = aHex([for (var i = 0; i < 32; i++) r.nextInt(256)]);
      await disp.guardarSecreto(_claveLlavero, hex);
    }
    final azar = Random.secure();
    return CifradoXChaCha(deHex(hex), (n) => [for (var i = 0; i < n; i++) azar.nextInt(256)]);
  }();

  void _reflejar(List<Operacion> c) => state = state.copiar(pendientes: cola.pendientes(c), errores: cola.conError(c));

  Future<void> _leer() async {
    try {
      _reflejar(await cola.leerCola(_almacen, await cifrado()));
    } on Object {
      // Sin cola legible se empieza vacía.
    }
  }

  cola.Envio get _envio {
    final api = _api;
    List<cola.ResultadoLote> resultados(Json r) => [
      for (final x in lista(r['resultados'])) (id: '${x['id']}', ok: x['ok'] == true, mensaje: x['mensaje'] as String?),
    ];
    return cola.Envio(
      lista: (l) =>
          api.pedir('/asistencia/secciones/${l['seccion_id']}', metodo: 'PUT', cuerpo: {'fecha': l['fecha'], 'origen': 'offline', 'registros': l['registros']}),
      qr: (ls) async => resultados(await api.pedirMapa('/asistencias/lote', metodo: 'POST', cuerpo: {'lecturas': ls})),
      salidas: (ss) async => resultados(await api.pedirMapa('/porteria/salidas/lote', metodo: 'POST', cuerpo: {'salidas': ss})),
      movEventos: (es) async => resultados(await api.pedirMapa('/movilidad/eventos/lote', metodo: 'POST', cuerpo: {'eventos': es})),
      movPosiciones: (recorrido, ps) => api.pedir(
        '/movilidad/recorridos/$recorrido/posiciones',
        metodo: 'POST',
        cuerpo: {
          'posiciones': [for (final p in ps) Map.of(p)..remove('recorrido_id')],
        },
      ),
      movFin: (f) => api.pedir('/movilidad/recorridos/${f['recorrido_id']}/fin', metodo: 'POST', cuerpo: {'finalizado_at': f['finalizado_at']}),
      atenciones: (as) async => resultados(await api.pedirMapa('/salud/atenciones/lote', metodo: 'POST', cuerpo: {'atenciones': as})),
    );
  }

  /// [avisar] en false cuando solo se envía lo recién registrado con señal (no hay nada «guardado sin conexión»).
  Future<void> sincronizarAhora({bool avisar = true}) async {
    if (!state.enLinea || ref.read(credencialesProvider).token == null) return;
    state = state.copiar(sincronizando: true);
    try {
      final c = await cifrado();
      final r = await cola.sincronizar(_almacen, c, _envio);
      _reflejar(await cola.leerCola(_almacen, c));
      if (r.enviados > 0 && avisar) {
        final m = r.enviados == 1 ? 'Se envió 1 registro guardado sin conexión.' : 'Se enviaron ${r.enviados} registros guardados sin conexión.';
        state = state.copiar(mensaje: m);
        // El aviso se va solo: no debe quedar en todas las pantallas.
        _borrarMensaje?.cancel();
        _borrarMensaje = Timer(const Duration(seconds: 8), () {
          if (ref.mounted && state.mensaje == m) state = state.copiar(sinMensaje: true);
        });
      }
    } on Object {
      // Lo que no se envió sigue en la cola.
    } finally {
      state = state.copiar(sincronizando: false);
    }
  }

  Future<void> guardarLista(Json lote) async => _reflejar(await cola.encolarLista(_almacen, await cifrado(), lote));

  Future<void> guardarLectura(Json lectura) async => _reflejar(await cola.encolarLectura(_almacen, await cifrado(), lectura));

  /// Salidas, marcas de movilidad, posiciones, fin de recorrido y atenciones: se guardan y, con señal, se envían al instante.
  Future<void> guardarOperacion(String tipo, Json datos, {bool enviar = true}) async {
    final esperaban = state.pendientes > 0;
    _reflejar(await cola.encolar(_almacen, await cifrado(), tipo, datos));
    if (enviar && state.enLinea) await sincronizarAhora(avisar: esperaban);
  }

  Future<void> descartar(String id) async => _reflejar(await cola.descartar(_almacen, await cifrado(), id));

  Future<void> reintentar(String id) async {
    _reflejar(await cola.reintentar(_almacen, await cifrado(), id));
    await sincronizarAhora();
  }

  /// Datos sensibles que se guardan en el teléfono para trabajar sin señal (p. ej. la lista de portería).
  Future<void> guardarCifrado(String clave, Object? valor) async => _almacen.guardar(clave, await (await cifrado()).cifrar(jsonEncode(valor)));

  /// Pide una ruta y guarda la respuesta cifrada; sin señal devuelve la última guardada (o el error si no hay).
  Future<Object?> pedirConRespaldo(String ruta, String clave) async {
    try {
      final r = await _api.pedir(ruta);
      await guardarCifrado(clave, r);
      return r;
    } on ErrorApi catch (e) {
      if (e.estado != 0) rethrow;
      return await leerCifrado(clave) ?? (throw e);
    }
  }

  Future<Object?> leerCifrado(String clave) async {
    try {
      final crudo = await _almacen.leer(clave);
      return crudo == null || crudo.isEmpty ? null : jsonDecode(await (await cifrado()).descifrar(crudo));
    } on Object {
      return null;
    }
  }

  /// EDUN-216 · Al cerrar sesión se intenta enviar lo pendiente y se borra la base local cifrada (cola, lista de
  /// portería, rutas). Devuelve cuántos registros sin enviar se descartaron.
  Future<int> borrarDatosLocales() async {
    await sincronizarAhora();
    final restantes = cola.pendientes(await cola.leerCola(_almacen, await cifrado()));
    await cola.vaciar(_almacen);
    for (final k in [claveRutas, claveListaPorteria, claveRecorrido, claveMarcasRecorrido, claveSecciones, claveAlumnosSeccion]) {
      await _almacen.guardar(k, '');
    }
    _reflejar(const []);
    return restantes;
  }
}
