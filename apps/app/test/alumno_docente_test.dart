import 'package:dio/dio.dart';
import 'package:edunova_app/main.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'apoyo.dart';

Future<void> esperar(WidgetTester t) async {
  for (var i = 0; i < 3; i++) {
    await t.pump(const Duration(milliseconds: 500));
  }
  await t.pumpAndSettle();
}

Finder pestana(String nombre) => find.descendant(of: find.byType(NavigationBar), matching: find.text(nombre));

Future<void> bajarHasta(WidgetTester t, Finder f) => t.scrollUntilVisible(f, 300, scrollable: find.byType(Scrollable).first);

const _vista = {
  'marca': {'nombre': 'IEP Los Andes'},
  'tarjetas': <String>[],
  'servicios_ocultos': <String>[],
  'version': 1,
};

Future<void> abrir(WidgetTester t, ServidorFalso srv) async {
  t.view
    ..physicalSize = const Size(1236, 2745)
    ..devicePixelRatio = 3;
  addTearDown(t.view.reset);
  await t.pumpWidget(ProviderScope(overrides: falsos(TelefonoFalso()..token = 'T1', srv), child: const EdunovaApp()));
  await esperar(t);
}

Iterable<RequestOptions> pedidosA(ServidorFalso srv, String metodo, String ruta) => srv.pedidos.where((p) => p.method == metodo && p.uri.path.endsWith(ruta));

ServidorFalso alumno([Map<String, Respuesta Function(RequestOptions)> extra = const {}]) => ServidorFalso({
  'GET /auth/yo': (_) => (
    200,
    sesion(
      activo: colegio(roles: ['alumno'], modulos: ['CAL', 'AUL']),
    ),
  ),
  'GET /app/vista': (_) => (200, _vista),
  'GET /app/alumno': (_) => (
    200,
    {
      'alumno': {'id': 7, 'nombres': 'Valeria Sofía', 'apellidos': 'Quispe', 'seccion': '3.° A Primaria', 'tiene_foto': false},
      'pendientes': {
        'tareas': [
          {'id': 11, 'titulo': 'Resumen del cuento', 'vence_at': '2099-04-07 18:00:00-05', 'curso_id': 5, 'curso': 'Comunicación', 'atrasada': false},
        ],
        'cuestionarios': [
          {'id': 21, 'titulo': 'Fracciones', 'cierra_at': null, 'minutos': 20, 'curso_id': 6, 'curso': 'Matemática', 'intentos_restantes': 2},
        ],
      },
      'prestamos': <Object>[],
      'notas_recientes': <Object>[],
      'modulos': ['CAL', 'AUL'],
    },
  ),
  'GET /aula/cursos': (_) => (
    200,
    {
      'data': [
        {'id': 5, 'area': 'Comunicación', 'docente': 'Ana Torres', 'pendientes': 1},
        {'id': 6, 'area': 'Matemática', 'docente': 'Luis Paz', 'pendientes': 1},
      ],
    },
  ),
  'GET /aula/cursos/5': (_) => (
    200,
    {
      'id': 5,
      'titulo': 'Comunicación 3.° A',
      'area': 'Comunicación',
      'avance': 40,
      'continuar': null,
      'unidades': [
        {
          'id': 1,
          'titulo': 'Unidad 1: Cuentos',
          'recursos': [
            {'id': 1, 'tipo': 'texto', 'titulo': 'El cuento', 'contenido': 'Había una vez…', 'completado': true, 'bloqueado': false},
          ],
          'tareas': [
            {
              'id': 11,
              'titulo': 'Resumen del cuento',
              'instrucciones': 'Escribe un resumen.',
              'vence_at': '2099-04-07 18:00:00-05',
              'acepta_tardias': true,
              'entrega': null,
            },
          ],
          'cuestionarios': <Object>[],
          'encuesta': null,
        },
      ],
    },
  ),
  'GET /aula/cursos/6': (_) => (
    200,
    {
      'id': 6,
      'titulo': 'Matemática 3.° A',
      'area': 'Matemática',
      'avance': null,
      'unidades': [
        {
          'id': 2,
          'titulo': 'Unidad 2: Fracciones',
          'recursos': <Object>[],
          'tareas': <Object>[],
          'cuestionarios': [
            {'id': 21, 'titulo': 'Fracciones', 'minutos': 20, 'bloqueado': false},
          ],
          'encuesta': null,
        },
      ],
    },
  ),
  ...extra,
});

ServidorFalso docente([Map<String, Respuesta Function(RequestOptions)> extra = const {}]) => ServidorFalso({
  'GET /auth/yo': (_) => (
    200,
    sesion(
      activo: colegio(roles: ['docente'], modulos: ['CAL', 'AUL']),
    ),
  ),
  'GET /app/vista': (_) => (200, _vista),
  'GET /app/docente': (_) => (
    200,
    {
      'docente': {'id': 3, 'nombres': 'Ana María', 'apellidos': 'Torres'},
      'clases_hoy': [
        {'inicio': '07:30', 'fin': '08:15', 'area': 'Matemática', 'seccion_id': 1, 'seccion': '3.° A', 'ambiente': 'Aula 302'},
      ],
      'secciones': [
        {'id': 1, 'nombre': '3.° A', 'asistencia_tomada': false},
        {'id': 2, 'nombre': '3.° B', 'asistencia_tomada': true},
      ],
      'tutor_de': ['3.° A'],
      'por_revisar': 1,
      'modulos': ['CAL', 'AUL'],
    },
  ),
  'GET /asistencia/secciones': (_) => (
    200,
    {
      'data': [
        {'id': 1, 'nombre': '3.° A'},
        {'id': 2, 'nombre': '3.° B'},
      ],
    },
  ),
  'GET /asistencia/secciones/1': (_) => (
    200,
    {
      'alumnos': [
        {'id': 70, 'nombre': 'Quispe, Valeria', 'estado': 'P'},
        {'id': 71, 'nombre': 'Rojas, Mateo', 'estado': 'P'},
      ],
    },
  ),
  ...extra,
});

void main() {
  testWidgets('el alumno ve sus pendientes y entrega la tarea desde el inicio', (t) async {
    final srv = alumno({
      'POST /aula/cursos/5/tareas/11/entrega': (_) => (201, {'id': 1}),
    });
    await abrir(t, srv);
    expect(find.textContaining('Valeria!'), findsOneWidget);
    expect(find.text('Pendientes de la semana'), findsOneWidget);
    expect(find.text('Resumen del cuento'), findsOneWidget);
    expect(find.text('20 minutos · 2 intentos'), findsOneWidget);

    await t.tap(find.text('Subir tarea'));
    await esperar(t);
    expect(find.text('Unidad 1: Cuentos'), findsOneWidget);
    expect(find.text('Tu avance: 40 %'), findsOneWidget);
    await t.tap(find.text('Entregar'));
    await t.pumpAndSettle();
    await t.enterText(find.byType(TextFormField), 'El zorro engaña al cuervo.');
    await t.pump();
    await bajarHasta(t, find.widgetWithText(FilledButton, 'Entregar'));
    await t.tap(find.widgetWithText(FilledButton, 'Entregar'));
    await esperar(t);
    final cuerpo = pedidosA(srv, 'POST', '/tareas/11/entrega').single.data as FormData;
    expect(Map.fromEntries(cuerpo.fields), {'texto': 'El zorro engaña al cuervo.'});
  });

  testWidgets('el alumno responde un cuestionario y ve su nota', (t) async {
    final srv = alumno({
      'POST /aula/cursos/6/cuestionarios/21/intento': (_) => (
        200,
        {
          'preguntas': [
            {
              'id': 1,
              'tipo': 'opcion_multiple',
              'enunciado': '¿Cuánto es 1/2 + 1/2?',
              'opciones': ['1', '2'],
            },
            {'id': 2, 'tipo': 'verdadero_falso', 'enunciado': '1/4 es mayor que 1/2', 'opciones': null},
          ],
        },
      ),
      'POST /aula/cursos/6/cuestionarios/21/envio': (_) => (200, {'nota': 'AD', 'porcentaje': 100, 'intentos_disponibles': 1}),
    });
    await abrir(t, srv);
    await bajarHasta(t, find.text('Iniciar cuestionario'));
    await t.ensureVisible(find.text('Iniciar cuestionario'));
    await t.pumpAndSettle();
    await t.tap(find.text('Iniciar cuestionario'));
    await esperar(t);
    await t.tap(find.text('Cuestionario: Fracciones'));
    await esperar(t);
    expect(find.text('Enviar (faltan 2)'), findsOneWidget);
    await t.tap(find.text('1'));
    await t.tap(find.text('Falso'));
    await t.pump();
    await t.tap(find.text('Enviar respuestas'));
    await esperar(t);
    expect(find.text('Nota AD (100 %). Te quedan 1 intento(s).'), findsOneWidget);
    expect(pedidosA(srv, 'POST', '/envio').single.data, {
      'respuestas': {'1': 0, '2': false},
    });
  });

  testWidgets('el docente toma la asistencia que falta desde el inicio', (t) async {
    final srv = docente({
      'PUT /asistencia/secciones/1': (_) => (200, {'message': 'ok'}),
    });
    await abrir(t, srv);
    expect(
      find.text('¡Buenos días, Ana!').evaluate().length +
          find.text('¡Buenas tardes, Ana!').evaluate().length +
          find.text('¡Buenas noches, Ana!').evaluate().length,
      1,
    );
    expect(find.text('1 entrega por revisar'), findsOneWidget);
    expect(find.text('Asistencia de hoy por tomar: 3.° A'), findsOneWidget);
    await t.tap(find.widgetWithText(FilledButton, 'Tomar asistencia'));
    await esperar(t);
    expect(find.text('Quispe, Valeria'), findsOneWidget);
    await t.tap(find.text('Rojas, Mateo'));
    await t.pump();
    await bajarHasta(t, find.text('Guardar asistencia'));
    await t.tap(find.text('Guardar asistencia'));
    await esperar(t);
    expect(find.text('Asistencia guardada.'), findsOneWidget);
    final registros = (pedidosA(srv, 'PUT', '/asistencia/secciones/1').single.data as Map)['registros'] as List;
    expect(registros.map((r) => (r as Map)['estado']), ['P', 'T']);
  });

  testWidgets('el docente revisa una entrega con nota y comentario', (t) async {
    final srv = docente({
      'GET /aula/por-revisar': (_) => (
        200,
        {
          'data': [
            {
              'id': 9,
              'curso_id': 5,
              'tarea_id': 11,
              'tarea': 'Resumen del cuento',
              'curso': 'Comunicación',
              'alumno_id': 70,
              'alumno': 'Valeria Quispe',
              'entregado_at': '2026-12-09 15:00:00-05',
              'tardia': false,
              'texto': 'El zorro engaña al cuervo.',
              'tiene_archivo': false,
              'escala': 'literal',
            },
          ],
        },
      ),
      'POST /aula/cursos/5/tareas/11/entregas/70/revision': (_) => (200, {'message': 'ok'}),
    });
    await abrir(t, srv);
    await t.tap(pestana('Revisar'));
    await esperar(t);
    await t.tap(find.text('Valeria Quispe'));
    await esperar(t);
    expect(find.text('El zorro engaña al cuervo.'), findsOneWidget);
    await t.tap(find.text('Guardar revisión'));
    await t.pump();
    expect(find.text('Elige la nota.'), findsOneWidget);
    await t.tap(find.text('AD'));
    await t.pump();
    expect(find.text('Elige la nota.'), findsNothing);
    await t.enterText(find.byType(TextFormField), '¡Muy bien!');
    await t.tap(find.text('Guardar revisión'));
    await esperar(t);
    expect(pedidosA(srv, 'POST', '/revision').single.data, {'nota': 'AD', 'comentario': '¡Muy bien!'});
    expect(find.text('Revisar entrega'), findsNothing);
  });

  testWidgets('el docente registra un mérito con aviso a la familia', (t) async {
    final srv = docente({
      'POST /tutoria/alumnos/71/conducta': (_) => (201, {'id': 1}),
    });
    await abrir(t, srv);
    await t.tap(pestana('Conducta'));
    await esperar(t);
    await t.tap(find.text('Rojas, Mateo'));
    await esperar(t);
    await t.enterText(find.byType(TextFormField), 'Ayudó a un compañero');
    await t.tap(find.text('Registrar'));
    await esperar(t);
    expect(find.text('Mérito registrado para Rojas, Mateo; la familia fue avisada.'), findsOneWidget);
    expect(pedidosA(srv, 'POST', '/conducta').single.data, {'tipo': 'merito', 'gravedad': null, 'detalle': 'Ayudó a un compañero', 'avisar_padre': true});
  });
}
