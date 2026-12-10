import 'dart:convert';
import 'dart:io';

import 'package:edunova_app/tema/tema.dart';
import 'package:edunova_app/tema/tokens.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('los colores son los mismos de packages/tokens (la web)', () {
    final json = jsonDecode(File('../../packages/tokens/tokens.json').readAsStringSync()) as Map<String, dynamic>;
    final colores = (json['color'] as Map<String, dynamic>).cast<String, String>();
    expect(Tokens.hex, colores, reason: 'Corre: dart run tool/generar_tokens.dart');
    expect(Tokens.primario, const Color(0xFF3A6F9F));
    expect((json['fuente'] as Map)['titulos'], contains('Lexend'));
    expect((json['fuente'] as Map)['texto'], contains('Source Sans 3'));
  });

  test('Lexend para títulos y Source Sans 3 para textos según tamaño y peso', () {
    expect(familia(20, FontWeight.w700), Fuentes.titulo);
    expect(familia(14, FontWeight.w700), Fuentes.texto);
    expect(familia(18, FontWeight.w600), Fuentes.titulo);
    expect(familia(16, FontWeight.w600), Fuentes.texto);
    expect(familia(22, FontWeight.w400), Fuentes.texto);
  });
}
