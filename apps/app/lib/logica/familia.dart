// Familia (F2): el resumen del inicio (GET /app/familia), formatos de fechas y montos, y la lógica sin
// interfaz de pagos, académico y servicios. Portado de inicioFamiliaLogica.ts y las lógicas de cada
// servicio de la app de React Native, con sus mismas pruebas.

import 'json.dart';
import 'navegacion.dart' show Tono;

// ── Lectura de números y fechas de la API.

/// Monto o número que puede llegar como número o como texto («120.00» de PostgreSQL).
double numero(Object? v) => switch (v) {
  num n => n.toDouble(),
  String s => double.tryParse(s) ?? 0,
  _ => 0,
};

int? entero(Object? v) => switch (v) {
  int n => n,
  num n => n.toInt(),
  String s => int.tryParse(s),
  _ => null,
};

/// Fechas de la API: PostgreSQL las entrega como «2026-11-19 14:43:00+00»; Dart las entiende tal cual.
DateTime leerFecha(String texto) => DateTime.parse(texto.trim());

const _meses = ['enero', 'febrero', 'marzo', 'abril', 'mayo', 'junio', 'julio', 'agosto', 'septiembre', 'octubre', 'noviembre', 'diciembre'];
const _dias = ['lunes', 'martes', 'miércoles', 'jueves', 'viernes', 'sábado', 'domingo'];

String _dos(int n) => n.toString().padLeft(2, '0');
String _mayuscula(String s) => s.isEmpty ? s : '${s[0].toUpperCase()}${s.substring(1)}';

String soles(num n) => 'S/ ${n.toStringAsFixed(2)}';

/// Fecha local del teléfono en formato AAAA-MM-DD.
String hoyIso([DateTime? ahora]) {
  final a = ahora ?? DateTime.now();
  return '${a.year}-${_dos(a.month)}-${_dos(a.day)}';
}

({int anio, int mes, int dia}) _partes(String iso) {
  final p = iso.substring(0, 10).split('-').map(int.parse).toList();
  return (anio: p[0], mes: p[1], dia: p[2]);
}

/// «30 de noviembre» (y el año si no es el actual).
String fechaLarga(String iso, [String? hoy]) {
  final f = _partes(iso);
  final texto = '${f.dia} de ${_meses[f.mes - 1]}';
  return f.anio == _partes(hoy ?? hoyIso()).anio ? texto : '$texto de ${f.anio}';
}

/// «Jueves, 26 de noviembre».
String fechaDeHoy([DateTime? ahora]) {
  final a = ahora ?? DateTime.now();
  return '${_mayuscula(_dias[a.weekday - 1])}, ${a.day} de ${_meses[a.month - 1]}';
}

/// «19/11» de una fecha AAAA-MM-DD.
String diaMes(String iso) {
  final f = _partes(iso);
  return '${_dos(f.dia)}/${_dos(f.mes)}';
}

/// «19/11/2026» de una fecha AAAA-MM-DD.
String fechaCorta(String iso) {
  final f = _partes(iso);
  return '${_dos(f.dia)}/${_dos(f.mes)}/${f.anio}';
}

/// Hora local «09:43» de una fecha con hora de la API.
String horaDe(String texto) {
  final d = leerFecha(texto).toLocal();
  return '${_dos(d.hour)}:${_dos(d.minute)}';
}

/// «19 nov · 09:43» de una fecha con hora de la API (comunicados, agenda).
String fechaHora(String texto) {
  final d = leerFecha(texto).toLocal();
  return '${d.day} ${_meses[d.month - 1].substring(0, 3)} · ${_dos(d.hour)}:${_dos(d.minute)}';
}

/// «Noviembre 2026».
String nombreMes(String mes) {
  final p = mes.split('-').map(int.parse).toList();
  return '${_mayuscula(_meses[p[1] - 1])} ${p[0]}';
}

/// Mes anterior o siguiente (AAAA-MM).
String moverMes(String mes, int delta) {
  final p = mes.split('-').map(int.parse).toList();
  final d = DateTime(p[0], p[1] + delta);
  return '${d.year}-${_dos(d.month)}';
}

int _diasEntre(String desde, String hasta) {
  final a = _partes(desde);
  final b = _partes(hasta);
  return DateTime.utc(b.anio, b.mes, b.dia).difference(DateTime.utc(a.anio, a.mes, a.dia)).inDays;
}

// ── Resumen de la familia (GET /app/familia).

class Proximo {
  const Proximo({required this.id, required this.descripcion, required this.vencimiento, required this.saldo, this.vencido = false});

  factory Proximo.desde(Json j) => Proximo(
    id: entero(j['id']) ?? 0,
    descripcion: j['descripcion'] as String? ?? '',
    vencimiento: j['vencimiento'] as String? ?? '',
    saldo: numero(j['saldo']),
    vencido: j['vencido'] == true,
  );

  final int id;
  final String descripcion;
  final String vencimiento;
  final double saldo;
  final bool vencido;
}

class Pension {
  const Pension({this.deudaVencida = 0, this.proximo, this.enLinea = true});

  factory Pension.desde(Json j) => Pension(
    deudaVencida: numero(j['deuda_vencida']),
    proximo: j['proximo'] is Map ? Proximo.desde(mapa(j['proximo'])) : null,
    enLinea: j['en_linea'] != false,
  );

  final double deudaVencida;
  final Proximo? proximo;

  /// El colegio tiene una pasarela que funciona; si no, se paga en el colegio y aquí solo se ve la deuda.
  final bool enLinea;
}

typedef AsistenciaHoy = ({String estado, String? hora});

class NotaReciente {
  const NotaReciente({required this.id, required this.area, required this.actividad, required this.valor, required this.docente});

  factory NotaReciente.desde(Json j) => NotaReciente(
    id: entero(j['id']) ?? 0,
    area: j['area'] as String? ?? '',
    actividad: j['actividad'] as String? ?? '',
    valor: '${j['valor'] ?? ''}',
    docente: j['docente'] as String? ?? '',
  );

  final int id;
  final String area;
  final String actividad;
  final String valor;
  final String docente;
}

class Comunicado {
  const Comunicado({
    required this.id,
    required this.titulo,
    required this.contenido,
    required this.enviadoAt,
    this.requiereConfirmacion = false,
    this.confirmadoAt,
    this.leidoAt,
    this.alumno,
    this.alumnoId,
  });

  factory Comunicado.desde(Json j) => Comunicado(
    id: entero(j['id']) ?? 0,
    titulo: j['titulo'] as String? ?? '',
    contenido: j['contenido'] as String? ?? '',
    enviadoAt: j['enviado_at'] as String? ?? '',
    requiereConfirmacion: j['requiere_confirmacion'] == true,
    confirmadoAt: j['confirmado_at'] as String?,
    leidoAt: j['leido_at'] as String?,
    alumno: j['alumno'] as String?,
    alumnoId: entero(j['alumno_id']),
  );

  final int id;
  final String titulo;
  final String contenido;
  final String enviadoAt;
  final bool requiereConfirmacion;
  final String? confirmadoAt;
  final String? leidoAt;
  final String? alumno;
  final int? alumnoId;
}

class Hijo {
  const Hijo({
    required this.id,
    required this.nombres,
    required this.apellidos,
    this.seccion,
    this.anio,
    this.matricula,
    this.tieneFoto = false,
    this.pension,
    this.asistenciaHoy,
    this.tieneAsistencia = false,
    this.origenAsistencia,
    this.porcentajeMes,
    this.diaDeClases = true,
    this.notasRecientes = const [],
    this.libreta,
    this.tareasPendientes = 0,
    this.comunicado,
    this.comunicadosSinLeer = 0,
  });

  factory Hijo.desde(Json j) {
    final asistencia = j['asistencia'] is Map ? mapa(j['asistencia']) : null;
    final hoy = asistencia?['hoy'] is Map ? mapa(asistencia!['hoy']) : null;
    final libreta = j['libreta'] is Map ? mapa(j['libreta']) : null;
    return Hijo(
      id: entero(j['id']) ?? 0,
      nombres: j['nombres'] as String? ?? '',
      apellidos: j['apellidos'] as String? ?? '',
      seccion: j['seccion'] as String?,
      anio: entero(j['anio']),
      matricula: j['matricula'] as String?,
      tieneFoto: j['tiene_foto'] == true,
      pension: j['pension'] is Map ? Pension.desde(mapa(j['pension'])) : null,
      tieneAsistencia: asistencia != null,
      asistenciaHoy: hoy == null ? null : (estado: '${hoy['estado'] ?? ''}', hora: hoy['hora'] as String?),
      origenAsistencia: hoy?['origen'] as String?,
      porcentajeMes: asistencia?['porcentaje_mes'] == null ? null : numero(asistencia!['porcentaje_mes']),
      diaDeClases: asistencia?['dia_de_clases'] != false,
      notasRecientes: lista(j['notas_recientes']).map(NotaReciente.desde).toList(),
      libreta: libreta == null ? null : (id: entero(libreta['id']) ?? 0, periodo: '${libreta['periodo'] ?? ''}'),
      tareasPendientes: entero(j['tareas_pendientes']) ?? 0,
      comunicado: j['comunicado'] is Map ? Comunicado.desde(mapa(j['comunicado'])) : null,
      comunicadosSinLeer: entero(j['comunicados_sin_leer']) ?? 0,
    );
  }

  final int id;
  final String nombres;
  final String apellidos;
  final String? seccion;
  final int? anio;
  final String? matricula;
  final bool tieneFoto;
  final Pension? pension;
  final AsistenciaHoy? asistenciaHoy;

  /// El colegio lleva asistencia (si no, no se muestra la tarjeta).
  final bool tieneAsistencia;

  /// Cómo se registró hoy: «qr» (carné en la puerta), «movil», «web» u «offline» (lista del docente).
  final String? origenAsistencia;
  final double? porcentajeMes;

  /// Hoy hay clases (sábado, domingo, feriado o fuera del año escolar: no).
  final bool diaDeClases;
  final List<NotaReciente> notasRecientes;
  final ({int id, String periodo})? libreta;
  final int tareasPendientes;
  final Comunicado? comunicado;
  final int comunicadosSinLeer;
}

class ResumenFamilia {
  const ResumenFamilia({this.hijos = const [], this.comunicadosSinLeer = 0, this.modulos = const []});

  factory ResumenFamilia.desde(Json j) => ResumenFamilia(
    hijos: lista(j['hijos']).map(Hijo.desde).toList(),
    comunicadosSinLeer: entero(j['comunicados_sin_leer']) ?? 0,
    modulos: textos(j['modulos']),
  );

  final List<Hijo> hijos;
  final int comunicadosSinLeer;
  final List<String> modulos;
}

// ── Inicio.

typedef Estado = ({String texto, Tono tono});

/// Etiqueta de la pensión: vencida, vence pronto (7 días o menos) o al día.
Estado estadoPension(Pension? p, [String? hoy]) {
  final proximo = p?.proximo;
  if (p == null || proximo == null) return (texto: 'Sin pagos pendientes', tono: Tono.bien);
  if (proximo.vencido || p.deudaVencida > 0) return (texto: 'Vencido', tono: Tono.mal);
  final faltan = _diasEntre(hoy ?? hoyIso(), proximo.vencimiento);
  if (faltan <= 7) {
    return (texto: faltan <= 0 ? 'Vence hoy' : 'Vence en $faltan ${faltan == 1 ? 'día' : 'días'}', tono: Tono.atencion);
  }
  return (texto: 'Al día', tono: Tono.bien);
}

/// Asistencia de hoy en palabras. Sin registro: aún no marca, salvo que hoy no haya clases.
({String texto, String detalle, Tono tono}) estadoAsistencia(AsistenciaHoy? hoy, {bool diaDeClases = true}) {
  if (hoy == null && !diaDeClases) return (texto: 'Sin clases', detalle: 'Hoy no hay clases.', tono: Tono.neutro);
  if (hoy == null) return (texto: 'Sin registro', detalle: 'Aún no marca su ingreso hoy.', tono: Tono.neutro);
  final hora = hoy.hora != null ? '${hoy.hora} h' : '';
  return switch (hoy.estado) {
    'P' => (texto: 'Presente', detalle: hora.isNotEmpty ? 'Ingresó a las $hora, a tiempo.' : 'Asistió hoy.', tono: Tono.bien),
    'T' => (texto: 'Tardanza', detalle: hora.isNotEmpty ? 'Ingresó a las $hora.' : 'Llegó tarde hoy.', tono: Tono.atencion),
    'J' => (texto: 'Justificada', detalle: 'La falta de hoy está justificada.', tono: Tono.neutro),
    _ => (texto: 'Falta', detalle: 'No asistió hoy. Puedes justificarla en Académico.', tono: Tono.mal),
  };
}

/// Color de una nota: AD/A o 14+ bien, B o 11–13 atención, C o menos de 11 mal.
Tono tonoNota(String valor) {
  final v = valor.trim().toUpperCase();
  if (v == 'AD' || v == 'A') return Tono.bien;
  if (v == 'B') return Tono.atencion;
  if (v == 'C') return Tono.mal;
  final n = double.tryParse(v);
  if (n == null) return Tono.neutro;
  return n >= 14 ? Tono.bien : (n >= 11 ? Tono.atencion : Tono.mal);
}

/// Dónde se registró la asistencia de hoy, en palabras de la familia.
String lugarRegistro(String? origen) => switch (origen) {
  'qr' => 'Puerta, con el carné',
  'movil' || 'offline' => 'Lista del docente',
  'web' => 'Registro del colegio',
  _ => 'Colegio',
};

/// Nivel de logro de la nota (escala del Minedu): AD destacado, A esperado, B en proceso, C en inicio.
String? nivelNota(String valor) {
  final v = valor.trim().toUpperCase();
  final n = double.tryParse(v);
  if (n != null) {
    if (n >= 18) return 'Destacado';
    if (n >= 14) return 'Esperado';
    return n >= 11 ? 'En proceso' : 'En inicio';
  }
  return const {'AD': 'Destacado', 'A': 'Esperado', 'B': 'En proceso', 'C': 'En inicio'}[v];
}

String nombreCorto(String nombres, String apellidos) => '${nombres.trim().split(RegExp(r'\s+')).first} ${apellidos.trim().split(RegExp(r'\s+')).first}'.trim();

/// El hijo guardado si sigue en la lista; si no, el primero.
T? hijoElegido<T>(List<T> hijos, int? guardado, int Function(T) id) {
  for (final h in hijos) {
    if (id(h) == guardado) return h;
  }
  return hijos.isEmpty ? null : hijos.first;
}

// ── Académico.

typedef Dia = ({int dia, String? estado});

/// Semanas del mes (lunes a domingo) con el estado de cada día; null fuera del mes.
List<List<Dia?>> calendarioMes(String mes, List<({String fecha, String estado})> dias) {
  final p = mes.split('-').map(int.parse).toList();
  final primero = DateTime(p[0], p[1]);
  final total = DateTime(p[0], p[1] + 1, 0).day;
  final desfase = primero.weekday - 1; // lunes = 0
  final estados = {for (final d in dias) _partes(d.fecha).dia: d.estado};
  final celdas = <Dia?>[for (var i = 0; i < desfase; i++) null, for (var d = 1; d <= total; d++) (dia: d, estado: estados[d])];
  while (celdas.length % 7 != 0) {
    celdas.add(null);
  }
  return [for (var i = 0; i < celdas.length; i += 7) celdas.sublist(i, i + 7)];
}

class Bloque {
  const Bloque({required this.id, required this.orden, required this.inicio, required this.fin, this.recreo = false});
  final int id;
  final int orden;
  final String inicio;
  final String fin;
  final bool recreo;
}

class Celda {
  const Celda({required this.dia, required this.bloque, required this.area, required this.docente, this.ambiente});
  final int dia;
  final int bloque;
  final String area;
  final String docente;
  final String? ambiente;
}

class Horario {
  const Horario({required this.titulo, this.modoDocente = false, required this.dias, required this.bloques, required this.celdas});

  factory Horario.desde(Json j) => Horario(
    titulo: j['titulo'] as String? ?? 'Horario',
    modoDocente: j['modo'] == 'docente',
    dias: mapa(j['dias']).map((k, v) => MapEntry(int.tryParse(k) ?? 0, '$v')),
    bloques: [
      for (final b in lista(j['bloques']))
        Bloque(
          id: entero(b['id']) ?? 0,
          orden: entero(b['orden']) ?? 0,
          inicio: '${b['hora_inicio'] ?? ''}',
          fin: '${b['hora_fin'] ?? ''}',
          recreo: b['es_recreo'] == true,
        ),
    ],
    celdas: [
      for (final c in lista(j['celdas']))
        Celda(
          dia: entero(c['dia_semana']) ?? 0,
          bloque: entero(c['bloque_horario_id']) ?? 0,
          area: '${c['area'] ?? ''}',
          docente: '${c['docente'] ?? ''}',
          ambiente: c['ambiente'] as String?,
        ),
    ],
  );

  final String titulo;

  /// El horario propio del docente (la columna «docente» trae la sección).
  final bool modoDocente;
  final Map<int, String> dias;
  final List<Bloque> bloques;
  final List<Celda> celdas;
}

typedef Clase = ({String inicio, String fin, String? area, String? docente, String? ambiente, bool recreo});

/// Clases de un día (1 = lunes) en orden, con los recreos. Un día sin clases queda vacío (sin recreos sueltos).
List<Clase> clasesDelDia(Horario h, int dia) {
  if (!h.celdas.any((x) => x.dia == dia)) return const [];
  final bloques = [...h.bloques]..sort((a, b) => a.orden.compareTo(b.orden));
  return [
    for (final b in bloques)
      if (h.celdas.where((x) => x.dia == dia && x.bloque == b.id).firstOrNull case final c when b.recreo || c != null)
        (inicio: b.inicio, fin: b.fin, area: c?.area, docente: c?.docente, ambiente: c?.ambiente, recreo: b.recreo),
  ];
}

/// Día del horario que se muestra primero: hoy si el horario lo tiene; si no (fin de semana), el siguiente día
/// del horario (el sábado y el domingo, el lunes).
int diaInicialHorario(Iterable<int> dias, [DateTime? ahora]) {
  final d = (ahora ?? DateTime.now()).weekday;
  final orden = dias.toList()..sort();
  if (orden.isEmpty) return d;
  return orden.contains(d) ? d : orden.firstWhere((x) => x > d, orElse: () => orden.first);
}

/// Fecha válida AAAA-MM-DD (lo que acepta la API).
bool fechaValida(String f) => RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(f) && DateTime.tryParse(f) != null;

// ── Servicios.

/// DNI (8 dígitos) o carné de extranjería (9 a 12 letras o números).
bool documentoValido(String doc) => RegExp(r'^(\d{8}|[A-Z0-9]{9,12})$').hasMatch(doc.replaceAll(RegExp(r'\s+'), '').toUpperCase());

/// Hora HH:MM de 24 horas.
bool horaValida(String hora) => RegExp(r'^([01]\d|2[0-3]):[0-5]\d$').hasMatch(hora);

/// Primero lo que falta firmar; lo ya respondido o vencido va aparte.
({List<T> pendientes, List<T> resueltas}) separarPendientes<T>(List<T> lista, String Function(T) estado) =>
    (pendientes: lista.where((a) => estado(a) == 'pendiente').toList(), resueltas: lista.where((a) => estado(a) != 'pendiente').toList());

/// Total del carrito con los precios del catálogo (ignora productos que ya no están).
double totalCarrito(Map<int, double> precios, Map<int, int> carrito) {
  var total = 0.0;
  carrito.forEach((id, n) => total += (precios[id] ?? 0) * n);
  return (total * 100).round() / 100;
}

typedef Requisito = ({int id, String descripcion, bool obligatorio});

/// Requisitos obligatorios que faltan adjuntar: el trámite no se envía hasta tenerlos.
List<String> requisitosFaltantes(List<Requisito>? requisitos, Set<int> adjuntos) => [
  for (final r in requisitos ?? const <Requisito>[])
    if (r.obligatorio && !adjuntos.contains(r.id)) r.descripcion,
];

/// «350 m» o «2.4 km».
String distanciaLegible(num metros) => metros >= 1000 ? '${(metros / 1000).toStringAsFixed(1)} km' : '${metros.round()} m';

/// Texto de la llegada estimada para la familia.
String textoLlegada(num? distanciaM, int? minutos) {
  if (distanciaM != null && distanciaM <= 150) return 'Está llegando a tu paradero';
  if (minutos == null) return 'En camino';
  if (minutos <= 1) return 'Llega en menos de 2 min';
  return 'Llega en unos $minutos min';
}

/// Más de 3 min sin recibir la posición de la unidad: se avisa que el mapa puede estar atrasado.
bool senalVieja(String? posicionAt, [DateTime? ahora]) {
  if (posicionAt == null) return true;
  return (ahora ?? DateTime.now()).difference(leerFecha(posicionAt)) > const Duration(minutes: 3);
}

typedef Punto = ({double latitud, double longitud});

/// Puntos del camino reducidos para dibujarlos (como mucho [max], siempre con el primero y el último).
List<Punto> reducirTrazo(List<Punto> puntos, [int max = 20]) {
  if (puntos.length <= max) return puntos;
  final paso = (puntos.length - 1) / (max - 1);
  return [for (var i = 0; i < max; i++) puntos[(i * paso).round()]];
}
