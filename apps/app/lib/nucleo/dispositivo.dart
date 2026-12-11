import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:local_auth/local_auth.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Sesión guardada en el teléfono.
typedef SesionGuardada = ({String? token, int? colegio, bool biometria});

/// Lo que la app necesita del teléfono. Las pruebas usan una versión en memoria.
abstract class Dispositivo {
  Future<SesionGuardada> leerSesion();
  Future<void> guardarSesion(String token, int? colegio);
  Future<void> borrarSesion();

  Future<bool> biometriaDisponible();
  Future<void> activarBiometria(bool activa);
  Future<bool> confirmarConBiometria();

  /// Preferencias que no son secretas (tamaño de letra, modo de la app).
  Future<String?> leerPreferencia(String clave);
  Future<void> guardarPreferencia(String clave, String valor);

  /// Secretos de la app que no son la sesión (la clave que cifra la cola sin conexión), en el llavero seguro.
  Future<String?> leerSecreto(String clave);
  Future<void> guardarSecreto(String clave, String valor);
}

/// Token en el llavero seguro (Keystore en Android, Keychain en iOS), nunca en las preferencias.
class DispositivoReal implements Dispositivo {
  static const _claves = (token: 'edunova.token', colegio: 'edunova.colegio', biometria: 'edunova.biometria');

  final _seguro = const FlutterSecureStorage(iOptions: IOSOptions(accessibility: KeychainAccessibility.unlocked_this_device));
  final _auth = LocalAuthentication();

  @override
  Future<SesionGuardada> leerSesion() async {
    try {
      final token = await _seguro.read(key: _claves.token);
      final colegio = await _seguro.read(key: _claves.colegio);
      final biometria = await _seguro.read(key: _claves.biometria);
      return (token: token, colegio: int.tryParse(colegio ?? ''), biometria: biometria == '1');
    } on PlatformException {
      // Llavero dañado (por ejemplo tras restaurar una copia): se empieza de cero.
      await borrarSesion();
      return (token: null, colegio: null, biometria: false);
    }
  }

  @override
  Future<void> guardarSesion(String token, int? colegio) async {
    await _seguro.write(key: _claves.token, value: token);
    if (colegio != null) {
      await _seguro.write(key: _claves.colegio, value: '$colegio');
    } else {
      await _seguro.delete(key: _claves.colegio);
    }
  }

  @override
  Future<void> borrarSesion() async {
    for (final k in [_claves.token, _claves.colegio, _claves.biometria]) {
      await _seguro.delete(key: k);
    }
  }

  @override
  Future<String?> leerSecreto(String clave) async {
    try {
      return await _seguro.read(key: clave);
    } on PlatformException {
      return null;
    }
  }

  @override
  Future<void> guardarSecreto(String clave, String valor) => _seguro.write(key: clave, value: valor);

  @override
  Future<bool> biometriaDisponible() async {
    try {
      return await _auth.isDeviceSupported() && (await _auth.getAvailableBiometrics()).isNotEmpty;
    } on PlatformException {
      return false;
    }
  }

  @override
  Future<void> activarBiometria(bool activa) => activa ? _seguro.write(key: _claves.biometria, value: '1') : _seguro.delete(key: _claves.biometria);

  @override
  Future<bool> confirmarConBiometria() async {
    try {
      return await _auth.authenticate(localizedReason: 'Entrar a Edunova');
    } on Exception {
      return false;
    }
  }

  @override
  Future<String?> leerPreferencia(String clave) async => (await SharedPreferences.getInstance()).getString(clave);

  @override
  Future<void> guardarPreferencia(String clave, String valor) async => (await SharedPreferences.getInstance()).setString(clave, valor);
}
