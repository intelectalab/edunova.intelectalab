import 'package:edunova_app/main.dart';
import 'package:edunova_app/nucleo/sesion.dart';
import 'package:edunova_app/pantallas/operacion.dart' show PanelRecorrido, maxAsientos;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'alumno_docente_test.dart' show alumno, docente;
import 'apoyo.dart';
import 'familia_pantallas_test.dart' show servidor;
import 'oficina_test.dart' show resumen;
import 'operacion_test.dart' as operacion;

// Letra muy grande y alto contraste en un teléfono angosto: ninguna pantalla de inicio se desborda ni se rompe
// (las filas apretadas pasan a columnas). Una falla de diseño aquí congela la pantalla en el teléfono.

Future<void> recorrer(WidgetTester t, ServidorFalso srv, {List<String> pestanas = const [], String? funcion}) async {
  t.view
    ..physicalSize = const Size(1080, 2340)
    ..devicePixelRatio = 3;
  addTearDown(t.view.reset);
  final tel = TelefonoFalso()..token = 'T1';
  tel.preferencias[claveAccesibilidad] = '{"escala":1.5,"contraste":true}';
  await t.pumpWidget(ProviderScope(overrides: falsos(tel, srv), child: const EdunovaApp()));
  Future<void> esperar() async {
    for (var i = 0; i < 4; i++) {
      await t.pump(const Duration(milliseconds: 500));
    }
    await t.pumpAndSettle();
  }

  Future<void> bajar() async {
    for (var i = 0; i < 6; i++) {
      await t.drag(find.byType(Scrollable).first, const Offset(0, -600));
      await t.pumpAndSettle();
    }
  }

  await esperar();
  await bajar();
  if (funcion != null) {
    await t.drag(find.byType(Scrollable).first, const Offset(0, 3000));
    await t.pumpAndSettle();
    await t.tap(find.text(funcion));
    await esperar();
    await bajar();
  }
  for (final p in pestanas) {
    await t.tap(find.descendant(of: find.byType(NavigationBar), matching: find.text(p)));
    await esperar();
    await bajar();
  }
}

void main() {
  probarPanel();
  testWidgets('familia: inicio, pagos y académico', (t) => recorrer(t, servidor(), pestanas: ['Pagos', 'Académico']));
  testWidgets('alumno: inicio', (t) => recorrer(t, alumno()));
  testWidgets('docente: inicio y conducta', (t) => recorrer(t, docente(), pestanas: ['Conducta']));
  testWidgets(
    'oficina: inicio',
    (t) => recorrer(
      t,
      ServidorFalso({
        'GET /auth/yo': (_) => (
          200,
          sesion(
            activo: colegio(roles: ['director'], modulos: ['CAL', 'PAG', 'POR', 'DOC']),
          ),
        ),
        'GET /app/vista': (_) => (
          200,
          {
            'marca': {'nombre': 'IEP Los Andes'},
            'tarjetas': <String>[],
            'version': 1,
          },
        ),
        'GET /app/oficina': (_) => (200, resumen()),
      }),
    ),
  );
  testWidgets('operación: inicio y portería', (t) => recorrer(t, operacion.servidor(['porteria'], ['CAL', 'POR']), funcion: 'Recojo y salidas'));
}

// El panel del recorrido en curso del inicio de operación: con letra muy grande, alto contraste y una ruta larga
// no se desborda, y cuenta bien las marcas (también en la vuelta).
void probarPanel() {
  for (final (sentido, total, cuenta) in [
    ('ida', 12, '2 subieron, 1 no subió, 9 por marcar'),
    ('vuelta', 12, '2 bajaron, 1 no subió, 9 por marcar'),
    // Ruta grande: en vez de 35 asientos, la barra de avance por tramos.
    ('ida', 35, '2 subieron, 1 no subió, 32 por marcar'),
  ]) {
    testWidgets('operación: panel del recorrido en curso ($sentido, $total alumnos)', (t) async {
      t.view
        ..physicalSize = const Size(1080, 2340)
        ..devicePixelRatio = 3;
      addTearDown(t.view.reset);
      final tel = TelefonoFalso()..token = 'T1';
      tel.preferencias[claveAccesibilidad] = '{"escala":1.5,"contraste":true}';
      final ruta = {
        'nombre': 'Ruta de prueba Miraflores con un nombre largo',
        'alumnos': [
          for (var i = 1; i <= total; i++) {'asignacion_id': i, 'nombres': 'Alumno $i'},
        ],
      };
      final marca = sentido == 'ida' ? 'subio' : 'bajo';
      await t.pumpWidget(
        ProviderScope(
          overrides: falsos(tel, operacion.servidor(['conductor'], ['MOV'])),
          child: MaterialApp(
            home: Scaffold(
              body: MediaQuery(
                data: const MediaQueryData(textScaler: TextScaler.linear(2)),
                child: ListView(
                  children: [
                    PanelRecorrido(
                      activo: (recorrido: 5, ruta: 3, sentido: sentido),
                      ruta: ruta,
                      marcas: {'1': marca, '2': marca, '3': 'no_subio'},
                      alAbrir: () {},
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
      await t.pump(const Duration(milliseconds: 300));
      expect(find.text(cuenta), findsOneWidget);
      expect(find.byType(Wrap), total > maxAsientos ? findsNothing : findsOneWidget);
      expect(find.text('Las familias ven la movilidad'), findsOneWidget);
      expect(t.takeException(), isNull);
    });
  }
}
