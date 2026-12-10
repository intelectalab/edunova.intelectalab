import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../logica/accesibilidad.dart';
import '../logica/marca.dart';
import '../logica/navegacion.dart';
import '../nucleo/sesion.dart';
import 'tema.dart';
import 'tokens.dart';

// Colores de la pantalla según el colegio y el contraste elegido. El acento es el color del colegio;
// el resto, los colores de la plataforma (tokens.dart). En alto contraste: negro, blanco y amarillo.

class Paleta {
  const Paleta({
    required this.fondo,
    required this.tarjeta,
    required this.texto,
    required this.suave,
    required this.borde,
    required this.acento,
    required this.sobreAcento,
    required this.suaveAcento,
  });

  factory Paleta.de(Accesibilidad a, String colorHex) {
    if (a.contraste) {
      return const Paleta(
        fondo: Color(0xFF000000),
        tarjeta: Color(0xFF111111),
        texto: Color(0xFFFFFFFF),
        suave: Color(0xFFE5E7EB),
        borde: Color(0xFFFFFFFF),
        acento: Color(0xFFFFD400),
        sobreAcento: Color(0xFF000000),
        suaveAcento: Color(0xFF262626),
      );
    }
    final acento = colorDesdeHex(colorHex);
    return Paleta(
      fondo: Tokens.fondo,
      tarjeta: Tokens.tarjeta,
      texto: Tokens.texto,
      suave: Tokens.texto2,
      borde: Tokens.linea,
      acento: acento,
      sobreAcento: colorDesdeHex(textoSobre(colorHex)),
      suaveAcento: acento.withAlpha(0x14),
    );
  }

  final Color fondo;
  final Color tarjeta;
  final Color texto;
  final Color suave;
  final Color borde;
  final Color acento;
  final Color sobreAcento;
  final Color suaveAcento;
}

const tonos = <Tono, ({Color texto, Color fondo})>{
  Tono.bien: (texto: Tokens.limaTinta, fondo: Tokens.limaSuave),
  Tono.atencion: (texto: Tokens.ambar, fondo: Tokens.ambarSuave),
  Tono.mal: (texto: Tokens.rojo, fondo: Tokens.rojoSuave),
  Tono.neutro: (texto: Tokens.texto2, fondo: Tokens.suave),
};

class TemaApp {
  const TemaApp(this.acc, this.c);

  final Accesibilidad acc;
  final Paleta c;

  /// Texto con la familia que le toca y el color de la paleta. El tamaño lo escala MediaQuery (letra grande).
  TextStyle f(double base, {FontWeight peso = FontWeight.w400, Color? color}) => estilo(base, peso: peso, color: color ?? c.texto);
}

/// Color del colegio: el de la vista recién leída (cambios de la web sin volver a ingresar) o el de la sesión.
final colorColegioProvider = Provider<String>((ref) {
  final vista = ref.watch(vistaProvider).value;
  final sesion = ref.watch(sesionProvider.select((s) => s.colegio?.marca?.colorPrimario));
  return colorDeMarca(vista != null ? vista.colorPrimario : sesion);
});

final temaProvider = Provider<TemaApp>((ref) {
  final acc = ref.watch(accesibilidadProvider);
  return TemaApp(acc, Paleta.de(acc, ref.watch(colorColegioProvider)));
});
