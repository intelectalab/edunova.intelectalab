import 'dart:convert';

/// Tamaño de letra y alto contraste elegidos en el perfil. Se guardan con la misma clave y el mismo
/// formato que la app de React Native.
class Accesibilidad {
  const Accesibilidad({this.escala = 1, this.contraste = false});

  static const escalas = [1.0, 1.25, 1.5];

  final double escala;
  final bool contraste;

  Accesibilidad copiar({double? escala, bool? contraste}) => Accesibilidad(escala: escala ?? this.escala, contraste: contraste ?? this.contraste);

  String aTexto() => jsonEncode({'escala': escala, 'contraste': contraste});

  /// Lee la preferencia guardada (si está dañada o no existe, vuelve a la inicial).
  static Accesibilidad leer(String? texto) {
    try {
      final v = jsonDecode(texto ?? '');
      if (v is! Map) return const Accesibilidad();
      final e = v['escala'];
      return Accesibilidad(escala: e is num && escalas.contains(e.toDouble()) ? e.toDouble() : 1, contraste: v['contraste'] == true);
    } on FormatException {
      return const Accesibilidad();
    }
  }

  @override
  bool operator ==(Object other) => other is Accesibilidad && other.escala == escala && other.contraste == contraste;

  @override
  int get hashCode => Object.hash(escala, contraste);
}
