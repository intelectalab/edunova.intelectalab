import 'dart:async';

import 'package:edunova_app/main.dart';
import 'package:edunova_app/nucleo/cola.dart' show claveListaPorteria;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'apoyo.dart';

Future<void> esperar(WidgetTester t) async {
  for (var i = 0; i < 4; i++) {
    await t.pump(const Duration(milliseconds: 500));
  }
  await t.pumpAndSettle();
}

/// Abre la app con la red del teléfono controlada por la prueba.
Future<(TelefonoFalso, StreamController<bool>)> abrir(WidgetTester t, ServidorFalso srv, {bool enLinea = true}) async {
  t.view
    ..physicalSize = const Size(1236, 2745)
    ..devicePixelRatio = 3;
  addTearDown(t.view.reset);
  final tel = TelefonoFalso()..token = 'T1';
  final red = StreamController<bool>.broadcast();
  addTearDown(red.close);
  await t.pumpWidget(
    ProviderScope(
      overrides: falsos(
        tel,
        srv,
        red: () async* {
          yield enLinea;
          yield* red.stream;
        },
      ),
      child: const EdunovaApp(),
    ),
  );
  await esperar(t);
  return (tel, red);
}

ServidorFalso servidor(List<String> roles, List<String> modulos, [Map<String, Respuesta Function(dynamic)> extra = const {}]) => ServidorFalso({
  'GET /auth/yo': (_) => (
    200,
    sesion(
      activo: colegio(roles: roles, modulos: modulos),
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
  ...extra,
});

Finder barra(String texto) => find.text(texto);

void main() {
  testWidgets('la puerta sin señal guarda la lectura cifrada y la envía sola al volver la conexión', (t) async {
    final lotes = <Object?>[];
    final srv = servidor(['auxiliar'], ['CAL'], {
      'POST /asistencias/lote': (o) {
        lotes.add(o.data);
        final lecturas = (o.data as Map)['lecturas'] as List;
        return (
          200,
          {
            'resultados': [
              for (final l in lecturas) {'id': (l as Map)['id'], 'ok': true},
            ],
          },
        );
      },
    });
    final (tel, red) = await abrir(t, srv, enLinea: false);
    expect(find.text('Sin conexión · nada por enviar'), findsOneWidget);
    expect(find.text('Escanear carné'), findsOneWidget);
    expect(find.text('Tomar asistencia'), findsOneWidget);

    await t.tap(find.text('Escanear carné'));
    await esperar(t);
    await t.enterText(find.byType(TextFormField), '71234567');
    await t.pump();
    await t.tap(find.text('Registrar con DNI'));
    await esperar(t);
    expect(find.textContaining('Sin conexión: lectura guardada'), findsOneWidget);
    expect(find.text('Sin conexión · 1 registro por enviar'), findsOneWidget);
    // Lo guardado no está en claro en el teléfono.
    expect(tel.preferencias.values.join(), isNot(contains('71234567')));
    expect(lotes, isEmpty);

    red.add(true);
    await esperar(t);
    expect(find.text('En línea · nada por enviar'), findsOneWidget);
    expect(lotes, hasLength(1));
    expect(((lotes.single! as Map)['lecturas'] as List).single, containsPair('codigo', '71234567'));
  });

  testWidgets('el comedor registra con el DNI (origen manual) y avisa si ya comió', (t) async {
    final pedidos = <Map<Object?, Object?>>[];
    final srv = servidor(['comedor'], ['COD'], {
      'POST /comedor/servidos': (o) {
        pedidos.add(o.data as Map);
        return (200, pedidos.length == 1 ? {'ok': true, 'alumno': 'Quispe, Mateo'} : {'ok': false, 'alumno': 'Quispe, Mateo', 'alerta': 'Ya comió hoy.'});
      },
    });
    await abrir(t, srv);
    await t.tap(find.text('Pase de comedor'));
    await esperar(t);
    for (var i = 0; i < 2; i++) {
      await t.enterText(find.byType(TextFormField), '71234567');
      await t.pump();
      await t.tap(find.text('Registrar con DNI'));
      await esperar(t);
    }
    expect(pedidos.map((p) => p['origen']), ['manual', 'manual']);
    expect(find.textContaining('Ya comió hoy.'), findsOneWidget);
  });

  testWidgets('portería verifica el documento con la lista del turno y registra la salida', (t) async {
    final salidas = <Object?>[];
    final srv = servidor(['porteria'], ['CAL', 'POR'], {
      'GET /porteria/lista': (_) => (
        200,
        {
          'generado_at': '2026-12-11 12:00:00+00',
          'alumnos': [
            {
              'id': 1,
              'nombre': 'Quispe Rojas, Ana',
              'seccion': '3.° A',
              'codigo_carne': 'ENABC123',
              'numero_documento': '71234567',
              'pueden_recoger': [
                {'id': null, 'nombres': 'Rosa Rojas', 'numero_documento': '40111222', 'parentesco': 'Madre', 'apoderado': true},
              ],
            },
          ],
        },
      ),
      'POST /porteria/salidas/lote': (o) {
        salidas.add(o.data);
        final ss = (o.data as Map)['salidas'] as List;
        return (
          200,
          {
            'resultados': [
              for (final s in ss) {'id': (s as Map)['id'], 'ok': true},
            ],
          },
        );
      },
    });
    final (tel, _) = await abrir(t, srv);
    await t.tap(find.text('Recojo y salidas'));
    await esperar(t);
    // Con señal la lista se baja sola al entrar. Esta es de otro día: avisa que hay que actualizarla.
    expect(find.text('Descargar lista del turno'), findsNothing);
    expect(find.textContaining('1 alumnos'), findsOneWidget);
    expect(find.textContaining('actualízala'), findsOneWidget);
    // La lista del turno queda cifrada en el teléfono.
    expect(tel.preferencias[claveListaPorteria], startsWith('x1:'));

    await t.enterText(find.byType(TextFormField), 'quispe ana');
    await t.pump();
    await t.tap(find.text('Quispe Rojas, Ana'));
    await t.pumpAndSettle();
    await t.enterText(find.byType(TextFormField), '99999999');
    await t.pump();
    await t.ensureVisible(find.text('Verificar y registrar salida'));
    await t.pumpAndSettle();
    await t.tap(find.text('Verificar y registrar salida'));
    await t.pump();
    expect(find.textContaining('NO AUTORIZADO'), findsOneWidget);

    await t.ensureVisible(find.text('Rosa Rojas · Madre'));
    await t.pumpAndSettle();
    await t.tap(find.text('Rosa Rojas · Madre'));
    await esperar(t);
    expect(find.text('Quispe Rojas, Ana sale con Rosa Rojas (Madre).'), findsOneWidget);
    expect(((salidas.single! as Map)['salidas'] as List).single, containsPair('numero_documento', '40111222'));
  });

  testWidgets('el docente sin señal guarda la lista de asistencia en el teléfono', (t) async {
    final srv = servidor(['docente'], ['CAL'], {
      'GET /app/docente': (_) => (
        200,
        {
          'docente': {'nombres': 'Ana'},
          'clases_hoy': <Object>[],
          'secciones': <Object>[],
          'tutor_de': <String>[],
          'por_revisar': 0,
          'modulos': ['CAL'],
        },
      ),
      'GET /asistencia/secciones': (_) => (
        200,
        {
          'data': [
            {'id': 1, 'nombre': '3.° A'},
          ],
        },
      ),
      'GET /asistencia/secciones/1': (_) => (
        200,
        {
          'alumnos': [
            {'id': 70, 'nombre': 'Quispe, Valeria', 'estado': 'P'},
          ],
        },
      ),
    });
    await abrir(t, srv, enLinea: false);
    await t.tap(find.descendant(of: find.byType(NavigationBar), matching: find.text('Asistencia')));
    await esperar(t);
    await t.tap(find.text('Quispe, Valeria'));
    await t.pump();
    await t.tap(find.text('Guardar asistencia'));
    await esperar(t);
    expect(find.textContaining('la lista quedó guardada (cifrada)'), findsOneWidget);
    expect(find.text('Sin conexión · 1 registro por enviar'), findsOneWidget);
    expect(srv.pedidos.where((p) => p.method == 'PUT'), isEmpty);
  });
}
