import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:edunova_app/nucleo/api.dart';
import 'package:edunova_app/nucleo/cola.dart';
import 'package:edunova_app/nucleo/dispositivo.dart';
import 'package:edunova_app/nucleo/sesion.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;

// Servidor y teléfono falsos para las pruebas.

typedef Respuesta = (int, Object?);

/// Responde según «MÉTODO /ruta» y guarda cada petición.
class ServidorFalso implements HttpClientAdapter {
  ServidorFalso(this.rutas);

  final Map<String, Respuesta Function(RequestOptions)> rutas;
  final pedidos = <RequestOptions>[];
  bool sinRed = false;

  @override
  Future<ResponseBody> fetch(RequestOptions o, Stream<Uint8List>? cuerpo, Future<void>? cancelar) async {
    pedidos.add(o);
    if (sinRed) throw DioException.connectionError(requestOptions: o, reason: 'sin red');
    final ruta = '${o.method} ${o.uri.path.replaceFirst('/api/v1', '')}';
    final (estado, json) = rutas[ruta]?.call(o) ?? (404, {'message': 'No existe $ruta'});
    return ResponseBody.fromString(
      jsonEncode(json),
      estado,
      headers: {
        Headers.contentTypeHeader: [Headers.jsonContentType],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}

Cliente clienteFalso(ServidorFalso s, [Credenciales? c]) => Cliente('https://api.prueba/api/v1/', c ?? Credenciales(), dio: Dio()..httpClientAdapter = s);

class TelefonoFalso implements Dispositivo {
  String? token;
  int? colegio;
  bool biometria = false;
  bool conHuella = false;
  bool huellaAcepta = true;
  final preferencias = <String, String>{};

  @override
  Future<SesionGuardada> leerSesion() async => (token: token, colegio: colegio, biometria: biometria);

  @override
  Future<void> guardarSesion(String t, int? c) async {
    token = t;
    colegio = c;
  }

  @override
  Future<void> borrarSesion() async {
    token = null;
    colegio = null;
    biometria = false;
  }

  @override
  Future<bool> biometriaDisponible() async => conHuella;

  @override
  Future<void> activarBiometria(bool activa) async => biometria = activa;

  @override
  Future<bool> confirmarConBiometria() async => huellaAcepta;

  @override
  Future<String?> leerPreferencia(String clave) async => preferencias[clave];

  @override
  Future<void> guardarPreferencia(String clave, String valor) async => preferencias[clave] = valor;

  final secretos = <String, String>{};

  @override
  Future<String?> leerSecreto(String clave) async => secretos[clave];

  @override
  Future<void> guardarSecreto(String clave, String valor) async => secretos[clave] = valor;
}

Map<String, Object?> colegio({int id = 3, List<String> roles = const ['apoderado'], List<String>? modulos = const ['PAG', 'CAL', 'COM']}) => {
  'id': id,
  'nombre': id == 3 ? 'IEP Los Andes' : 'Colegio San Martín',
  'slug': 'c$id',
  'roles': roles,
  'modulos': modulos,
  'marca': {'color_primario': '#047857', 'tiene_logo': false},
};

Map<String, Object?> sesion({List<Map<String, Object?>>? colegios, Map<String, Object?>? activo, String dosPasos = 'no_requerido', String? token}) => {
  'usuario': {'id': 1, 'nombres': 'Ana', 'apellidos': 'Pérez', 'email': 'ana@familia.prueba'},
  'colegios': colegios ?? [colegio()],
  'colegio_activo': activo,
  'dos_pasos': dosPasos,
  'token': ?token,
};

/// El teléfono y el servidor falsos en lugar de los reales.
List<Override> falsos(TelefonoFalso tel, ServidorFalso srv, {Stream<bool> Function()? red}) {
  final cred = Credenciales();
  return [
    dispositivoProvider.overrideWithValue(tel),
    credencialesProvider.overrideWithValue(cred),
    clienteProvider.overrideWithValue(clienteFalso(srv, cred)),
    conexionProvider.overrideWith((ref) => red?.call() ?? Stream.value(!srv.sinRed)),
  ];
}

ProviderContainer contenedor(TelefonoFalso tel, ServidorFalso srv) => ProviderContainer(overrides: falsos(tel, srv));
