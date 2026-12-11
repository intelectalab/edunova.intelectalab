// Mensajes en la app (S38, COM-H03): la familia conversa con el tutor, los docentes de sus hijos y dirección;
// el docente responde desde el celular. Portado de mensajesLogica.ts con sus mismas pruebas.

import 'familia.dart';
import 'json.dart';

class Contacto {
  const Contacto({required this.rol, required this.userId, required this.nombre, this.curso});

  factory Contacto.desde(Json j) =>
      Contacto(rol: '${j['rol']}', userId: entero(j['user_id']) ?? 0, nombre: '${j['nombre'] ?? ''}', curso: j['curso'] as String?);

  /// «tutor», «docente» o «direccion».
  final String rol;
  final int userId;
  final String nombre;
  final String? curso;
}

class Mensaje {
  const Mensaje({
    required this.id,
    required this.contenido,
    required this.creadoAt,
    required this.entregarAt,
    this.autor = '',
    this.mio = false,
    this.leido = false,
    this.programado = false,
    this.archivoId,
    this.adjunto,
    this.esImagen = false,
  });

  factory Mensaje.desde(Json j) => Mensaje(
    id: entero(j['id']) ?? 0,
    contenido: '${j['contenido'] ?? ''}',
    creadoAt: '${j['created_at']}',
    entregarAt: '${j['entregar_at'] ?? j['created_at']}',
    autor: '${j['autor'] ?? ''}',
    mio: j['mio'] == true,
    leido: j['leido'] == true,
    programado: j['programado'] == true,
    archivoId: entero(j['archivo_id']),
    adjunto: j['adjunto'] as String?,
    esImagen: j['es_imagen'] == true,
  );

  final int id;
  final String contenido;
  final String creadoAt;
  final String entregarAt;
  final String autor;
  final bool mio;
  final bool leido;
  final bool programado;
  final int? archivoId;
  final String? adjunto;
  final bool esImagen;

  /// Los propios se ordenan por cuándo se escribieron; los ajenos, por cuándo se entregaron.
  String get fecha => mio ? creadoAt : entregarAt;
}

typedef HorarioAtencion = ({String desde, String hasta, List<int> dias});

HorarioAtencion? horarioDesde(Object? v) {
  if (v is! Map) return null;
  final j = mapa(v);
  return (desde: '${j['desde'] ?? ''}', hasta: '${j['hasta'] ?? ''}', dias: [for (final d in j['dias'] is List ? j['dias'] as List : const []) entero(d) ?? 0]);
}

/// Cómo se presenta cada persona con la que la familia puede conversar.
({String titulo, String detalle}) etiquetaContacto(Contacto c) => switch (c.rol) {
  'tutor' => (titulo: c.nombre, detalle: 'Tutor(a) de la sección'),
  'direccion' => (titulo: c.nombre, detalle: 'Dirección'),
  _ => (titulo: c.nombre, detalle: c.curso != null ? 'Docente · ${c.curso}' : 'Docente'),
};

/// Lo que la API pide para iniciar una conversación con ese contacto (al docente se le nombra).
Map<String, Object> destinatario(Contacto c) => c.rol == 'docente' ? {'rol': 'docente', 'con': c.userId} : {'rol': c.rol};

int totalSinLeer(List<Json>? conversaciones) => (conversaciones ?? const []).fold(0, (n, c) => n + (entero(c['sin_leer']) ?? 0));

const _diasCortos = ['dom', 'lun', 'mar', 'mié', 'jue', 'vie', 'sáb'];
const _diasLargos = ['lunes', 'martes', 'miércoles', 'jueves', 'viernes', 'sábado', 'domingo'];
const _meses = ['enero', 'febrero', 'marzo', 'abril', 'mayo', 'junio', 'julio', 'agosto', 'septiembre', 'octubre', 'noviembre', 'diciembre'];

/// «lun a vie, 7:30 a 16:00» (los días que el colegio atiende mensajes).
String horarioTexto(HorarioAtencion? h) {
  if (h == null) return '';
  final dias = [...h.dias]..sort();
  final seguidos = dias.length > 1 && [for (var i = 1; i < dias.length; i++) dias[i] == dias[i - 1] + 1].every((x) => x);
  String nombre(int d) => _diasCortos[d % 7];
  final texto = seguidos ? '${nombre(dias.first)} a ${nombre(dias.last)}' : dias.map(nombre).join(', ');
  return '$texto, ${h.desde.replaceFirst(RegExp('^0'), '')} a ${h.hasta.replaceFirst(RegExp('^0'), '')}';
}

bool _mismoDia(DateTime a, DateTime b) => a.year == b.year && a.month == b.month && a.day == b.day;

/// «Hoy», «Ayer» o «jueves, 8 de abril», para separar los mensajes por día.
String nombreDia(DateTime fecha, DateTime hoy) {
  if (_mismoDia(fecha, hoy)) return 'Hoy';
  if (_mismoDia(fecha, DateTime(hoy.year, hoy.month, hoy.day - 1))) return 'Ayer';
  return '${_diasLargos[fecha.weekday - 1]}, ${fecha.day} de ${_meses[fecha.month - 1]}';
}

/// Los mensajes agrupados por día (hora del teléfono), en orden.
List<({String dia, List<Mensaje> mensajes})> agruparPorDia(List<Mensaje> mensajes, [DateTime? hoy]) {
  final h = (hoy ?? DateTime.now()).toLocal();
  final grupos = <({DateTime clave, String dia, List<Mensaje> mensajes})>[];
  for (final m in mensajes) {
    final f = leerFecha(m.fecha).toLocal();
    if (grupos.isNotEmpty && _mismoDia(grupos.last.clave, f)) {
      grupos.last.mensajes.add(m);
    } else {
      grupos.add((clave: f, dia: nombreDia(f, h), mensajes: [m]));
    }
  }
  return [for (final g in grupos) (dia: g.dia, mensajes: g.mensajes)];
}

/// Estado de un mensaje propio: programado (fuera del horario), leído o enviado.
String? estadoMensaje(Mensaje m) {
  if (!m.mio) return null;
  if (m.programado) {
    final f = leerFecha(m.entregarAt).toLocal();
    return 'Se entrega ${_diasCortos[f.weekday % 7]} ${horaDe(m.entregarAt)}';
  }
  return m.leido ? 'Leído' : 'Enviado';
}

/// Línea de la bandeja: el último mensaje, con «Tú:» si es propio.
String vistaPrevia(Json c) {
  final ultimo = c['ultimo'] as String?;
  if (ultimo == null || ultimo.isEmpty) return 'Sin mensajes';
  return '${c['ultimo_mio'] == true ? 'Tú: ' : ''}${ultimo.replaceAll(RegExp(r'\s+'), ' ').trim()}';
}

/// Validación del formulario de un mensaje nuevo.
String? errorNuevoMensaje({required Contacto? contacto, required String asunto, required String mensaje}) {
  if (contacto == null) return 'Elige con quién quieres conversar.';
  if (asunto.trim().isEmpty) return 'Escribe el asunto.';
  if (mensaje.trim().isEmpty) return 'Escribe el mensaje.';
  return null;
}
