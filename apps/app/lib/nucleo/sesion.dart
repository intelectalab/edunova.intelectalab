import 'dart:async';
import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../config.dart';
import '../logica/accesibilidad.dart';
import '../logica/json.dart';
import '../logica/navegacion.dart';
import '../logica/vista.dart';
import 'api.dart';
import 'cola.dart';
import 'dispositivo.dart';

// Estado de la app: sesión, biometría, preferencias del teléfono y vista del colegio.
// Una sola app para todos los colegios: ingreso por DNI o correo, segundo factor cuando el rol lo exige,
// elección de colegio y biometría opcional para volver a entrar. El token vive solo en el llavero seguro.

final dispositivoProvider = Provider<Dispositivo>((ref) => DispositivoReal());
final credencialesProvider = Provider<Credenciales>((ref) => Credenciales());
final clienteProvider = Provider<Cliente>((ref) => Cliente(apiUrl, ref.watch(credencialesProvider)));

enum Fase { cargando, ingreso, dosPasos, configurarDosPasos, sinColegio, elegirColegio, inicio }

class EstadoApp {
  const EstadoApp({
    this.fase = Fase.cargando,
    this.sesion,
    this.biometriaDisponible = false,
    this.biometriaActiva = false,
    this.refresco = 0,
    this.huellaPendiente = false,
  });

  final Fase fase;
  final EstadoSesion? sesion;
  final bool biometriaDisponible;
  final bool biometriaActiva;

  /// Sube cada vez que la app vuelve al frente: las pantallas vuelven a pedir sus datos.
  final int refresco;

  /// Hay una sesión guardada que espera la huella (la persona canceló al abrir): el ingreso ofrece reintentar.
  final bool huellaPendiente;

  Colegio? get colegio => sesion?.colegioActivo;

  EstadoApp copiar({
    Fase? fase,
    EstadoSesion? sesion,
    bool? biometriaDisponible,
    bool? biometriaActiva,
    int? refresco,
    bool? huellaPendiente,
    bool sinSesion = false,
  }) => EstadoApp(
    fase: fase ?? this.fase,
    sesion: sinSesion ? null : sesion ?? this.sesion,
    biometriaDisponible: biometriaDisponible ?? this.biometriaDisponible,
    biometriaActiva: biometriaActiva ?? this.biometriaActiva,
    refresco: refresco ?? this.refresco,
    huellaPendiente: huellaPendiente ?? this.huellaPendiente,
  );
}

const _faseDe = {
  Paso.dosPasos: Fase.dosPasos,
  Paso.configurarDosPasos: Fase.configurarDosPasos,
  Paso.sinColegio: Fase.sinColegio,
  Paso.elegirColegio: Fase.elegirColegio,
  Paso.inicio: Fase.inicio,
};

final sesionProvider = NotifierProvider<SesionNotifier, EstadoApp>(SesionNotifier.new);

class SesionNotifier extends Notifier<EstadoApp> {
  Dispositivo get _disp => ref.read(dispositivoProvider);
  Cliente get _api => ref.read(clienteProvider);
  Credenciales get _cred => ref.read(credencialesProvider);

  /// Termina cuando la app decidió la primera pantalla (las pruebas lo esperan).
  Future<void> listo = Future.value();

  @override
  EstadoApp build() {
    listo = Future(_iniciar);
    return const EstadoApp();
  }

  // Al abrir: si hay sesión guardada, pedir biometría (si la activó) y retomar.
  Future<void> _iniciar() async {
    final guardada = await _disp.leerSesion();
    final disponible = await _disp.biometriaDisponible();
    state = state.copiar(biometriaDisponible: disponible, biometriaActiva: guardada.biometria && disponible);
    if (guardada.token == null) {
      state = state.copiar(fase: Fase.ingreso);
      return;
    }
    if (state.biometriaActiva && !await _disp.confirmarConBiometria()) {
      state = state.copiar(fase: Fase.ingreso, huellaPendiente: true);
      return;
    }
    await _retomar(guardada.token!, guardada.colegio);
  }

  /// Desde el ingreso, después de cancelar la huella al abrir: la vuelve a pedir y retoma la sesión guardada.
  Future<void> entrarConHuella() async {
    final guardada = await _disp.leerSesion();
    if (guardada.token == null) {
      state = state.copiar(huellaPendiente: false);
      return;
    }
    if (!await _disp.confirmarConBiometria()) return;
    await _retomar(guardada.token!, guardada.colegio);
  }

  Future<void> _retomar(String token, int? colegio) async {
    state = state.copiar(huellaPendiente: false);
    _cred
      ..token = token
      ..colegio = colegio;
    try {
      await _aplicar(_recordar(await _api.pedirMapa('/auth/yo')));
    } on ErrorApi catch (e) {
      if (e.estado == 401) {
        await _disp.borrarSesion();
        await _disp.guardarSecreto(claveUltimaSesion, '');
        _cred.token = null;
      }
      // Sin señal se entra con la última sesión (la operación y la asistencia trabajan sin conexión).
      final ultima = e.estado == 0 ? await _ultimaSesion() : null;
      if (ultima != null) return _aplicar(ultima);
      state = state.copiar(fase: Fase.ingreso);
    }
  }

  /// Guarda en el llavero la última sesión leída del servidor, para poder abrir la app sin señal.
  EstadoSesion _recordar(Json j) {
    unawaited(_disp.guardarSecreto(claveUltimaSesion, jsonEncode(j)).then<void>((_) {}, onError: (Object _) {}));
    return EstadoSesion.desde(j);
  }

  Future<EstadoSesion?> _ultimaSesion() async {
    try {
      final t = await _disp.leerSecreto(claveUltimaSesion);
      if (t == null || t.isEmpty) return null;
      final e = EstadoSesion.desde(mapa(jsonDecode(t)));
      return e.colegioActivo == null ? null : e;
    } on Object {
      return null;
    }
  }

  Future<void> _aplicar(EstadoSesion e) async {
    _cred.colegio = e.colegioActivo?.id;
    final token = _cred.token;
    if (token != null) await _disp.guardarSesion(token, _cred.colegio);
    state = state.copiar(sesion: e, fase: _faseDe[siguientePaso(e)], huellaPendiente: false);
  }

  Future<void> ingresar(String usuario, String clave) async {
    final r = await _api.pedirMapa('/auth/ingresar', metodo: 'POST', cuerpo: {'usuario': usuario, 'password': clave, 'dispositivo': 'app'});
    _cred
      ..token = r['token'] as String?
      ..colegio = null;
    await _aplicar(_recordar(r));
  }

  /// Pide al servidor el enlace para crear una contraseña nueva; devuelve el mensaje que hay que mostrar.
  Future<String> recuperar(String usuario) async {
    final r = await _api.pedirMapa('/auth/recuperar', metodo: 'POST', cuerpo: {'usuario': usuario});
    return r['message'] as String? ?? 'Revisa tu correo.';
  }

  Future<void> verificarDosPasos(String codigo) async {
    await _api.pedir('/auth/dos-pasos/verificar', metodo: 'POST', cuerpo: {'codigo': codigo});
    await _aplicar(_recordar(await _api.pedirMapa('/auth/yo')));
  }

  Future<void> elegirColegio(int id) async => _aplicar(_recordar(await _api.pedirMapa('/auth/colegio', metodo: 'POST', cuerpo: {'institucion_id': id})));

  void cambiarColegio() => state = state.copiar(fase: Fase.elegirColegio);

  Future<void> salir() async {
    // EDUN-216 · Se envía lo pendiente y se borra la base local cifrada (cola, lista de portería, rutas).
    await ref.read(colaProvider.notifier).borrarDatosLocales().then<void>((_) {}, onError: (Object _) {});
    await _api.pedir('/auth/salir', metodo: 'POST').then<void>((_) {}, onError: (Object _) {});
    await _disp.borrarSesion();
    await _disp.guardarSecreto(claveUltimaSesion, '');
    _cred
      ..token = null
      ..colegio = null;
    state = state.copiar(fase: Fase.ingreso, biometriaActiva: false, sinSesion: true);
  }

  /// Lo que el colegio cambie en la web (color, logo, módulos, roles, vista de la app) llega al volver al frente.
  Future<void> refrescar() async {
    if (_cred.token == null || state.fase != Fase.inicio) return;
    try {
      final e = _recordar(await _api.pedirMapa('/auth/yo'));
      if (e.colegioActivo != null) state = state.copiar(sesion: e);
    } on ErrorApi catch (err) {
      if (err.estado == 401) return salir();
    }
    state = state.copiar(refresco: state.refresco + 1);
  }

  /// Devuelve false si la persona no confirmó con su huella o rostro.
  Future<bool> cambiarBiometria(bool activa) async {
    if (activa && !await _disp.confirmarConBiometria()) return false;
    await _disp.activarBiometria(activa);
    state = state.copiar(biometriaActiva: activa);
    return true;
  }
}

// ── Preferencias del teléfono (no secretas).

/// Misma clave que la app de React Native y que el aula: se conserva lo que el alumno ya eligió.
const claveAccesibilidad = 'edunova.aula.accesibilidad';

/// Última sesión leída del servidor (en el llavero seguro), para abrir la app sin señal.
const claveUltimaSesion = 'edunova.sesion.ultima';
const claveGrupo = 'edunova.app.grupo';

final accesibilidadProvider = NotifierProvider<AccesibilidadNotifier, Accesibilidad>(AccesibilidadNotifier.new);

class AccesibilidadNotifier extends Notifier<Accesibilidad> {
  var _cambiada = false;

  @override
  Accesibilidad build() {
    unawaited(
      ref.read(dispositivoProvider).leerPreferencia(claveAccesibilidad).then((t) {
        if (!_cambiada) state = Accesibilidad.leer(t);
      }),
    );
    return const Accesibilidad();
  }

  void cambiar(Accesibilidad a) {
    _cambiada = true;
    state = a;
    unawaited(ref.read(dispositivoProvider).guardarPreferencia(claveAccesibilidad, a.aTexto()));
  }
}

/// Modo elegido por quien tiene varios roles: null mientras se lee, '' si nunca eligió.
final grupoGuardadoProvider = NotifierProvider<GrupoGuardadoNotifier, String?>(GrupoGuardadoNotifier.new);

class GrupoGuardadoNotifier extends Notifier<String?> {
  @override
  String? build() {
    unawaited(
      ref.read(dispositivoProvider).leerPreferencia(claveGrupo).then((g) {
        state ??= g ?? '';
      }),
    );
    return null;
  }

  void elegir(Grupo g) {
    state = g.name;
    unawaited(ref.read(dispositivoProvider).guardarPreferencia(claveGrupo, g.name));
  }
}

/// Grupo con el que se usa la app ahora (null mientras se lee la preferencia).
final grupoProvider = Provider<Grupo?>((ref) {
  final guardado = ref.watch(grupoGuardadoProvider);
  final roles = ref.watch(sesionProvider.select((s) => s.colegio?.roles));
  if (guardado == null || roles == null) return null;
  return grupoInicial(roles, guardado);
});

/// Vista elegida por el colegio en la web: al entrar, al cambiar de colegio y al volver al frente.
final vistaProvider = FutureProvider<VistaApp?>((ref) async {
  final colegio = ref.watch(sesionProvider.select((s) => s.fase == Fase.inicio ? s.colegio?.id : null));
  ref.watch(sesionProvider.select((s) => s.refresco));
  if (colegio == null) return null;
  try {
    return VistaApp.desde(await ref.read(clienteProvider).pedirMapa('/app/vista'));
  } on ErrorApi {
    return null;
  }
});
