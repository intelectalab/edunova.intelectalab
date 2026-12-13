import 'package:edunova_app/logica/familia.dart';
import 'package:edunova_app/logica/navegacion.dart' show Tono;
import 'package:flutter_test/flutter_test.dart';

// Los mismos casos que las pruebas de la app de React Native (navegacion.test.ts, familiaColegio.test.ts,
// servicios.test.ts, tienda.test.ts, tramites.test.ts y s38.test.ts).

Pension pension(String vence, {bool vencido = false, double deuda = 0}) => Pension(
  deudaVencida: deuda,
  proximo: Proximo(id: 1, descripcion: 'Pensión', vencimiento: vence, saldo: 350, vencido: vencido),
);

void main() {
  group('inicio de la familia', () {
    test('marca la pensión vencida, por vencer o al día', () {
      expect(estadoPension(null, '2026-11-20'), (texto: 'Sin pagos pendientes', tono: Tono.bien));
      expect(estadoPension(pension('2026-11-10', vencido: true), '2026-11-20').tono, Tono.mal);
      expect(estadoPension(pension('2026-11-30', deuda: 100), '2026-11-20').tono, Tono.mal);
      expect(estadoPension(pension('2026-11-25'), '2026-11-20'), (texto: 'Vence en 5 días', tono: Tono.atencion));
      expect(estadoPension(pension('2026-11-21'), '2026-11-20').texto, 'Vence en 1 día');
      expect(estadoPension(pension('2026-11-20'), '2026-11-20').texto, 'Vence hoy');
      expect(estadoPension(pension('2026-12-15'), '2026-11-20'), (texto: 'Al día', tono: Tono.bien));
    });

    test('explica la asistencia de hoy', () {
      expect(estadoAsistencia((estado: 'P', hora: '07:22')), (texto: 'Presente', detalle: 'Ingresó a las 07:22 h, a tiempo.', tono: Tono.bien));
      expect(estadoAsistencia((estado: 'T', hora: '08:05')).tono, Tono.atencion);
      expect(estadoAsistencia((estado: 'F', hora: null)).texto, 'Falta');
      expect(estadoAsistencia(null).texto, 'Sin registro');
      expect(estadoAsistencia(null, diaDeClases: false), (texto: 'Sin clases', detalle: 'Hoy no hay clases.', tono: Tono.neutro));
      expect(estadoAsistencia((estado: 'P', hora: null), diaDeClases: false).texto, 'Presente');
    });

    test('colorea las notas literales y vigesimales', () {
      expect(['AD', 'A', 'B', 'C', '18', '12', '08', 'x'].map(tonoNota), [
        Tono.bien,
        Tono.bien,
        Tono.atencion,
        Tono.mal,
        Tono.bien,
        Tono.atencion,
        Tono.mal,
        Tono.neutro,
      ]);
    });

    test('nombra el nivel de logro de la nota y dónde se registró la asistencia', () {
      expect(['AD', 'a', 'B', 'C', '19', '15', '12', '08', 'x'].map(nivelNota), [
        'Destacado',
        'Esperado',
        'En proceso',
        'En inicio',
        'Destacado',
        'Esperado',
        'En proceso',
        'En inicio',
        null,
      ]);
      expect(['qr', 'movil', 'offline', 'web', null].map(lugarRegistro), [
        'Puerta, con el carné',
        'Lista del docente',
        'Lista del docente',
        'Registro del colegio',
        'Colegio',
      ]);
    });

    test('escribe fechas en castellano', () {
      expect(fechaLarga('2026-11-30', '2026-11-20'), '30 de noviembre');
      expect(fechaLarga('2027-03-01', '2026-11-20'), '1 de marzo de 2027');
      expect(fechaDeHoy(DateTime(2026, 11, 26)), 'Jueves, 26 de noviembre');
      expect(moverMes('2026-12', 1), '2027-01');
      expect(moverMes('2026-01', -1), '2025-12');
      expect(nombreMes('2026-11'), 'Noviembre 2026');
      expect(fechaCorta('2026-11-05'), '05/11/2026');
      expect(diaMes('2026-11-05'), '05/11');
      expect(soles(56.5), 'S/ 56.50');
    });

    test('recuerda el hijo elegido mientras siga en la lista', () {
      final hijos = [4, 9];
      expect(hijoElegido(hijos, 9, (h) => h), 9);
      expect(hijoElegido(hijos, 7, (h) => h), 4);
      expect(hijoElegido(<int>[], 7, (h) => h), isNull);
      expect(nombreCorto('Valeria Sofía', 'Quispe Huamán'), 'Valeria Quispe');
    });

    test('arma el calendario del mes empezando en lunes', () {
      final semanas = calendarioMes('2026-11', [(fecha: '2026-11-02', estado: 'P'), (fecha: '2026-11-03', estado: 'F')]);
      // Noviembre de 2026 empieza en domingo: seis celdas vacías antes del día 1.
      expect(semanas[0].sublist(0, 6), List.filled(6, null));
      expect(semanas[0][6], (dia: 1, estado: null));
      expect(semanas[1][0], (dia: 2, estado: 'P'));
      expect(semanas[1][1], (dia: 3, estado: 'F'));
      expect(semanas.every((s) => s.length == 7), isTrue);
    });

    test('arma el horario del día con recreos y empieza el lunes si es domingo', () {
      final h = Horario.desde({
        'titulo': '3.° A',
        'dias': {'1': 'Lunes', '2': 'Martes'},
        'bloques': [
          {'id': 2, 'orden': 2, 'hora_inicio': '08:15', 'hora_fin': '09:00', 'es_recreo': false},
          {'id': 1, 'orden': 1, 'hora_inicio': '07:30', 'hora_fin': '08:15', 'es_recreo': false},
          {'id': 3, 'orden': 3, 'hora_inicio': '09:00', 'hora_fin': '09:20', 'es_recreo': true},
        ],
        'celdas': [
          {'dia_semana': 1, 'bloque_horario_id': 1, 'area': 'Matemática', 'docente': 'Ana Torres', 'ambiente': 'Aula 302'},
          {'dia_semana': 2, 'bloque_horario_id': 2, 'area': 'Comunicación', 'docente': 'Luis Paz', 'ambiente': null},
        ],
      });
      expect(clasesDelDia(h, 1), [
        (inicio: '07:30', fin: '08:15', area: 'Matemática', docente: 'Ana Torres', ambiente: 'Aula 302', recreo: false),
        (inicio: '09:00', fin: '09:20', area: null, docente: null, ambiente: null, recreo: true),
      ]);
      expect(h.dias, {1: 'Lunes', 2: 'Martes'});
      // Un día sin clases no muestra recreos sueltos.
      expect(clasesDelDia(h, 6), isEmpty);
      final semana = [1, 2, 3, 4, 5];
      expect(diaInicialHorario(semana, DateTime(2026, 11, 22)), 1); // domingo → lunes
      expect(diaInicialHorario(semana, DateTime(2026, 11, 21)), 1); // sábado sin clases → lunes
      expect(diaInicialHorario(semana, DateTime(2026, 11, 20)), 5);
      expect(diaInicialHorario([1, 3], DateTime(2026, 11, 17)), 3); // martes sin clases → miércoles
    });

    test('lee el resumen aunque los montos lleguen como texto', () {
      final r = ResumenFamilia.desde({
        'hijos': [
          {
            'id': 7,
            'nombres': 'Valeria',
            'apellidos': 'Quispe',
            'pension': {
              'deuda_vencida': '0.00',
              'proximo': {'id': 1, 'descripcion': 'Pensión noviembre', 'vencimiento': '2026-11-30', 'saldo': '350.00', 'vencido': false},
            },
            'asistencia': {'hoy': null, 'porcentaje_mes': 96},
            'notas_recientes': [
              {'id': 1, 'area': 'Matemática', 'actividad': 'Práctica', 'valor': 'AD', 'docente': 'Ana'},
            ],
            'tareas_pendientes': 2,
          },
        ],
        'comunicados_sin_leer': 3,
        'modulos': ['CAL'],
      });
      final h = r.hijos.single;
      expect(h.pension!.proximo!.saldo, 350);
      expect(h.tieneAsistencia, isTrue);
      expect(h.asistenciaHoy, isNull);
      expect(h.diaDeClases, isTrue);
      expect(h.porcentajeMes, 96);
      expect(h.notasRecientes.single.valor, 'AD');
      expect(r.comunicadosSinLeer, 3);
    });
  });

  group('fechas de la API', () {
    test('entiende el formato de PostgreSQL (con espacio y zona corta) además de ISO', () {
      final iso = DateTime.utc(2026, 11, 19, 14, 43);
      expect(leerFecha('2026-11-19 14:43:00+00'), iso);
      expect(leerFecha('2026-11-19 09:43:00-05'), iso);
      expect(leerFecha('2026-11-19T14:43:00.000Z'), iso);
    });

    test('valida las fechas que se escriben a mano', () {
      expect(fechaValida('2026-11-20'), isTrue);
      expect(fechaValida('20/11/2026'), isFalse);
      expect(fechaValida('2026-1-2'), isFalse);
    });
  });

  group('autorizaciones y recojo (EDUN-122, 187, 189)', () {
    test('acepta DNI y carné de extranjería, con o sin espacios', () {
      expect(documentoValido('4567 8901'), isTrue);
      expect(documentoValido('ce1234567'), isTrue);
      expect(documentoValido('123'), isFalse);
    });

    test('valida la hora de la salida', () {
      expect(horaValida('11:30'), isTrue);
      expect(horaValida('24:00'), isFalse);
      expect(horaValida('9:30'), isFalse);
    });

    test('separa lo que falta firmar de lo ya respondido', () {
      final r = separarPendientes(['pendiente', 'acepta', 'vencida'], (e) => e);
      expect(r.pendientes, hasLength(1));
      expect(r.resueltas, hasLength(2));
    });
  });

  group('tienda y trámites (EDUN-181, EDUN-114)', () {
    test('suma el carrito con los precios del catálogo', () {
      expect(totalCarrito({1: 5.5, 2: 40}, {1: 3, 2: 1}), 56.5);
      expect(totalCarrito({1: 5}, {9: 2}), 0);
    });

    const requisitos = [(id: 1, descripcion: 'Copia del DNI', obligatorio: true), (id: 2, descripcion: 'Foto', obligatorio: false)];

    test('no deja enviar un trámite sin los requisitos obligatorios', () {
      expect(requisitosFaltantes(requisitos, {}), ['Copia del DNI']);
      expect(requisitosFaltantes(requisitos, {2}), ['Copia del DNI']);
    });

    test('los opcionales no bloquean el envío', () {
      expect(requisitosFaltantes(requisitos, {1}), isEmpty);
      expect(requisitosFaltantes(null, {}), isEmpty);
    });
  });

  group('movilidad (EDUN-166, S38)', () {
    test('muestra la distancia en metros o kilómetros', () {
      expect(distanciaLegible(350), '350 m');
      expect(distanciaLegible(2400), '2.4 km');
    });

    test('reduce el camino sin perder el primer ni el último punto', () {
      final trazo = [for (var i = 0; i < 40; i++) (latitud: -12.14 + i * 0.0005, longitud: -77.03)];
      final r = reducirTrazo(trazo, 10);
      expect(r, hasLength(10));
      expect(r.first, (latitud: -12.14, longitud: -77.03));
      expect(r.last.latitud, closeTo(-12.14 + 39 * 0.0005, 1e-9));
      expect(reducirTrazo([(latitud: 1.0, longitud: 2.0)]), [(latitud: 1.0, longitud: 2.0)]);
    });

    test('describe la llegada y avisa cuando la señal es vieja', () {
      expect(textoLlegada(100, 1), 'Está llegando a tu paradero');
      expect(textoLlegada(900, 1), 'Llega en menos de 2 min');
      expect(textoLlegada(2000, 6), 'Llega en unos 6 min');
      expect(textoLlegada(null, null), 'En camino');
      final ahora = DateTime.parse('2027-04-08T07:10:00-05:00');
      expect(senalVieja('2027-04-08 12:09:00+00', ahora), isFalse);
      expect(senalVieja('2027-04-08 12:05:00+00', ahora), isTrue);
      expect(senalVieja(null, ahora), isTrue);
    });
  });
}
