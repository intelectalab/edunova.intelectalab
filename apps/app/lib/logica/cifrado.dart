// EDUN-197 · Cifrado de lo que la app guarda en el teléfono (la cola sin conexión, la lista de portería y las
// rutas de movilidad): XChaCha20-Poly1305, con el mismo formato que la app de React Native («x1:» + nonce y texto
// cifrado en hexadecimal). La clave vive en el llavero seguro del sistema, nunca junto a los datos.

import 'dart:convert';

import 'package:cryptography/cryptography.dart';

abstract class Cifrado {
  Future<String> cifrar(String texto);
  Future<String> descifrar(String texto);
}

const _prefijo = 'x1:';

String aHex(List<int> b) => b.map((x) => x.toRadixString(16).padLeft(2, '0')).join();

List<int> deHex(String h) => [for (var i = 0; i + 1 < h.length; i += 2) int.parse(h.substring(i, i + 2), radix: 16)];

class CifradoXChaCha implements Cifrado {
  CifradoXChaCha(List<int> clave, this._aleatorio) : _clave = SecretKey(clave) {
    if (clave.length != 32) throw ArgumentError('La clave debe tener 32 bytes.');
  }

  final SecretKey _clave;
  final List<int> Function(int n) _aleatorio;
  static final _algoritmo = Xchacha20.poly1305Aead();

  @override
  Future<String> cifrar(String texto) async {
    final nonce = _aleatorio(24);
    final caja = await _algoritmo.encrypt(utf8.encode(texto), secretKey: _clave, nonce: nonce);
    return '$_prefijo${aHex(nonce)}${aHex(caja.cipherText)}${aHex(caja.mac.bytes)}';
  }

  @override
  Future<String> descifrar(String texto) async {
    if (!texto.startsWith(_prefijo)) throw const FormatException('Formato desconocido.');
    final crudo = deHex(texto.substring(_prefijo.length));
    if (crudo.length < 24 + 16) throw const FormatException('Texto cifrado incompleto.');
    final caja = SecretBox(crudo.sublist(24, crudo.length - 16), nonce: crudo.sublist(0, 24), mac: Mac(crudo.sublist(crudo.length - 16)));
    return utf8.decode(await _algoritmo.decrypt(caja, secretKey: _clave));
  }
}

/// SHA-256 en hexadecimal (el DNI del carné se compara por su hash: el teléfono no guarda los DNI).
Future<String> sha256Hex(String texto) async => aHex((await Sha256().hash(utf8.encode(texto))).bytes);
