// Genera lib/tema/tokens.dart desde packages/tokens/tokens.json (los colores de la web), para que la app
// y la plataforma no se desalineen. Uso, desde apps/app: dart run tool/generar_tokens.dart
// La prueba test/tokens_test.dart falla si el archivo generado no coincide con el JSON.
import 'dart:convert';
import 'dart:io';

void main() {
  final json = jsonDecode(File('../../packages/tokens/tokens.json').readAsStringSync()) as Map<String, dynamic>;
  final colores = (json['color'] as Map<String, dynamic>).cast<String, String>();
  final b = StringBuffer()
    ..writeln('// GENERADO por tool/generar_tokens.dart desde packages/tokens/tokens.json. No editar a mano.')
    ..writeln("import 'dart:ui';")
    ..writeln()
    ..writeln('/// Colores de la plataforma (los mismos de la web).')
    ..writeln('abstract final class Tokens {');
  for (final e in colores.entries) {
    b.writeln('  static const ${e.key} = Color(0xFF${e.value.substring(1).toUpperCase()});');
  }
  b
    ..writeln()
    ..writeln('  /// Los valores tal como están en el JSON (para la prueba de alineación).')
    ..writeln('  static const hex = <String, String>{');
  for (final e in colores.entries) {
    b.writeln("    '${e.key}': '${e.value}',");
  }
  b
    ..writeln('  };')
    ..writeln('}');
  File('lib/tema/tokens.dart').writeAsStringSync(b.toString());
  stdout.writeln('lib/tema/tokens.dart: ${colores.length} colores');
}
