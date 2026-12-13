import 'package:edunova_app/logica/aula.dart';
import 'package:flutter_test/flutter_test.dart';

// Los mismos casos que aula.test.ts y aulaApp.test.ts de la app de React Native.

void main() {
  group('app del alumno y del docente (S37)', () {
    test('saluda según la hora', () {
      expect(saludo(DateTime(2026, 12, 3, 8)), 'Buenos días');
      expect(saludo(DateTime(2026, 12, 3, 15)), 'Buenas tardes');
      expect(saludo(DateTime(2026, 12, 3, 20)), 'Buenas noches');
    });

    test('ofrece las notas de la escala literal y valida la vigesimal', () {
      expect(notasDeEscala('literal'), ['AD', 'A', 'B', 'C']);
      expect(notasDeEscala('vigesimal'), isNull);
      expect(['ad', 'B', 'X'].map((n) => notaValida(n, 'literal')), [true, true, false]);
      expect(['20', '08', '7', '21', 'A'].map((n) => notaValida(n, 'vigesimal')), [true, true, true, false, false]);
    });

    test('encuentra la clase en curso', () {
      const clases = [(inicio: '07:30', fin: '08:15'), (inicio: '08:15', fin: '09:00')];
      expect(claseEnCurso(clases, DateTime(2026, 12, 3, 8, 20)), 1);
      expect(claseEnCurso(clases, DateTime(2026, 12, 3, 7, 30)), 0);
      expect(claseEnCurso(clases, DateTime(2026, 12, 3, 10)), -1);
    });

    test('avisa las secciones de hoy sin asistencia tomada', () {
      const secciones = [(id: 1, nombre: '3.° A', tomada: false), (id: 2, nombre: '3.° B', tomada: true), (id: 3, nombre: '4.° A', tomada: false)];
      const clases = [(inicio: '07:30', fin: '08:15', area: 'Mat', seccionId: 1, seccion: '3.° A', ambiente: null)];
      expect(asistenciaPendiente(secciones, clases).map((s) => s.id), [1]);
      expect(asistenciaPendiente(secciones, []).map((s) => s.id), [1, 3]);
      // Sábado, feriado o vacaciones: no se pide la asistencia.
      expect(asistenciaPendiente(secciones, [], diaDeClases: false), isEmpty);
    });

    test('al tocar un alumno pasa de presente a tardanza, falta y vuelve', () {
      expect(['P', 'T', 'F'].map(siguienteEstado), ['T', 'F', 'P']);
    });
  });

  group('aula en la app (EDUN-126, 130, 142)', () {
    test('cuenta las preguntas sin responder (relacionar exige todos los pares)', () {
      final p = [
        {
          'id': 1,
          'tipo': 'opcion_multiple',
          'opciones': ['a', 'b'],
        },
        {
          'id': 2,
          'tipo': 'relacionar',
          'opciones': {
            'izquierda': ['x', 'y'],
            'derecha': ['1', '2'],
          },
        },
        {'id': 3, 'tipo': 'respuesta_corta', 'opciones': null},
      ];
      expect(faltanRespuestas(p, {}), 3);
      expect(
        faltanRespuestas(p, {
          1: 0,
          2: {0: 1},
          3: ' ',
        }),
        2,
      );
      expect(
        faltanRespuestas(p, {
          1: 0,
          2: {0: 1, 1: 0},
          3: 'lima',
        }),
        0,
      );
    });

    test('cuenta los pendientes en singular y plural', () {
      expect(pendientes(1), '1 pendiente');
      expect(pendientes(3), '3 pendientes');
    });

    test('describe el plazo de la tarea', () {
      final ahora = DateTime(2027, 4, 5, 10);
      expect(plazo(DateTime(2027, 4, 5, 18).toUtc().toIso8601String(), ahora), 'vence hoy 18:00');
      expect(plazo(DateTime(2027, 4, 4, 18).toUtc().toIso8601String(), ahora), 'venció');
      expect(plazo(DateTime(2027, 4, 7, 8, 30).toUtc().toIso8601String(), ahora), 'vence el 07/04 08:30');
    });
  });
}
