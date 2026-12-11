import 'package:edunova_app/logica/mensajes.dart';
import 'package:edunova_app/main.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'apoyo.dart';

// La lógica con los mismos casos que s38.test.ts de la app de React Native, y las pantallas de mensajes.

Mensaje mensaje({int id = 1, bool mio = false, bool leido = false, bool programado = false, String creado = '2027-04-07 10:00:00-05', String? entregar}) =>
    Mensaje(id: id, contenido: 'Hola', creadoAt: creado, entregarAt: entregar ?? creado, autor: 'Rosa', mio: mio, leido: leido, programado: programado);

Future<void> esperar(WidgetTester t) async {
  for (var i = 0; i < 3; i++) {
    await t.pump(const Duration(milliseconds: 500));
  }
  await t.pumpAndSettle();
}

Map<String, Object?> conversacion(List<Map<String, Object?>> mensajes) => {
  'id': 40,
  'asunto': 'Tarea de matemática',
  'cerrada': false,
  'con': 'Ana Torres',
  'alumno': 'Valeria',
  'horario': {
    'desde': '07:30',
    'hasta': '16:00',
    'dias': [1, 2, 3, 4, 5],
  },
  'mensajes': mensajes,
};

void main() {
  group('mensajes (S38)', () {
    test('presenta los contactos y arma el destinatario (al docente se le nombra)', () {
      expect(etiquetaContacto(const Contacto(rol: 'docente', userId: 5, nombre: 'Ana Ruiz', curso: 'Matemática, Ciencia')), (
        titulo: 'Ana Ruiz',
        detalle: 'Docente · Matemática, Ciencia',
      ));
      expect(etiquetaContacto(const Contacto(rol: 'tutor', userId: 6, nombre: 'Luis Paz')).detalle, 'Tutor(a) de la sección');
      expect(destinatario(const Contacto(rol: 'docente', userId: 5, nombre: 'Ana')), {'rol': 'docente', 'con': 5});
      expect(destinatario(const Contacto(rol: 'tutor', userId: 6, nombre: 'Luis')), {'rol': 'tutor'});
    });

    test('suma los no leídos, describe el horario y la última línea de la bandeja', () {
      expect(
        totalSinLeer([
          {'sin_leer': 2},
          {'sin_leer': 0},
          {'sin_leer': 1},
        ]),
        3,
      );
      expect(totalSinLeer(null), 0);
      expect(horarioTexto((desde: '07:30', hasta: '16:00', dias: [1, 2, 3, 4, 5])), 'lun a vie, 7:30 a 16:00');
      expect(horarioTexto((desde: '08:00', hasta: '13:00', dias: [1, 3, 5])), 'lun, mié, vie, 8:00 a 13:00');
      expect(vistaPrevia({'ultimo': 'Gracias,\nprofe', 'ultimo_mio': true}), 'Tú: Gracias, profe');
      expect(vistaPrevia({'ultimo': null, 'ultimo_mio': false}), 'Sin mensajes');
    });

    test('agrupa por día de entrega y marca el estado de los mensajes propios', () {
      final hoy = DateTime.parse('2027-04-08T09:00:00-05:00');
      final grupos = agruparPorDia([
        mensaje(id: 1),
        mensaje(id: 2, mio: true, creado: '2027-04-07 15:30:00-05', entregar: '2027-04-08 07:30:00-05'),
        mensaje(id: 3, creado: '2027-04-08 08:10:00-05'),
      ], hoy);
      expect(grupos.map((g) => g.dia), ['Ayer', 'Hoy']);
      expect(grupos.map((g) => g.mensajes.map((m) => m.id).join(',')), ['1,2', '3']);
      expect(estadoMensaje(mensaje()), isNull);
      expect(estadoMensaje(mensaje(mio: true, leido: true)), 'Leído');
      expect(estadoMensaje(mensaje(mio: true)), 'Enviado');
      expect(estadoMensaje(mensaje(mio: true, programado: true)), startsWith('Se entrega '));
    });

    test('valida el mensaje nuevo', () {
      const c = Contacto(rol: 'tutor', userId: 1, nombre: 'Luis');
      expect(errorNuevoMensaje(contacto: null, asunto: 'x', mensaje: 'y'), 'Elige con quién quieres conversar.');
      expect(errorNuevoMensaje(contacto: c, asunto: ' ', mensaje: 'y'), 'Escribe el asunto.');
      expect(errorNuevoMensaje(contacto: c, asunto: 'x', mensaje: ''), 'Escribe el mensaje.');
      expect(errorNuevoMensaje(contacto: c, asunto: 'x', mensaje: 'y'), isNull);
    });
  });

  testWidgets('la familia escribe al docente desde Avisos y responde en la conversación', (t) async {
    t.view
      ..physicalSize = const Size(1236, 2745)
      ..devicePixelRatio = 3;
    addTearDown(t.view.reset);
    final enviados = <Map<String, Object?>>[];
    final srv = ServidorFalso({
      'GET /auth/yo': (_) => (200, sesion(activo: colegio(modulos: ['PAG', 'CAL', 'COM']))),
      'GET /app/vista': (_) => (
        200,
        {
          'marca': {'nombre': 'IEP Los Andes'},
          'tarjetas': <String>[],
          'version': 1,
        },
      ),
      'GET /app/familia': (_) => (
        200,
        {
          'hijos': [
            {'id': 7, 'nombres': 'Valeria', 'apellidos': 'Quispe', 'tiene_foto': false, 'notas_recientes': <Object>[]},
          ],
          'comunicados_sin_leer': 0,
          'modulos': ['COM'],
        },
      ),
      'GET /familia/comunicados': (_) => (200, {'data': <Object>[]}),
      'GET /agenda': (_) => (200, {'data': <Object>[]}),
      'GET /conversaciones': (_) => (
        200,
        {
          'data': [
            {
              'id': 39,
              'asunto': 'Uniforme',
              'cerrada': false,
              'updated_at': '2026-12-01 10:00:00-05',
              'alumno': 'Valeria',
              'con': 'Luis Paz',
              'sin_leer': 2,
              'ultimo': 'Hola',
              'ultimo_mio': false,
            },
          ],
          'horario': {
            'desde': '07:30',
            'hasta': '16:00',
            'dias': [1, 2, 3, 4, 5],
          },
          'contactos': {
            '7': [
              {'rol': 'tutor', 'user_id': 6, 'nombre': 'Luis Paz'},
              {'rol': 'docente', 'user_id': 5, 'nombre': 'Ana Torres', 'curso': 'Matemática'},
            ],
          },
        },
      ),
      'POST /conversaciones': (o) {
        enviados.add(Map<String, Object?>.from(o.data as Map));
        return (201, {'id': 40});
      },
      'GET /conversaciones/40': (_) => (
        200,
        conversacion([
          {
            'id': 1,
            'contenido': '¿Cuándo se entrega?',
            'created_at': '2026-12-02 09:00:00-05',
            'entregar_at': '2026-12-02 09:00:00-05',
            'autor': 'Ana Pérez',
            'mio': true,
            'leido': true,
          },
        ]),
      ),
      'POST /conversaciones/40/mensajes': (o) {
        enviados.add(Map<String, Object?>.from(o.data as Map));
        return (
          200,
          {
            ...conversacion([
              {'id': 1, 'contenido': '¿Cuándo se entrega?', 'created_at': '2026-12-02 09:00:00-05', 'autor': 'Ana Pérez', 'mio': true, 'leido': true},
              {'id': 2, 'contenido': 'Gracias', 'created_at': '2026-12-02 09:05:00-05', 'autor': 'Ana Pérez', 'mio': true},
            ]),
            'entregado': true,
          },
        );
      },
    });
    await t.pumpWidget(ProviderScope(overrides: falsos(TelefonoFalso()..token = 'T1', srv), child: const EdunovaApp()));
    await esperar(t);
    await t.tap(find.descendant(of: find.byType(NavigationBar), matching: find.text('Avisos')));
    await esperar(t);
    expect(find.text('2 sin leer'), findsOneWidget);

    await t.tap(find.text('Mensajes'));
    await esperar(t);
    expect(find.text('Atención: lun a vie, 7:30 a 16:00'), findsOneWidget);
    expect(find.text('Luis Paz'), findsOneWidget);
    await t.tap(find.text('Nuevo mensaje'));
    await t.pumpAndSettle();
    await t.tap(find.text('Enviar'));
    await t.pump();
    expect(find.text('Elige con quién quieres conversar.'), findsOneWidget);
    await t.tap(find.text('Docente · Matemática'));
    await t.enterText(find.byType(TextFormField).at(0), 'Tarea de matemática');
    await t.enterText(find.byType(TextFormField).at(1), '¿Cuándo se entrega?');
    await t.tap(find.text('Enviar'));
    await esperar(t);
    expect(enviados.first, {'alumno_id': 7, 'rol': 'docente', 'con': 5, 'asunto': 'Tarea de matemática', 'mensaje': '¿Cuándo se entrega?'});

    // Se abre la conversación nueva.
    expect(find.text('Ana Torres'), findsOneWidget);
    expect(find.textContaining('Leído'), findsOneWidget);
    await t.enterText(find.byType(TextField), 'Gracias');
    await t.pump();
    await t.tap(find.byTooltip('Enviar'));
    await esperar(t);
    expect(enviados.last, {'contenido': 'Gracias'});
    expect(find.text('Gracias'), findsOneWidget);
    await t.pumpWidget(const SizedBox());
  });
}
