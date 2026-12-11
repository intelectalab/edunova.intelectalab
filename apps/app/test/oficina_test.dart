import 'package:edunova_app/logica/familia.dart' show fechaLarga;
import 'package:edunova_app/logica/navegacion.dart' show Tono;
import 'package:edunova_app/logica/oficina.dart';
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

Map<String, Object?> resumen() => {
  'fecha': '2026-12-10',
  'asistencia': {'matriculados': 120, 'presentes': 108, 'tardanzas': 6, 'faltas': 4, 'justificadas': 1, 'sin_registro': 7, 'porcentaje': 96},
  'pagos': {
    'recaudado_mes': 12000,
    'recaudado_mes_anterior': 10000,
    'morosidad': {
      'familias': 5,
      'deuda': 2100.5,
      'tramos': {
        '1-30': {'familias': 3, 'deuda': 900},
        '31-60': {'familias': 0, 'deuda': 0},
        '60+': {'familias': 2, 'deuda': 1200.5},
      },
    },
  },
  'justificaciones': {
    'pendientes': 1,
    'lista': [
      {
        'id': 31,
        'alumno': 'Quispe, Valeria',
        'seccion': '3.° A',
        'desde': '2026-12-09',
        'hasta': '2026-12-09',
        'motivo': 'Fiebre',
        'faltas': 1,
        'tiene_sustento': false,
      },
    ],
  },
  'salidas': {'pendientes': 0, 'lista': <Object>[]},
  'tramites': {'pendientes': 3, 'por_firmar': 1, 'nuevos': 2},
  'conducta': {'semana': 4, 'graves': 1},
  'admision': null,
  'puede': {'resolver_justificaciones': true, 'autorizar_salidas': true},
};

void main() {
  group('oficina (S39)', () {
    test('compara lo recaudado con el mes anterior a la misma fecha', () {
      expect(variacion(12000, 10000), (texto: '+20 % frente al mes anterior a la fecha', tono: Tono.bien));
      expect(variacion('8000.00', 10000)?.tono, Tono.atencion);
      expect(variacion(100, 100)?.texto, 'Igual que el mes anterior a la fecha');
      expect(variacion(500, 0), isNull);
    });

    test('colorea la asistencia del día y escribe los rangos de días', () {
      expect([95, 85, 70, null].map(tonoAsistencia), [Tono.bien, Tono.atencion, Tono.mal, Tono.neutro]);
      expect(plural(1, 'falta', 'faltas'), '1 falta');
      expect(plural(3, 'falta', 'faltas'), '3 faltas');
      expect(rangoDias('2026-12-09', '2026-12-09', (f) => fechaLarga(f, '2026-12-10')), '9 de diciembre');
      expect(rangoDias('2026-12-07', '2026-12-09', (f) => fechaLarga(f, '2026-12-10')), '7 de diciembre al 9 de diciembre');
    });
  });

  testWidgets('dirección ve los indicadores del día y resuelve una justificación', (t) async {
    t.view
      ..physicalSize = const Size(1236, 2745)
      ..devicePixelRatio = 3;
    addTearDown(t.view.reset);
    final decisiones = <Object?>[];
    final srv = ServidorFalso({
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
      'POST /asistencia/justificaciones/31': (o) {
        decisiones.add(o.data);
        return (200, {'id': 31});
      },
    });
    await t.pumpWidget(ProviderScope(overrides: falsos(TelefonoFalso()..token = 'T1', srv), child: const EdunovaApp()));
    await esperar(t);
    expect(find.text('Asistencia de hoy'), findsOneWidget);
    expect(find.text('96 %'), findsOneWidget);
    expect(find.text('108'), findsOneWidget);
    expect(find.text('Quispe, Valeria · 3.° A'), findsOneWidget);
    await t.scrollUntilVisible(find.text('Recaudación del mes'), 300, scrollable: find.byType(Scrollable).first);
    expect(find.text('S/ 12000.00'), findsOneWidget);
    expect(find.text('+20 % frente al mes anterior a la fecha'), findsOneWidget);
    expect(find.text('Más de 60 días: S/ 1200.50 · 2 familias'), findsOneWidget);
    await t.scrollUntilVisible(find.text('3 trámites pendientes'), 300, scrollable: find.byType(Scrollable).first);
    expect(find.text('1 grave'), findsOneWidget);

    await t.scrollUntilVisible(find.text('Rechazar'), -300, scrollable: find.byType(Scrollable).first);
    await t.tap(find.text('Rechazar'));
    await t.pumpAndSettle();
    await t.enterText(find.descendant(of: find.byType(AlertDialog), matching: find.byType(TextFormField)), 'Falta el certificado médico');
    await t.tap(find.descendant(of: find.byType(AlertDialog), matching: find.text('Rechazar')));
    await esperar(t);
    expect(decisiones.single, {'decision': 'rechazar', 'respuesta': 'Falta el certificado médico'});
    expect(find.textContaining('Rechazaste la justificación de Quispe, Valeria'), findsOneWidget);
  });
}
