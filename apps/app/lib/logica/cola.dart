// EDUN-94 / 197 / 215 / 218 / 163 / 165 / 214 / 216 · Cola sin conexión. Lógica pura, portada de cola.ts con sus
// mismas pruebas; el almacenamiento y el cifrado se inyectan (nucleo/cola.dart pone los del teléfono).
//
// - Todo lo pendiente se guarda cifrado; sin la clave del llavero del teléfono no se lee.
// - Se envía en el orden en que se registró, en bloques (las lecturas de QR van de a 50).
// - Si se cae la red a mitad, se detiene para no desordenar y sigue en la próxima reconexión.
// - Un fallo del servidor se reintenta hasta 5 veces; luego queda «con error» a la vista.
// - Un rechazo por datos (4xx) no se reintenta: queda con error y su mensaje.
// - Los conflictos se resuelven por hora: cada registro lleva la hora real en que se tomó y el servidor se
//   queda con el más reciente.

import 'dart:async';
import 'dart:convert';
import 'dart:math';

import '../nucleo/api.dart' show ErrorApi;
import 'cifrado.dart';
import 'json.dart';

/// Tipos de operación: lista de asistencia, lectura de carné, salida en portería, marca, posición y fin de
/// recorrido de movilidad, y atención básica en el tópico.
abstract final class Tipo {
  static const asistencia = 'asistencia';
  static const qr = 'qr';
  static const salida = 'salida';
  static const movEvento = 'mov_evento';
  static const movPos = 'mov_pos';
  static const movFin = 'mov_fin';
  static const atencion = 'atencion';
}

class Operacion {
  const Operacion({required this.id, required this.tipo, required this.creadoAt, required this.datos, this.intentos = 0, this.error});

  factory Operacion.desde(Json j) => Operacion(
    id: '${j['id']}',
    tipo: '${j['tipo']}',
    creadoAt: '${j['creado_at']}',
    intentos: (j['intentos'] as num?)?.toInt() ?? 0,
    error: j['error'] as String?,
    datos: mapa(j['datos']),
  );

  final String id;
  final String tipo;
  final String creadoAt;
  final int intentos;
  final String? error;
  final Json datos;

  Json aJson() => {'id': id, 'tipo': tipo, 'creado_at': creadoAt, 'intentos': intentos, 'error': ?error, 'datos': datos};

  Operacion copiar({int? intentos, String? error, bool sinError = false, Json? datos}) => Operacion(
    id: id,
    tipo: tipo,
    creadoAt: creadoAt,
    intentos: intentos ?? this.intentos,
    error: sinError ? null : error ?? this.error,
    datos: datos ?? this.datos,
  );
}

abstract class Almacen {
  Future<String?> leer(String clave);
  Future<void> guardar(String clave, String valor);
}

typedef ResultadoLote = ({String id, bool ok, String? mensaje});

/// Cómo se envía cada tipo al servidor. Un tipo sin envío (versión anterior) queda guardado para después.
class Envio {
  const Envio({required this.lista, required this.qr, this.salidas, this.movEventos, this.movPosiciones, this.movFin, this.atenciones});

  final Future<void> Function(Json lote) lista;
  final Future<List<ResultadoLote>> Function(List<Json> lecturas) qr;
  final Future<List<ResultadoLote>> Function(List<Json> salidas)? salidas;
  final Future<List<ResultadoLote>> Function(List<Json> eventos)? movEventos;
  final Future<void> Function(int recorrido, List<Json> posiciones)? movPosiciones;
  final Future<void> Function(Json fin)? movFin;
  final Future<List<ResultadoLote>> Function(List<Json> atenciones)? atenciones;
}

const maxIntentos = 5;
const tamBloqueQr = 50;

/// Cuántas operaciones seguidas del mismo tipo van en un envío (las demás van de a una).
const tamBloque = {Tipo.qr: tamBloqueQr, Tipo.salida: 50, Tipo.movEvento: 100, Tipo.movPos: 100, Tipo.atencion: 20};

/// Posiciones guardadas como máximo: una jornada larga sin señal no llena el teléfono (se quitan las más viejas).
const maxPosiciones = 2000;
const claveCola = 'edunova.cola.v2';

var _secuencia = 0;
final _azar = Random();
String nuevoId([DateTime? ahora]) =>
    '${(ahora ?? DateTime.now()).millisecondsSinceEpoch.toRadixString(36)}-${(_secuencia++).toRadixString(36)}-${_azar.nextInt(1 << 30).toRadixString(36)}';

String _iso(DateTime? ahora) => (ahora ?? DateTime.now()).toUtc().toIso8601String();

Future<List<Operacion>> leerCola(Almacen almacen, Cifrado cifrado) async {
  try {
    final crudo = await almacen.leer(claveCola);
    if (crudo == null || crudo.isEmpty) return [];
    final datos = jsonDecode(await cifrado.descifrar(crudo));
    return datos is List ? datos.map((o) => Operacion.desde(mapa(o))).toList() : [];
  } on Object {
    return [];
  }
}

Future<void> _guardar(Almacen almacen, Cifrado cifrado, List<Operacion> cola) async =>
    almacen.guardar(claveCola, await cifrado.cifrar(jsonEncode([for (final o in cola) o.aJson()])));

// Toda escritura de la cola pasa por aquí, una a la vez: leer, cambiar y guardar sin que otra escritura
// (p. ej. una lectura de QR mientras se sincroniza) se pierda en el medio. El turno es de cada almacén.
final _candados = Expando<Future<void>>('candado de la cola');

Future<T> _enSerie<T>(Almacen almacen, Future<T> Function() fn) {
  final r = (_candados[almacen] ?? Future.value()).then((_) => fn());
  _candados[almacen] = r.then((_) {}, onError: (_) {});
  return r;
}

Future<List<Operacion>> _modificar(Almacen almacen, Cifrado cifrado, List<Operacion> Function(List<Operacion>) cambio) => _enSerie(almacen, () async {
  final cola = cambio(await leerCola(almacen, cifrado));
  await _guardar(almacen, cifrado, cola);
  return cola;
});

/// Por alumno queda el registro más reciente (misma regla que el servidor).
Json fusionar(Json previo, Json lote) {
  final porAlumno = {for (final r in lista(previo['registros'])) r['alumno_id']: r};
  for (final r in lista(lote['registros'])) {
    final actual = porAlumno[r['alumno_id']];
    if (actual == null || '${actual['registrado_at']}'.compareTo('${r['registrado_at']}') <= 0) porAlumno[r['alumno_id']] = r;
  }
  return {...previo, 'registros': porAlumno.values.toList()};
}

List<Operacion> fusionarLista(List<Operacion> cola, Json lote, [DateTime? ahora]) {
  final previa = cola
      .where((o) => o.tipo == Tipo.asistencia && o.error == null && o.datos['seccion_id'] == lote['seccion_id'] && o.datos['fecha'] == lote['fecha'])
      .firstOrNull;
  if (previa == null) return [...cola, Operacion(id: nuevoId(ahora), tipo: Tipo.asistencia, creadoAt: _iso(ahora), datos: lote)];
  return [for (final o in cola) identical(o, previa) ? previa.copiar(datos: fusionar(previa.datos, lote)) : o];
}

List<Operacion> agregarLectura(List<Operacion> cola, Json lectura, [DateTime? ahora]) {
  // El mismo carné leído dos veces el mismo día: basta la primera (es la hora de llegada).
  final dia = '${lectura['leido_at']}'.substring(0, 10);
  if (cola.any((o) => o.tipo == Tipo.qr && o.datos['codigo'] == lectura['codigo'] && '${o.datos['leido_at']}'.substring(0, 10) == dia)) return cola;
  return [...cola, Operacion(id: nuevoId(ahora), tipo: Tipo.qr, creadoAt: _iso(ahora), datos: lectura)];
}

/// Agrega una operación al final (salidas, marcas, posiciones, fin y atenciones). Las posiciones tienen tope.
List<Operacion> agregar(List<Operacion> cola, String tipo, Json datos, [DateTime? ahora]) {
  // Una misma salida o marca registrada dos veces (doble toque): basta una.
  final texto = jsonEncode(datos);
  if (cola.any((o) => o.tipo == tipo && jsonEncode(o.datos) == texto)) return cola;
  var nueva = [...cola, Operacion(id: nuevoId(ahora), tipo: tipo, creadoAt: _iso(ahora), datos: datos)];
  final posiciones = nueva.where((o) => o.tipo == Tipo.movPos).toList();
  if (posiciones.length > maxPosiciones) {
    final sobran = {for (final o in posiciones.take(posiciones.length - maxPosiciones)) o.id};
    nueva = nueva.where((o) => !sobran.contains(o.id)).toList();
  }
  return nueva;
}

String _hora(Object? iso) => '$iso'.substring(0, 16).replaceFirst('T', ' ');

/// Texto corto para mostrar una operación (p. ej. en la lista de las que quedaron con error).
String describir(Operacion o) => switch (o.tipo) {
  Tipo.asistencia => 'Lista del ${o.datos['fecha']}',
  Tipo.qr => 'Lectura de carné ${_hora(o.datos['leido_at'])}',
  Tipo.salida => 'Salida ${_hora(o.datos['salio_at'])}',
  Tipo.movEvento => 'Movilidad: marca ${_hora(o.datos['ocurrido_at'])}',
  Tipo.movPos => 'Movilidad: ubicación ${_hora(o.datos['registrado_at'])}',
  Tipo.movFin => 'Movilidad: fin del recorrido ${_hora(o.datos['finalizado_at'])}',
  Tipo.atencion => 'Tópico: atención ${_hora(o.datos['atendido_at'])}',
  _ => o.tipo,
};

int pendientes(List<Operacion> cola) => cola.where((o) => o.error == null).length;
List<Operacion> conError(List<Operacion> cola) => cola.where((o) => o.error != null).toList();

Future<List<Operacion>> encolarLista(Almacen a, Cifrado c, Json lote) => _modificar(a, c, (cola) => fusionarLista(cola, lote));
Future<List<Operacion>> encolarLectura(Almacen a, Cifrado c, Json lectura) => _modificar(a, c, (cola) => agregarLectura(cola, lectura));
Future<List<Operacion>> encolar(Almacen a, Cifrado c, String tipo, Json datos) => _modificar(a, c, (cola) => agregar(cola, tipo, datos));
Future<List<Operacion>> descartar(Almacen a, Cifrado c, String id) => _modificar(a, c, (cola) => cola.where((o) => o.id != id).toList());
Future<List<Operacion>> reintentar(Almacen a, Cifrado c, String id) =>
    _modificar(a, c, (cola) => [for (final o in cola) o.id == id ? o.copiar(intentos: 0, sinError: true) : o]);

/// Borra la cola (al cerrar sesión).
Future<void> vaciar(Almacen a) => _enSerie(a, () => a.guardar(claveCola, ''));

bool _mismoRecorrido(Operacion a, Operacion b) => a.tipo != Tipo.movPos || a.datos['recorrido_id'] == b.datos['recorrido_id'];

/// Bloques en orden: las operaciones seguidas del mismo tipo van juntas (lecturas de QR y salidas de a 50,
/// marcas y posiciones de a 100; las posiciones, del mismo recorrido); cada lista y cada fin van solos.
List<List<Operacion>> bloques(List<Operacion> cola) {
  final salida = <List<Operacion>>[];
  final orden = cola.where((o) => o.error == null).toList()..sort((a, b) => a.creadoAt.compareTo(b.creadoAt));
  for (final o in orden) {
    final ultimo = salida.isEmpty ? null : salida.last;
    final tope = tamBloque[o.tipo];
    if (tope != null && ultimo != null && ultimo.first.tipo == o.tipo && ultimo.length < tope && _mismoRecorrido(ultimo.first, o)) {
      ultimo.add(o);
    } else {
      salida.add([o]);
    }
  }
  return salida;
}

int _estado(Object e) => e is ErrorApi ? e.estado : 0;
bool _sinRed(Object e) => _estado(e) == 0;
bool _reintentable(Object e) {
  final s = _estado(e);
  return s >= 500 || s == 429 || s == 408;
}

String _mensaje(Object e) => e is ErrorApi ? e.mensaje : 'Error al enviar.';

typedef Resumen = ({int enviados, int pendientes, int errores, bool detenido});

final _enCurso = Expando<Future<Resumen>>('sincronización en curso');

/// Envía lo pendiente. Una sola sincronización a la vez: si ya hay una en curso, se espera esa.
Future<Resumen> sincronizar(Almacen almacen, Cifrado cifrado, Envio envio) =>
    _enCurso[almacen] ??= _ejecutar(almacen, cifrado, envio).whenComplete(() => _enCurso[almacen] = null);

Future<Resumen> _ejecutar(Almacen almacen, Cifrado cifrado, Envio envio) async {
  final cola = await leerCola(almacen, cifrado);
  var enviados = 0;
  var detenido = false;
  // Lo que pasó con cada operación se anota y al final se aplica sobre la cola recién leída: mientras se
  // enviaba pudieron llegar registros nuevos (o fusionarse en una lista enviada).
  final enviadas = <String, String>{};
  final marcas = <String, Operacion Function(Operacion)>{};
  void quitar(Iterable<String> ids) {
    for (final id in ids) {
      enviadas[id] = jsonEncode(cola.firstWhere((o) => o.id == id).datos);
    }
  }

  List<Json> conId(List<Operacion> b) => [
    for (final o in b) {'id': o.id, ...o.datos},
  ];

  for (final bloque in bloques(cola)) {
    final ids = bloque.map((o) => o.id).toList();
    final primero = bloque.first;
    try {
      switch (primero.tipo) {
        case Tipo.asistencia:
          await envio.lista(primero.datos);
          quitar(ids);
          enviados++;
        case Tipo.movFin:
          if (envio.movFin == null) continue;
          await envio.movFin!(primero.datos);
          quitar(ids);
          enviados++;
        case Tipo.movPos:
          if (envio.movPosiciones == null) continue;
          // Las posiciones van todas o ninguna: el servidor descarta las que caen fuera del recorrido.
          await envio.movPosiciones!(primero.datos['recorrido_id']! as int, [for (final o in bloque) o.datos]);
          quitar(ids);
          enviados += bloque.length;
        default:
          final fn = switch (primero.tipo) {
            Tipo.qr => envio.qr,
            Tipo.salida => envio.salidas,
            Tipo.atencion => envio.atenciones,
            Tipo.movEvento => envio.movEventos,
            _ => null,
          };
          if (fn == null) continue;
          final porId = {for (final r in await fn(conId(bloque))) r.id: r};
          final bien = <String>[];
          for (final o in bloque) {
            final r = porId[o.id];
            if (r == null) continue;
            if (r.ok) {
              bien.add(o.id);
            } else {
              marcas[o.id] = (x) => x.copiar(error: r.mensaje ?? 'Rechazado.');
            }
          }
          quitar(bien);
          enviados += bien.length;
      }
    } on Object catch (e) {
      if (_sinRed(e)) {
        detenido = true;
        break; // Sin señal: se sigue en la próxima reconexión, sin gastar intentos.
      }
      if (_reintentable(e)) {
        for (final id in ids) {
          marcas[id] = (o) => o.intentos + 1 >= maxIntentos
              ? o.copiar(intentos: o.intentos + 1, error: '${_mensaje(e)} ($maxIntentos intentos)')
              : o.copiar(intentos: o.intentos + 1);
        }
        detenido = true;
        break; // Se respeta el orden: no se envía lo de después hasta que pase esto.
      }
      for (final id in ids) {
        marcas[id] = (o) => o.copiar(error: _mensaje(e));
      }
    }
  }
  final fin = await _modificar(
    almacen,
    cifrado,
    (actual) => [
      // Se quita lo enviado, salvo una lista que recibió registros nuevos mientras tanto (se reenvía; el
      // servidor se queda con el más reciente).
      for (final o in actual)
        if (!(enviadas.containsKey(o.id) && enviadas[o.id] == jsonEncode(o.datos))) marcas.containsKey(o.id) ? marcas[o.id]!(o) : o,
    ],
  );
  return (enviados: enviados, pendientes: pendientes(fin), errores: conError(fin).length, detenido: detenido);
}

// ── Portería sin conexión (EDUN-214) y marca por QR en el recorrido (EDUN-213).

String _normal(String t) {
  const con = 'áàäâéèëêíìïîóòöôúùüûñÁÀÄÂÉÈËÊÍÌÏÎÓÒÖÔÚÙÜÛÑ';
  const sin = 'aaaaeeeeiiiioooouuuunAAAAEEEEIIIIOOOOUUUUN';
  final b = StringBuffer();
  for (final ch in t.split('')) {
    final i = con.indexOf(ch);
    b.write(i < 0 ? ch : sin[i]);
  }
  return b.toString().toLowerCase().trim();
}

/// Busca en la lista del turno por carné, DNI o nombre (sin señal y sin tildes).
List<Json> buscarEnLista(List<Json> alumnos, String texto) {
  final t = _normal(texto);
  if (t.length < 3) return [];
  final exacto = alumnos.where((a) => _normal('${a['codigo_carne'] ?? ''}') == t || _normal('${a['numero_documento'] ?? ''}') == t).toList();
  if (exacto.isNotEmpty) return exacto;
  final partes = t.split(RegExp(r'\s+'));
  return alumnos.where((a) => partes.every((p) => _normal('${a['nombre']}').contains(p))).take(15).toList();
}

/// Aviso si la lista del turno quedó vieja (de otro día o de hace más de 3 horas): sin las salidas
/// autorizadas después. Null si está al día o si no se puede leer su hora.
String? avisoListaVieja(String generadoAt, DateTime ahora) {
  final d = DateTime.tryParse(generadoAt)?.toLocal();
  if (d == null) return null;
  final hoy = DateTime(ahora.year, ahora.month, ahora.day);
  if (DateTime(d.year, d.month, d.day) != hoy) {
    return 'Esta lista es del ${d.day.toString().padLeft(2, '0')}/${d.month.toString().padLeft(2, '0')}: actualízala para ver las salidas autorizadas de hoy.';
  }
  if (ahora.difference(d) > const Duration(hours: 3)) {
    return 'Esta lista tiene más de 3 horas: actualízala para ver las salidas autorizadas después.';
  }
  return null;
}

/// Quién recoge, por su documento (null si no está autorizado).
Json? verificar(Json alumno, String documento) {
  final d = documento.trim().toUpperCase();
  return lista(alumno['pueden_recoger']).where((p) => '${p['numero_documento']}'.toUpperCase() == d).firstOrNull;
}

/// El alumno de la ruta con ese carné (o con ese DNI, comparando su hash SHA-256); null si no es de la ruta.
Json? buscarEnRuta(List<Json> alumnos, String codigo, [String? hashDocumento]) {
  final c = codigo.trim().toUpperCase();
  if (c.isEmpty) return null;
  return alumnos.where((a) => '${a['codigo_carne'] ?? ''}'.toUpperCase() == c || (hashDocumento != null && a['documento_hash'] == hashDocumento)).firstOrNull;
}
