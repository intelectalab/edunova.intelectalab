import 'package:dio/dio.dart';

import '../logica/json.dart';

// Cliente de la API de Edunova: token, colegio activo y errores de Laravel convertidos en mensajes legibles.

class Marca {
  const Marca({this.colorPrimario, this.tieneLogo = false});

  factory Marca.desde(Json j) => Marca(colorPrimario: j['color_primario'] as String?, tieneLogo: j['tiene_logo'] == true);

  final String? colorPrimario;
  final bool tieneLogo;
}

class Colegio {
  const Colegio({
    required this.id,
    required this.nombre,
    this.slug = '',
    this.roles = const [],
    this.permisos = const [],
    this.modulos,
    this.marca,
    this.estado,
  });

  factory Colegio.desde(Json j) => Colegio(
    id: (j['id'] as num).toInt(),
    nombre: j['nombre'] as String? ?? '',
    slug: j['slug'] as String? ?? '',
    roles: textos(j['roles']),
    permisos: textos(j['permisos']),
    modulos: textosONulo(j['modulos']),
    marca: j['marca'] == null ? null : Marca.desde(mapa(j['marca'])),
    estado: j['estado'] as String?,
  );

  final int id;
  final String nombre;
  final String slug;
  final List<String> roles;
  final List<String> permisos;

  /// Módulos encendidos del colegio (null si la API no los mandó: se asumen todos).
  final List<String>? modulos;
  final Marca? marca;

  /// «suspendido» cuando el colegio tiene el acceso pausado.
  final String? estado;
}

class Usuario {
  const Usuario({required this.id, required this.nombres, required this.apellidos, this.email});

  factory Usuario.desde(Json j) =>
      Usuario(id: (j['id'] as num).toInt(), nombres: j['nombres'] as String? ?? '', apellidos: j['apellidos'] as String? ?? '', email: j['email'] as String?);

  final int id;
  final String nombres;
  final String apellidos;
  final String? email;

  String get nombreCompleto => '$nombres $apellidos'.trim();
}

/// Lo que devuelven /auth/ingresar, /auth/yo y /auth/colegio.
class EstadoSesion {
  const EstadoSesion({required this.usuario, this.colegios = const [], this.colegioActivo, this.dosPasos = 'no_requerido'});

  factory EstadoSesion.desde(Json j) => EstadoSesion(
    usuario: Usuario.desde(mapa(j['usuario'])),
    colegios: lista(j['colegios']).map(Colegio.desde).toList(),
    colegioActivo: j['colegio_activo'] == null ? null : Colegio.desde(mapa(j['colegio_activo'])),
    dosPasos: j['dos_pasos'] as String? ?? 'no_requerido',
  );

  final Usuario usuario;
  final List<Colegio> colegios;
  final Colegio? colegioActivo;

  /// ok, no_requerido, verificar o configurar.
  final String dosPasos;
}

enum Paso { dosPasos, configurarDosPasos, sinColegio, elegirColegio, inicio }

/// Qué pantalla toca después de ingresar o al volver a abrir la app.
Paso siguientePaso(EstadoSesion e) {
  if (e.dosPasos == 'verificar') return Paso.dosPasos;
  if (e.dosPasos == 'configurar') return Paso.configurarDosPasos;
  if (e.colegios.isEmpty) return Paso.sinColegio;
  if (e.colegioActivo == null) return Paso.elegirColegio;
  return Paso.inicio;
}

class ErrorApi implements Exception {
  const ErrorApi(this.mensaje, this.estado, [this.errores = const {}]);

  final String mensaje;

  /// Código HTTP; 0 si no hubo conexión.
  final int estado;
  final Map<String, List<String>> errores;

  @override
  String toString() => mensaje;
}

/// Primer mensaje legible de una respuesta de error de Laravel.
String mensajeDe(int estado, Object? json) {
  final j = mapa(json);
  final errores = mapa(j['errors']);
  final primero = errores.values.map(textos).where((l) => l.isNotEmpty).firstOrNull?.first;
  if (primero != null) return primero;
  final mensaje = j['message'] is String && (j['message'] as String).isNotEmpty ? j['message'] as String : null;
  if (estado == 401) return 'Tu sesión terminó. Vuelve a ingresar.';
  if (estado == 403) return mensaje ?? 'No tienes permiso para esto.';
  if (estado == 429) return 'Demasiados intentos. Espera un minuto.';
  if (estado >= 500) return 'Edunova no responde en este momento. Intenta de nuevo.';
  return mensaje ?? 'No se pudo completar la acción.';
}

/// Token y colegio con los que se firman las peticiones (los cambia la sesión).
class Credenciales {
  String? token;
  int? colegio;
}

class Cliente {
  Cliente(String base, this.credenciales, {Dio? dio}) : base = base.replaceFirst(RegExp(r'/+$'), ''), _dio = dio ?? Dio() {
    _dio.options
      ..connectTimeout = const Duration(seconds: 15)
      ..receiveTimeout = const Duration(seconds: 30)
      // Los errores se leen aquí mismo para dar mensajes de Laravel, no como excepciones de dio.
      ..validateStatus = (_) => true;
  }

  final String base;
  final Credenciales credenciales;
  final Dio _dio;

  /// Cabeceras de cada petición (también las usan las imágenes protegidas: logo, fotos).
  Map<String, String> cabeceras() => {
    'Accept': 'application/json',
    if (credenciales.token != null) 'Authorization': 'Bearer ${credenciales.token}',
    if (credenciales.colegio != null) 'X-Institucion': '${credenciales.colegio}',
  };

  Future<Object?> pedir(String ruta, {String metodo = 'GET', Object? cuerpo}) async {
    final Response<Object?> r;
    try {
      r = await _dio.request<Object?>(
        '$base$ruta',
        data: cuerpo,
        options: Options(method: metodo, headers: cabeceras(), contentType: cuerpo is FormData ? null : Headers.jsonContentType),
      );
    } on DioException {
      throw const ErrorApi('Sin conexión con Edunova. Revisa tu internet.', 0);
    }
    final estado = r.statusCode ?? 0;
    if (estado < 200 || estado >= 300) {
      final errores = mapa(mapa(r.data)['errors']).map((k, v) => MapEntry(k, textos(v)));
      throw ErrorApi(mensajeDe(estado, r.data), estado, errores);
    }
    return r.data;
  }

  /// Lo mismo que [pedir], para respuestas que son un objeto JSON.
  Future<Json> pedirMapa(String ruta, {String metodo = 'GET', Object? cuerpo}) async => mapa(await pedir(ruta, metodo: metodo, cuerpo: cuerpo));
}
