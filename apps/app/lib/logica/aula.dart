// Alumno y docente (F3): resúmenes de GET /app/alumno y /app/docente, y las reglas sin interfaz del aula
// (plazo de la tarea, preguntas sin responder, escala de notas, clase en curso). Portado de aulaLogica.ts y
// aulaAppLogica.ts de la app de React Native, con sus mismas pruebas.

import 'familia.dart';
import 'json.dart';

/// «Buenos días» hasta las 12, «Buenas tardes» hasta las 19 y luego «Buenas noches».
String saludo([DateTime? ahora]) {
  final h = (ahora ?? DateTime.now()).hour;
  return h < 12 ? 'Buenos días' : (h < 19 ? 'Buenas tardes' : 'Buenas noches');
}

/// Notas que se eligen con un toque (escala literal); la vigesimal se escribe (00 a 20).
List<String>? notasDeEscala(String escala) => escala == 'vigesimal' ? null : const ['AD', 'A', 'B', 'C'];

bool notaValida(String nota, String escala) {
  final n = nota.trim().toUpperCase();
  return escala == 'vigesimal' ? RegExp(r'^(0?\d|1\d|20)$').hasMatch(n) : const ['AD', 'A', 'B', 'C'].contains(n);
}

int _minutos(String hhmm) {
  final p = hhmm.split(':').map(int.parse).toList();
  return p[0] * 60 + p[1];
}

/// Índice de la clase que está en curso ahora (o -1).
int claseEnCurso(List<({String inicio, String fin})> clases, [DateTime? ahora]) {
  final a = ahora ?? DateTime.now();
  final actual = a.hour * 60 + a.minute;
  return clases.indexWhere((c) => actual >= _minutos(c.inicio) && actual < _minutos(c.fin));
}

/// «1 pendiente», «3 pendientes».
String pendientes(int n) => n == 1 ? '1 pendiente' : '$n pendientes';

/// Texto del plazo de una tarea («vence hoy 18:00», «venció»).
String plazo(String venceIso, [DateTime? ahora]) {
  final a = ahora ?? DateTime.now();
  final v = leerFecha(venceIso).toLocal();
  if (v.isBefore(a)) return 'venció';
  String dos(int n) => n.toString().padLeft(2, '0');
  final hora = '${dos(v.hour)}:${dos(v.minute)}';
  final mismoDia = v.year == a.year && v.month == a.month && v.day == a.day;
  return mismoDia ? 'vence hoy $hora' : 'vence el ${dos(v.day)}/${dos(v.month)} $hora';
}

/// El cuestionario está completo cuando cada pregunta tiene respuesta (relacionar: todos los pares).
int faltanRespuestas(List<Json> preguntas, Map<int, Object?> respuestas) => preguntas.where((p) {
  final r = respuestas[entero(p['id'])];
  if (p['tipo'] == 'relacionar') {
    final izquierda = mapa(p['opciones'])['izquierda'];
    final total = izquierda is List ? izquierda.length : 0;
    return r is! Map || [for (var i = 0; i < total; i++) i].any((i) => r[i] == null);
  }
  return r == null || (r is String && r.trim().isEmpty);
}).length;

// ── Alumno.

class ResumenAlumno {
  const ResumenAlumno({
    this.alumno,
    this.tareas = const [],
    this.cuestionarios = const [],
    this.prestamos = const [],
    this.notas = const [],
    this.modulos = const [],
  });

  factory ResumenAlumno.desde(Json j) {
    final a = j['alumno'] is Map ? mapa(j['alumno']) : null;
    final pendientes = mapa(j['pendientes']);
    return ResumenAlumno(
      alumno: a == null
          ? null
          : Hijo(
              id: entero(a['id']) ?? 0,
              nombres: '${a['nombres'] ?? ''}',
              apellidos: '${a['apellidos'] ?? ''}',
              seccion: a['seccion'] as String?,
              tieneFoto: a['tiene_foto'] == true,
            ),
      tareas: lista(pendientes['tareas']),
      cuestionarios: lista(pendientes['cuestionarios']),
      prestamos: lista(j['prestamos']),
      notas: lista(j['notas_recientes']).map(NotaReciente.desde).toList(),
      modulos: textos(j['modulos']),
    );
  }

  /// Datos del alumno (null si la cuenta aún no tiene matrícula).
  final Hijo? alumno;
  final List<Json> tareas;
  final List<Json> cuestionarios;
  final List<Json> prestamos;
  final List<NotaReciente> notas;
  final List<String> modulos;
}

// ── Docente.

typedef ClaseHoy = ({String inicio, String fin, String area, int seccionId, String seccion, String? ambiente});
typedef SeccionDocente = ({int id, String nombre, bool tomada});

class ResumenDocente {
  const ResumenDocente({
    this.nombres,
    this.clases = const [],
    this.secciones = const [],
    this.tutorDe = const [],
    this.porRevisar = 0,
    this.modulos = const [],
    this.diaDeClases = true,
  });

  factory ResumenDocente.desde(Json j) => ResumenDocente(
    nombres: mapa(j['docente'])['nombres'] as String?,
    clases: [
      for (final c in lista(j['clases_hoy']))
        (
          inicio: '${c['inicio']}',
          fin: '${c['fin']}',
          area: '${c['area'] ?? ''}',
          seccionId: entero(c['seccion_id']) ?? 0,
          seccion: '${c['seccion'] ?? ''}',
          ambiente: c['ambiente'] as String?,
        ),
    ],
    secciones: [for (final s in lista(j['secciones'])) (id: entero(s['id']) ?? 0, nombre: '${s['nombre'] ?? ''}', tomada: s['asistencia_tomada'] == true)],
    tutorDe: textos(j['tutor_de']),
    porRevisar: entero(j['por_revisar']) ?? 0,
    modulos: textos(j['modulos']),
    // Un servidor anterior no lo manda: se asume día de clases, como antes.
    diaDeClases: j['dia_de_clases'] != false,
  );

  final String? nombres;
  final List<ClaseHoy> clases;
  final List<SeccionDocente> secciones;
  final List<String> tutorDe;
  final int porRevisar;
  final List<String> modulos;

  /// Hoy hay clases (no es fin de semana, feriado ni vacaciones fuera del año escolar).
  final bool diaDeClases;
}

/// Secciones de hoy sin asistencia tomada (para el aviso del inicio del docente). Sin clases hoy, ninguna.
List<SeccionDocente> asistenciaPendiente(List<SeccionDocente> secciones, List<ClaseHoy> clases, {bool diaDeClases = true}) {
  if (!diaDeClases) return const [];
  final conClaseHoy = {for (final c in clases) c.seccionId};
  return secciones.where((s) => !s.tomada && (conClaseHoy.isEmpty || conClaseHoy.contains(s.id))).toList();
}

/// Estado de la asistencia de un alumno al tocarlo: P → T → F → P.
String siguienteEstado(String e) => switch (e) {
  'P' => 'T',
  'T' => 'F',
  _ => 'P',
};
