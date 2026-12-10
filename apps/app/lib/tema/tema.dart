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
/// En alto contraste se pasan el fondo, la tarjeta, el texto y el borde de la paleta.
ThemeData temaEdunova({
  Color acento = Tokens.primario,
  Color sobreAcento = const Color(0xFFFFFFFF),
  Color fondo = Tokens.fondo,
  Color tarjeta = Tokens.tarjeta,
  Color texto = Tokens.texto,
  Color borde = Tokens.linea,
  bool oscuro = false,
}) {
  final esquema = ColorScheme.fromSeed(
    seedColor: acento,
    brightness: oscuro ? Brightness.dark : Brightness.light,
    primary: acento,
    onPrimary: sobreAcento,
    surface: tarjeta,
    onSurface: texto,
    error: Tokens.rojo,
  );
  return ThemeData(
    useMaterial3: true,
    colorScheme: esquema,
    scaffoldBackgroundColor: fondo,
    fontFamily: Fuentes.texto,
    textTheme: TextTheme(
      headlineSmall: estilo(22, peso: FontWeight.w700, color: texto),
      titleLarge: estilo(18, peso: FontWeight.w700, color: texto),
      titleMedium: estilo(16, peso: FontWeight.w600, color: texto),
      bodyLarge: estilo(16, color: texto),
      bodyMedium: estilo(15, color: texto),
      bodySmall: estilo(13, color: oscuro ? texto : Tokens.texto2),
      labelLarge: estilo(16, peso: FontWeight.w700),
    ),
    cardTheme: CardThemeData(
      color: tarjeta,
      elevation: 0,
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(
        borderRadius: const BorderRadius.all(Radius.circular(18)),
        side: BorderSide(color: borde),
      ),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: tarjeta,
      labelStyle: estilo(15, color: texto),
      border: OutlineInputBorder(
        borderRadius: const BorderRadius.all(Radius.circular(10)),
        borderSide: BorderSide(color: borde),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: const BorderRadius.all(Radius.circular(10)),
        borderSide: BorderSide(color: oscuro ? borde : Tokens.linea2),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: const BorderRadius.all(Radius.circular(10)),
        borderSide: BorderSide(color: acento, width: 2),
      ),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: acento,
        foregroundColor: sobreAcento,
        minimumSize: const Size.fromHeight(50),
        shape: const RoundedRectangleBorder(borderRadius: BorderRadius.all(Radius.circular(12))),
        textStyle: estilo(16, peso: FontWeight.w700),
      ),
    ),
  );
}
