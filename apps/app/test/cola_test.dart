import 'package:edunova_app/logica/cifrado.dart';
import 'package:edunova_app/logica/cola.dart';
import 'package:edunova_app/logica/json.dart';
import 'package:edunova_app/nucleo/api.dart';
import 'package:flutter_test/flutter_test.dart';

// Los mismos casos que cola.test.ts y fase4.test.ts de la app de React Native.

class Memoria implements Almacen {
  final datos = <String, String>{};

  @override
  Future<String?> leer(String clave) async => datos[clave];

  @override
  Future<void> guardar(String clave, String valor) async => datos[clave] = valor;
}

var _n = 0;
List<int> azar(int k) => [for (var i = 0; i < k; i++) (_n++ * 37) % 256];
final cifrado = CifradoXChaCha(List.filled(32, 7), azar);

Json lote(List<Json> registros, [String fecha = '2027-04-05']) => {'seccion_id': 7, 'fecha': fecha, 'registros': registros};
Json reg(int alumno, String estado, String at) => {'alumno_id': alumno, 'estado': estado, 'registrado_at': at};
Json lectura(String codigo, String at) => {'codigo': codigo, 'leido_at': at};
Json pos(int recorrido, int minuto) => {
  'recorrido_id': recorrido,
  'latitud': -12.05,
  'longitud': -77.04,
  'registrado_at': '2027-04-05T07:${'$minuto'.padLeft(2, '0')}:00Z',
};
const sinRed = ErrorApi('Sin conexión con Edunova. Revisa tu internet.', 0);

List<ResultadoLote> todosOk(List<Json> ls) => [for (final l in ls) (id: '${l['id']}', ok: true, mensaje: null)];

class EnvioOk {
  final listas = <Json>[];
  final qrs = <List<String>>[];

  Envio get envio => Envio(
    lista: (l) async => listas.add(l),
    qr: (ls) async {
      qrs.add([for (final l in ls) '${l['codigo']}']);
      return todosOk(ls);
    },
  );
}

void main() {
  group('cifrado de la cola (EDUN-197)', () {
    test('cifra y descifra; con otra clave no se lee', () async {
      const texto = '{"alumno":"Ana","estado":"F"}';
      final c = await cifrado.cifrar(texto);
      expect(c, isNot(contains('Ana')));
      expect(c, startsWith('x1:'));
      expect(await cifrado.descifrar(c), texto);
      await expectLater(CifradoXChaCha(List.filled(32, 8), azar).descifrar(c), throwsA(anything));
    });

    test('el almacén no guarda nada en claro', () async {
      final a = Memoria();
      await encolarLista(a, cifrado, lote([reg(41, 'F', '2027-04-05T08:00:00Z')]));
      expect(a.datos.values.join(), isNot(contains('alumno_id')));
      expect(await leerCola(a, cifrado), hasLength(1));
    });

    test('tolera un almacén corrupto', () async {
      final a = Memoria()..datos[claveCola] = '{no es json';
      expect(await leerCola(a, cifrado), isEmpty);
    });

    test('el hash del DNI es SHA-256 en hexadecimal', () async {
      expect(await sha256Hex('abc'), 'ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad');
    });
  });

  group('cola sin conexión (EDUN-94/215/218)', () {
    test('fusiona listas del mismo día: por alumno gana el registro más reciente', () {
      final c1 = fusionarLista([], lote([reg(1, 'F', '2027-04-05T08:10:00Z')]));
      final c2 = fusionarLista(c1, lote([reg(1, 'T', '2027-04-05T08:05:00Z'), reg(2, 'P', '2027-04-05T08:06:00Z')]));
      expect(c2, hasLength(1));
      final registros = lista(c2.first.datos['registros']);
      expect(registros.firstWhere((r) => r['alumno_id'] == 1)['estado'], 'F');
      expect(registros, hasLength(2));
    });

    test('agrupa lecturas de QR seguidas en bloques de 50 y respeta el orden', () async {
      final a = Memoria();
      for (var i = 0; i < 60; i++) {
        await encolarLectura(a, cifrado, lectura('C$i', '2027-04-05T07:30:00Z'));
      }
      await encolarLectura(a, cifrado, lectura('C0', '2027-04-05T07:40:00Z')); // repetido del día: no se duplica
      expect(bloques(await leerCola(a, cifrado)).map((b) => b.length), [50, 10]);
    });

    test('envía en orden; si se cae la red se detiene sin gastar intentos', () async {
      final a = Memoria();
      await encolarLista(a, cifrado, lote([reg(1, 'P', '2027-04-05T08:00:00Z')]));
      await encolarLectura(a, cifrado, lectura('Q1', '2027-04-05T08:01:00Z'));
      await encolarLista(a, cifrado, lote([reg(3, 'F', '2027-04-06T08:00:00Z')], '2027-04-06'));
      final e = EnvioOk();
      var llamadas = 0;
      final r = await sincronizar(
        a,
        cifrado,
        Envio(
          lista: e.envio.lista,
          qr: (_) async {
            llamadas++;
            throw sinRed;
          },
        ),
      );
      expect(r, (enviados: 1, pendientes: 2, errores: 0, detenido: true));
      expect(llamadas, 1);
      expect((await leerCola(a, cifrado)).every((o) => o.intentos == 0), isTrue);

      final r2 = await sincronizar(a, cifrado, e.envio);
      expect(r2.enviados, 2);
      expect(r2.pendientes, 0);
      expect(e.qrs, [
        ['Q1'],
      ]);
      expect(e.listas.map((l) => l['fecha']), ['2027-04-05', '2027-04-06']);
    });

    test('reintenta errores del servidor hasta 5 veces y luego queda con error; se puede reintentar o descartar', () async {
      final a = Memoria();
      await encolarLectura(a, cifrado, lectura('Q9', '2027-04-05T08:01:00Z'));
      final caido = Envio(lista: (_) async {}, qr: (_) async => throw const ErrorApi('Servidor ocupado', 503));
      for (var i = 0; i < maxIntentos - 1; i++) {
        expect((await sincronizar(a, cifrado, caido)).errores, 0);
      }
      final r = await sincronizar(a, cifrado, caido);
      expect((r.pendientes, r.errores), (0, 1));
      final op = (await leerCola(a, cifrado)).single;
      expect(op.error, contains('5 intentos'));

      await reintentar(a, cifrado, op.id);
      expect((await sincronizar(a, cifrado, EnvioOk().envio)).enviados, 1);

      await encolarLectura(a, cifrado, lectura('Q10', '2027-04-05T08:02:00Z'));
      final id = (await leerCola(a, cifrado)).first.id;
      expect(await descartar(a, cifrado, id), isEmpty);
    });

    test('un rechazo por datos no se reintenta y no frena lo siguiente', () async {
      final a = Memoria();
      await encolarLectura(a, cifrado, lectura('MALO', '2027-04-05T08:01:00Z'));
      await encolarLectura(a, cifrado, lectura('BUENO', '2027-04-05T08:02:00Z'));
      final r = await sincronizar(
        a,
        cifrado,
        Envio(lista: (_) async {}, qr: (ls) async => [for (final l in ls) (id: '${l['id']}', ok: l['codigo'] == 'BUENO', mensaje: 'Carné no reconocido')]),
      );
      expect(r, (enviados: 1, pendientes: 0, errores: 1, detenido: false));
      expect((await leerCola(a, cifrado)).single.error, 'Carné no reconocido');
    });

    test('una sola sincronización a la vez', () async {
      final a = Memoria();
      await encolarLista(a, cifrado, lote([reg(1, 'P', '2027-04-05T08:00:00Z')]));
      final e = EnvioOk();
      final f1 = sincronizar(a, cifrado, e.envio);
      final f2 = sincronizar(a, cifrado, e.envio);
      expect(identical(f1, f2), isTrue);
      await Future.wait([f1, f2]);
      expect(e.listas, hasLength(1));
    });

    test('no pierde lo que se guarda mientras se envía', () async {
      final a = Memoria();
      await encolarLectura(a, cifrado, lectura('Q1', '2027-04-05T08:01:00Z'));
      await encolarLista(a, cifrado, lote([reg(1, 'P', '2027-04-05T08:00:00Z')]));
      await sincronizar(
        a,
        cifrado,
        Envio(
          lista: (_) async {},
          qr: (ls) async {
            // Llega otra lectura y se completa la lista mientras el bloque viaja.
            await encolarLectura(a, cifrado, lectura('Q2', '2027-04-05T08:03:00Z'));
            await encolarLista(a, cifrado, lote([reg(2, 'T', '2027-04-05T08:04:00Z')]));
            return todosOk(ls);
          },
        ),
      );
      final quedan = await leerCola(a, cifrado);
      expect(quedan.any((o) => o.tipo == Tipo.qr && o.datos['codigo'] == 'Q2'), isTrue);
      expect(quedan.any((o) => o.tipo == Tipo.qr && o.datos['codigo'] == 'Q1'), isFalse);
    });
  });

  group('movilidad sin conexión (EDUN-163 / EDUN-165)', () {
    test('agrupa posiciones del mismo recorrido y marcas en lotes; el fin va solo y al final', () {
      var c = <Operacion>[];
      DateTime t(int s) => DateTime.utc(2027, 4, 5, 7, 0, s);
      c = agregar(c, Tipo.movPos, pos(1, 1), t(1));
      c = agregar(c, Tipo.movPos, pos(1, 2), t(2));
      c = agregar(c, Tipo.movEvento, {'recorrido_id': 1, 'asignacion_id': 4, 'tipo': 'subio', 'ocurrido_at': '2027-04-05T07:02:30Z'}, t(3));
      c = agregar(c, Tipo.movPos, pos(2, 3), t(4));
      c = agregar(c, Tipo.movFin, {'recorrido_id': 1, 'finalizado_at': '2027-04-05T07:10:00Z'}, t(5));
      expect(bloques(c).map((b) => '${b.first.tipo}×${b.length}'), ['mov_pos×2', 'mov_evento×1', 'mov_pos×1', 'mov_fin×1']);
    });

    test('no repite una marca tocada dos veces y limita las posiciones guardadas', () {
      final marca = {'recorrido_id': 1, 'asignacion_id': 4, 'tipo': 'subio', 'ocurrido_at': '2027-04-05T07:02:30Z'};
      expect(agregar(agregar([], Tipo.movEvento, marca), Tipo.movEvento, marca), hasLength(1));
      var c = <Operacion>[];
      for (var i = 0; i < maxPosiciones + 5; i++) {
        c = agregar(c, Tipo.movPos, {...pos(1, 0), 'registrado_at': DateTime.utc(2027, 4, 5, 6, 0, i).toIso8601String()});
      }
      expect(c, hasLength(maxPosiciones));
      // Se quitan las más viejas.
      expect(c.first.datos['registrado_at'], DateTime.utc(2027, 4, 5, 6, 0, 5).toIso8601String());
    });

    test('sin señal se queda todo guardado; al volver se envía en orden: posiciones, marcas y fin', () async {
      final a = Memoria();
      await encolar(a, cifrado, Tipo.movPos, pos(1, 1));
      await encolar(a, cifrado, Tipo.movEvento, {'recorrido_id': 1, 'asignacion_id': 4, 'tipo': 'bajo', 'ocurrido_at': '2027-04-05T07:05:00Z'});
      await encolar(a, cifrado, Tipo.movFin, {'recorrido_id': 1, 'finalizado_at': '2027-04-05T07:10:00Z'});
      final cortado = Envio(lista: (_) async => throw sinRed, qr: (_) async => throw sinRed, movPosiciones: (_, _) async => throw sinRed);
      expect((await sincronizar(a, cifrado, cortado)).detenido, isTrue);
      expect(await leerCola(a, cifrado), hasLength(3));

      final orden = <String>[];
      final ok = Envio(
        lista: (_) async {},
        qr: (_) async => [],
        movPosiciones: (r, ps) async => orden.add('pos$r:${ps.length}'),
        movEventos: (es) async {
          orden.add('evento:${es.first['tipo']}');
          return todosOk(es);
        },
        movFin: (f) async => orden.add('fin${f['recorrido_id']}'),
      );
      expect((await sincronizar(a, cifrado, ok)).enviados, 3);
      expect(orden, ['pos1:1', 'evento:bajo', 'fin1']);
      expect(await leerCola(a, cifrado), isEmpty);
    });

    test('una versión que no sabe enviar un tipo lo deja guardado sin perderlo', () async {
      final a = Memoria();
      await encolar(a, cifrado, Tipo.movEvento, {'recorrido_id': 1, 'asignacion_id': 4, 'tipo': 'subio', 'ocurrido_at': '2027-04-05T07:05:00Z'});
      await sincronizar(a, cifrado, Envio(lista: (_) async {}, qr: (_) async => []));
      expect(await leerCola(a, cifrado), hasLength(1));
    });
  });

  group('portería sin conexión (EDUN-214)', () {
    final alumnos = <Json>[
      {
        'id': 1,
        'nombre': 'Quispe Rojas, Ana',
        'seccion': '3.° A',
        'codigo_carne': 'ENABC123',
        'numero_documento': '71234567',
        'pueden_recoger': [
          {'id': null, 'nombres': 'Rosa Rojas', 'numero_documento': '40111222', 'parentesco': 'Madre', 'apoderado': true},
          {'id': 9, 'nombres': 'Luis Quispe', 'numero_documento': 'CE1234567', 'parentesco': 'Tío', 'apoderado': false},
        ],
      },
      {'id': 2, 'nombre': 'Núñez Pérez, Bruno', 'seccion': '4.° B', 'codigo_carne': 'ENXYZ999', 'numero_documento': '72222222', 'pueden_recoger': <Object>[]},
    ];

    test('busca por carné, por DNI o por nombre sin tildes', () {
      expect(buscarEnLista(alumnos, 'enabc123').map((a) => a['id']), [1]);
      expect(buscarEnLista(alumnos, '72222222').map((a) => a['id']), [2]);
      expect(buscarEnLista(alumnos, 'nunez bru').map((a) => a['id']), [2]);
      expect(buscarEnLista(alumnos, 'an'), isEmpty);
    });

    test('avisa si la lista del turno es de otro día o de hace más de 3 horas', () {
      final ahora = DateTime(2026, 12, 12, 15, 0);
      expect(avisoListaVieja(DateTime(2026, 12, 12, 13, 30).toIso8601String(), ahora), isNull);
      expect(avisoListaVieja(DateTime(2026, 12, 12, 11, 0).toIso8601String(), ahora), contains('más de 3 horas'));
      expect(avisoListaVieja(DateTime(2026, 12, 11, 14, 0).toIso8601String(), ahora), contains('del 11/12'));
      expect(avisoListaVieja('no es una fecha', ahora), isNull);
    });

    test('solo deja salir con un documento autorizado', () {
      expect(verificar(alumnos[0], ' 40111222 ')?['parentesco'], 'Madre');
      expect(verificar(alumnos[0], 'ce1234567')?['nombres'], 'Luis Quispe');
      expect(verificar(alumnos[0], '99999999'), isNull);
      expect(verificar(alumnos[1], '40111222'), isNull);
    });

    test('las salidas sin señal van en lote; una rechazada queda con su motivo y no frena a las otras', () async {
      final a = Memoria();
      await encolar(a, cifrado, Tipo.salida, {'alumno_id': 1, 'numero_documento': '40111222', 'salio_at': '2027-04-05T13:00:00Z'});
      await encolar(a, cifrado, Tipo.salida, {'alumno_id': 2, 'numero_documento': '40111222', 'salio_at': '2027-04-05T13:01:00Z'});
      final r = await sincronizar(
        a,
        cifrado,
        Envio(
          lista: (_) async {},
          qr: (_) async => [],
          salidas: (ss) async => [
            for (final s in ss) (id: '${s['id']}', ok: s['alumno_id'] == 1, mensaje: 'Esa persona no está autorizada para recoger a este alumno.'),
          ],
        ),
      );
      expect(r.enviados, 1);
      final quedan = await leerCola(a, cifrado);
      expect(quedan, hasLength(1));
      expect(quedan.first.error, contains('no está autorizada'));
      expect(describir(quedan.first), 'Salida 2027-04-05 13:01');
    });
  });

  group('marca por QR en el recorrido y atención sin señal (EDUN-213 / EDUN-216)', () {
    test('reconoce al alumno de la ruta por carné o DNI y rechaza a los demás', () {
      final alumnos = <Json>[
        {'asignacion_id': 1, 'nombres': 'Ana', 'apellido_paterno': 'Ruiz', 'codigo_carne': 'ENABC123', 'documento_hash': 'h-71234567'},
      ];
      expect(buscarEnRuta(alumnos, 'enabc123')?['asignacion_id'], 1);
      expect(buscarEnRuta(alumnos, '71234567', 'h-71234567')?['asignacion_id'], 1);
      expect(buscarEnRuta(alumnos, '71234567', 'otro'), isNull);
      expect(buscarEnRuta(alumnos, 'ENOTRO999'), isNull);
    });

    test('las atenciones sin señal entran a la cola y salen en bloque', () async {
      final a = Memoria();
      final atencion = {'codigo': '71234567', 'motivo': 'Dolor de cabeza', 'accion': 'Reposo', 'atendido_at': '2027-04-05T10:00:00Z'};
      await encolar(a, cifrado, Tipo.atencion, atencion);
      await encolar(a, cifrado, Tipo.atencion, atencion);
      final c = await leerCola(a, cifrado);
      expect(c, hasLength(1));
      expect(describir(c.first), contains('Tópico'));
      final enviadas = <String>[];
      await sincronizar(
        a,
        cifrado,
        Envio(
          lista: (_) async {},
          qr: (_) async => [],
          atenciones: (as) async {
            enviadas.addAll(as.map((x) => '${x['codigo']}'));
            return todosOk(as);
          },
        ),
      );
      expect(enviadas, ['71234567']);
      expect(await leerCola(a, cifrado), isEmpty);
    });
  });
}
