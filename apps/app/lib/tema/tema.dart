import 'package:flutter/material.dart';

import 'tokens.dart';

/// Familias de letra de la app (las mismas de la web): Lexend para títulos y Source Sans 3 para textos.
/// Cada peso es un archivo propio (en Android una fuente propia no se engruesa sola).
abstract final class Fuentes {
  static const titulo = 'Lexend';
  static const texto = 'SourceSans3';
}

/// Familia según el tamaño y el peso: los títulos (negrita desde 17 o seminegrita desde 18) van en Lexend.
String familia(double tamano, FontWeight peso) {
  final negrita = peso.value >= FontWeight.w700.value;
  if (negrita && tamano >= 17) return Fuentes.titulo;
  if (peso == FontWeight.w600 && tamano >= 18) return Fuentes.titulo;
  return Fuentes.texto;
}

/// Estilo de texto con la familia que le toca.
TextStyle estilo(double tamano, {FontWeight peso = FontWeight.w400, Color? color}) =>
    TextStyle(fontFamily: familia(tamano, peso), fontSize: tamano, fontWeight: peso, color: color ?? Tokens.texto);

/// Tema de la app con el color del colegio como acento (el de la plataforma mientras no haya uno).
ThemeData temaEdunova({Color acento = Tokens.primario}) {
  final esquema = ColorScheme.fromSeed(seedColor: acento, primary: acento, surface: Tokens.tarjeta, error: Tokens.rojo);
  return ThemeData(
    useMaterial3: true,
    colorScheme: esquema,
    scaffoldBackgroundColor: Tokens.fondo,
    fontFamily: Fuentes.texto,
    textTheme: TextTheme(
      headlineSmall: estilo(22, peso: FontWeight.w700),
      titleLarge: estilo(18, peso: FontWeight.w700),
      titleMedium: estilo(16, peso: FontWeight.w600),
      bodyLarge: estilo(16),
      bodyMedium: estilo(15),
      bodySmall: estilo(13, color: Tokens.texto2),
      labelLarge: estilo(16, peso: FontWeight.w700),
    ),
    cardTheme: const CardThemeData(
      color: Tokens.tarjeta,
      elevation: 0,
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.all(Radius.circular(18)),
        side: BorderSide(color: Tokens.linea),
      ),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: acento,
        minimumSize: const Size.fromHeight(50),
        shape: const RoundedRectangleBorder(borderRadius: BorderRadius.all(Radius.circular(12))),
        textStyle: estilo(16, peso: FontWeight.w700),
      ),
    ),
  );
}
