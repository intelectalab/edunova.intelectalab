import 'dart:math' as math;
import 'dart:ui';

import '../tema/tokens.dart';

// Imagen del colegio en la app: una sola app que toma el logo y el color del colegio activo.
// Sin color propio, el de la plataforma (el mismo azul de la web).

final _hex = RegExp(r'^#[0-9a-fA-F]{6}$');

/// Color del colegio si es un hexadecimal válido; si no, el de Edunova.
String colorDeMarca(String? color) => color != null && _hex.hasMatch(color) ? color.toLowerCase() : Tokens.hex['primario']!;

Color colorDesdeHex(String hex) => Color(int.parse('ff${colorDeMarca(hex).substring(1)}', radix: 16));

double _luminancia(String hex) {
  double canal(int i) {
    final v = int.parse(hex.substring(i, i + 2), radix: 16) / 255;
    return v <= 0.03928 ? v / 12.92 : math.pow((v + 0.055) / 1.055, 2.4).toDouble();
  }

  return 0.2126 * canal(1) + 0.7152 * canal(3) + 0.0722 * canal(5);
}

/// Texto blanco o casi negro según cuál contraste más sobre el color (WCAG).
String textoSobre(String color) {
  final l = _luminancia(colorDeMarca(color));
  final contrasteBlanco = 1.05 / (l + 0.05);
  final contrasteNegro = (l + 0.05) / (_luminancia('#111827') + 0.05);
  return contrasteBlanco >= contrasteNegro ? '#ffffff' : '#111827';
}

final _prefijo = RegExp(r'^(I\.?E\.?P?\.?|IEP|Colegio)\s+', caseSensitive: false);

String iniciales(String nombre) =>
    nombre.replaceFirst(_prefijo, '').split(RegExp(r'\s+')).where((p) => p.isNotEmpty).take(2).map((p) => p[0].toUpperCase()).join();
