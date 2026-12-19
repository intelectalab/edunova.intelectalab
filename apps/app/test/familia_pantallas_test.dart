import 'package:edunova_app/main.dart';
import 'package:edunova_app/nucleo/familia.dart';
import 'package:edunova_app/widgets/comunes.dart';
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

Map<String, Object?> hijo(int id, String nombres, {Map<String, Object?>? asistenciaHoy}) => {
  'id': id,
  'nombres': nombres,
  'apellidos': 'Quispe Huamán',
  'seccion': '3.° A Primaria',
  'anio': 2026,
  'matricula': 'matriculado',
  'tiene_foto': false,
  'pension': {
    'deuda_vencida': 0,
    'proximo': {'id': 50 + id, 'descripcion': 'Pensión de noviembre', 'vencimiento': '2099-11-30', 'saldo': '350.00', 'vencido': false},
  },
  'asistencia': {'hoy': asistenciaHoy, 'porcentaje_mes': 95},
  'notas_recientes': [
    {'id': 1, 'area': 'Matemática', 'actividad': 'Práctica 3', 'valor': 'AD', 'fecha': null, 'docente': 'Ana Torres'},
  ],
  'libreta': null,
  'tareas_pendientes': 2,
  'comunicado': {
    'id': 90 + id,
    'titulo': 'Salida al museo',
    'contenido': 'El viernes visitamos el museo.',
    'enviado_at': '2026-11-19 14:43:00+00',
    'requiere_confirmacion': true,
    'confirmado_at': null,
    'leido_at': null,
  },
  'comunicados_sin_leer': 1,
};

Map<String, Object?> resumen() => {
  'hijos': [
    hijo(7, 'Valeria Sofía', asistenciaHoy: {'estado': 'P', 'hora': '07:22', 'origen': 'qr'}),
    hijo(8, 'Mateo'),
  ],
  'comunicados_sin_leer': 2,
  'modulos': ['CAL', 'PAG', 'COM', 'POR'],
};

ServidorFalso servidor([Map<String, Respuesta Function(dynamic)> extra = const {}]) => ServidorFalso({
  'GET /auth/yo': (_) => (200, sesion(activo: colegio(modulos: ['PAG', 'CAL', 'COM', 'POR']))),
  'GET /app/vista': (_) => (
    200,
    {
      'marca': {'nombre': 'IEP Los Andes'},
      'tarjetas': ['pension', 'asistencia', 'notas', 'tareas', 'comunicado', 'banner', 'servicios'],
      'servicios_ocultos': <String>[],
      'version': 1,
    },
  ),
  'GET /app/familia': (_) => (200, resumen()),
  'GET /familia/ratificacion': (_) => (200, {'hijos': <Object>[]}),
  ...extra,
});

/// Enlaces que la app abrió fuera (pagos, PDF).
final abiertos = <Uri>[];

Future<TelefonoFalso> abrir(WidgetTester t, ServidorFalso srv) async {
  abiertos.clear();
  lanzador = (u) async {
    abiertos.add(u);
    return true;
  };
  t.view
    ..physicalSize = const Size(1236, 2745)
    ..devicePixelRatio = 3;
  addTearDown(t.view.reset);
  final tel = TelefonoFalso()..token = 'T1';
  await t.pumpWidget(ProviderScope(overrides: falsos(tel, srv), child: const EdunovaApp()));
  await esperar(t);
  return tel;
}

void main() {
  testWidgets('el inicio muestra al hijo, la pensión, la asistencia, las notas y confirma el comunicado', (t) async {
    final srv = servidor({
      'POST /familia/comunicados/97': (_) => (200, {'data': <Object>[]}),
    });
    await abrir(t, srv);
    expect(find.text('Valeria Sofía Quispe Huamán'), findsOneWidget);
    expect(find.text('Matriculado 2026'), findsOneWidget);
    expect(find.text('Pensión de noviembre'), findsOneWidget);
    expect(find.text('S/ 350.00'), findsOneWidget);
    // La asistencia como el kit: el estado en una ficha, la hora y dónde se registró.
    expect(find.text('P · Presente'), findsOneWidget);
    expect(find.text('07:22 h', findRichText: true), findsOneWidget);
    expect(find.text('A tiempo'), findsOneWidget);
    expect(find.text('Puerta, con el carné'), findsOneWidget);
    await t.scrollUntilVisible(find.text('2 tareas pendientes'), 300, scrollable: find.byType(Scrollable).first);
    expect(find.text('Destacado', skipOffstage: false), findsOneWidget);
    // Los servicios del colegio que tiene encendidos: solo portería (recojo).
    await t.scrollUntilVisible(find.text('Recojo y salidas'), 300, scrollable: find.byType(Scrollable).first);
    expect(find.text('Servicios del colegio'), findsOneWidget);

    await t.scrollUntilVisible(find.text('Confirmar lectura'), -300, scrollable: find.byType(Scrollable).first);
    await t.tap(find.text('Confirmar lectura'));
    await esperar(t);
    expect(srv.pedidos.where((p) => p.path.endsWith('/familia/comunicados/97')).single.data, {'confirmar': true});
  });

  testWidgets('cambia de hijo y lo recuerda en el teléfono', (t) async {
    final tel = await abrir(t, servidor());
    await t.tap(find.byTooltip('Cambiar de hijo'));
    await t.pumpAndSettle();
    expect(find.text('¿De quién quieres ver la información?'), findsOneWidget);
    await t.tap(find.text('Mateo Quispe Huamán').last);
    await t.pumpAndSettle();
    expect(tel.preferencias[claveHijo], '8');
    // Mateo aún no marca su ingreso.
    expect(find.text('Sin registro'), findsOneWidget);
  });

  testWidgets('desde el inicio va a pagar y paga el cargo marcado en línea', (t) async {
    final srv = servidor({
      'GET /familia/estado-cuenta': (_) => (
        200,
        {
          'hijos': [
            {
              'alumno_id': 7,
              'alumno': 'Valeria Quispe',
              'deuda_vencida': 0,
              'por_vencer': 350,
              'proximo': null,
              'cargos': [
                {
                  'id': 501,
                  'descripcion': 'Pensión de noviembre',
                  'vencimiento': '2026-11-30',
                  'emision': '2026-11-01',
                  'saldo': 350,
                  'pagado': 0,
                  'estado': 'pendiente',
                  'vencido': false,
                },
                {
                  'id': 502,
                  'descripcion': 'Pensión de diciembre',
                  'vencimiento': '2099-12-30',
                  'emision': '2099-12-01',
                  'saldo': 350,
                  'pagado': 0,
                  'estado': 'pendiente',
                  'vencido': false,
                },
              ],
            },
          ],
          'comprobantes': <Object>[],
        },
      ),
      'GET /familia/convenios': (_) => (200, {'data': <Object>[]}),
      'POST /familia/pagos/ordenes': (_) => (200, {'url': 'https://pagos.prueba/orden/1'}),
    });
    await abrir(t, srv);
    await t.tap(find.text('Pagar en línea'));
    await esperar(t);
    expect(find.text('Estado de cuenta'), findsOneWidget);
    // Solo se paga lo ya emitido: diciembre de 2099 aún no aparece.
    expect(find.text('Pensión de diciembre'), findsNothing);
    await t.tap(find.text('Pensión de noviembre'));
    await t.pumpAndSettle();
    await t.tap(find.text('Pagar S/ 350.00 en línea'));
    await esperar(t);
    expect(srv.pedidos.where((p) => p.path.endsWith('/familia/pagos/ordenes')).single.data, {
      'cargos': [501],
    });
    expect(abiertos.single.toString(), 'https://pagos.prueba/orden/1');
  });

  testWidgets('sin pasarela en el colegio muestra la deuda pero no ofrece pagar en línea', (t) async {
    final cargo = {
      'id': 501,
      'descripcion': 'Pensión de noviembre',
      'vencimiento': '2026-11-30',
      'emision': '2026-11-01',
      'saldo': 350,
      'pagado': 0,
      'estado': 'pendiente',
      'vencido': false,
    };
    final cuota = {'numero': 1, 'vencimiento': '2026-12-30', 'monto': 100, 'pagado': 0, 'estado': 'pendiente'};
    final srv = servidor({
      'GET /familia/estado-cuenta': (_) => (
        200,
        {
          'en_linea': false,
          'hijos': [
            {
              'alumno_id': 7,
              'alumno': 'Valeria Quispe',
              'deuda_vencida': 0,
              'por_vencer': 350,
              'proximo': null,
              'cargos': [cargo],
            },
          ],
          'comprobantes': <Object>[],
        },
      ),
      'GET /familia/convenios': (_) => (
        200,
        {
          'en_linea': false,
          'data': [
            {
              'id': 3,
              'numero': 'CV-1',
              'estado': 'vigente',
              'pagado': 0,
              'saldo': 100,
              'cuotas': [cuota],
            },
          ],
        },
      ),
    });
    await abrir(t, srv);
    await t.tap(find.text('Pagos'));
    await esperar(t);
    expect(find.textContaining('Paga como te indica el colegio'), findsOneWidget);
    await t.tap(find.text('Pensión de noviembre'), warnIfMissed: false);
    await t.pumpAndSettle();
    expect(find.textContaining('en línea'), findsNothing);
    expect(find.text('Mis convenios'), findsOneWidget);
    expect(find.textContaining('Pagar cuota'), findsNothing);
    expect(find.byIcon(Icons.check_box_outline_blank), findsNothing);
  });

  testWidgets('el récord del mes abre Académico en la asistencia con el calendario', (t) async {
    final srv = servidor({
      'GET /familia/asistencia': (_) => (
        200,
        {
          'mes': '2026-11',
          'dias': [
            {'fecha': '2026-11-03', 'estado': 'F', 'hora': null},
            {'fecha': '2026-11-04', 'estado': 'P', 'hora': '07:20'},
          ],
          'resumen': {'P': 18, 'T': 1, 'F': 1, 'J': 0},
          'porcentaje': 90,
        },
      ),
      'GET /familia/justificaciones': (_) => (200, {'data': <Object>[]}),
    });
    await abrir(t, srv);
    await t.scrollUntilVisible(find.text('Ver récord del mes (95 %)'), 300, scrollable: find.byType(Scrollable).first);
    await t.ensureVisible(find.text('Ver récord del mes (95 %)'));
    await t.pumpAndSettle();
    await t.tap(find.text('Ver récord del mes (95 %)'));
    await esperar(t);
    expect(find.text('Asistencia del mes: 90 %', findRichText: true), findsOneWidget);
    expect(find.text('Faltas y tardanzas'), findsOneWidget);
    await t.scrollUntilVisible(find.text('Justificar una inasistencia'), 300, scrollable: find.byType(Scrollable).first);
    expect(srv.pedidos.any((p) => p.uri.path.endsWith('/familia/asistencia') && p.uri.queryParameters['alumno_id'] == '7'), isTrue);
  });

  testWidgets('en Avisos abre el comunicado y lo marca leído', (t) async {
    final srv = servidor({
      'GET /familia/comunicados': (_) => (
        200,
        {
          'data': [
            {
              'id': 301,
              'titulo': 'Reunión de padres',
              'contenido': 'El lunes a las 6 p. m.',
              'enviado_at': '2026-11-19 14:43:00+00',
              'requiere_confirmacion': false,
              'leido_at': null,
              'confirmado_at': null,
              'alumno': 'Valeria',
              'alumno_id': 7,
            },
          ],
        },
      ),
      'POST /familia/comunicados/301': (_) => (200, {'data': <Object>[]}),
      'GET /agenda': (_) => (200, {'data': <Object>[]}),
    });
    await abrir(t, srv);
    await t.tap(pestana('Avisos'));
    await esperar(t);
    expect(find.text('1 sin leer'), findsOneWidget);
    await t.tap(find.text('Reunión de padres'));
    await esperar(t);
    expect(find.text('El lunes a las 6 p. m.'), findsOneWidget);
    expect(srv.pedidos.where((p) => p.path.endsWith('/familia/comunicados/301')).single.data, {'confirmar': false});
  });

  testWidgets('la biblioteca avisa cuando la búsqueda no encuentra libros', (t) async {
    final srv = servidor({
      'GET /auth/yo': (_) => (200, sesion(activo: colegio(modulos: ['PAG', 'CAL', 'COM', 'POR', 'BIB']))),
      'GET /biblioteca/mia': (_) => (200, {'prestamos': <Object>[], 'reservas': <Object>[], 'digitales': <Object>[]}),
      'GET /biblioteca/catalogo': (_) => (200, {'data': <Object>[]}),
    });
    await abrir(t, srv);
    await t.scrollUntilVisible(find.text('Biblioteca'), 300, scrollable: find.byType(Scrollable).first);
    await t.ensureVisible(find.text('Biblioteca'));
    await t.pumpAndSettle();
    await t.tap(find.text('Biblioteca'));
    await esperar(t);
    await t.enterText(find.byType(TextFormField), 'el');
    await t.pump();
    await t.tap(find.byTooltip('Buscar'));
    await esperar(t);
    expect(find.text('No encontramos libros con «el».'), findsOneWidget);
  });

  testWidgets('pide una salida anticipada desde Recojo y salidas', (t) async {
    final srv = servidor({
      'GET /familia/autorizados': (_) => (200, {'data': <Object>[]}),
      'GET /familia/salidas': (_) => (200, {'data': <Object>[]}),
      'POST /familia/salidas': (_) => (201, {'id': 1}),
    });
    await abrir(t, srv);
    await t.scrollUntilVisible(find.text('Recojo y salidas'), 300, scrollable: find.byType(Scrollable).first);
    await t.ensureVisible(find.text('Recojo y salidas'));
    await t.pumpAndSettle();
    await t.tap(find.text('Recojo y salidas'));
    await esperar(t);
    await t.tap(find.text('Salida anticipada'));
    await t.pumpAndSettle();
    await t.enterText(find.byType(TextFormField).at(2), 'Cita médica');
    await t.pump();
    await t.tap(find.text('Pedir salida'));
    await esperar(t);
    expect(find.text('Salida pedida. Te avisaremos cuando el colegio la confirme.'), findsOneWidget);
    final cuerpo = srv.pedidos.where((p) => p.method == 'POST' && p.path.endsWith('/familia/salidas')).single.data as Map;
    expect(cuerpo['alumno_id'], 7);
    expect(cuerpo['motivo'], 'Cita médica');
    expect(cuerpo['hora'], '12:00');
    expect(cuerpo['por_autorizado_id'], isNull);
  });
}
