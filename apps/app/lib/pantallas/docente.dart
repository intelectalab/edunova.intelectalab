import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../logica/aula.dart';
import '../logica/familia.dart';
import '../logica/json.dart';
import '../logica/marca.dart' show iniciales;
import '../logica/navegacion.dart';
import '../nucleo/api.dart';
import '../nucleo/aula.dart';
import '../nucleo/familia.dart';
import '../nucleo/sesion.dart';
import '../tema/paleta.dart';
import '../widgets/comunes.dart';
import 'aula.dart' show EntrarMoodle;
import 'familia/academico.dart' show HorarioDe;
import 'familia/piezas.dart';
import 'mensajes.dart' show AccesoMensajes;
import 'operacion.dart' show BarraConexion, EstadoConexion, TomarAsistencia;

// App del docente (MOB-03): inicio con las clases de hoy, tomar asistencia, revisar entregas del aula con
// nota y comentario, y conducta con aviso a la familia.

void _tomarAsistencia(WidgetRef ref, int seccion) {
  ref.read(seccionAsistenciaProvider.notifier).fijar(seccion);
  ref.read(pestanaProvider.notifier).abrir(Pestana.asistencia);
}

class InicioDocente extends ConsumerStatefulWidget {
  const InicioDocente({super.key});

  @override
  ConsumerState<InicioDocente> createState() => _InicioDocenteState();
}

class _InicioDocenteState extends ConsumerState<InicioDocente> {
  var _verHorario = false;

  @override
  Widget build(BuildContext context) {
    final tema = ref.watch(temaProvider);
    final c = tema.c;
    final r = ref.watch(docenteProvider);
    final datos = r.value;
    final modulos = ref.watch(sesionProvider).colegio?.modulos;
    final enCurso = datos == null ? -1 : claseEnCurso([for (final k in datos.clases) (inicio: k.inicio, fin: k.fin)]);
    final faltan = datos == null ? const <SeccionDocente>[] : asistenciaPendiente(datos.secciones, datos.clases, diaDeClases: datos.diaDeClases);
    return Pantalla(
      cabecera: CabeceraRol(subtitulo: ref.watch(vistaProvider).value?.bienvenida, conAvisos: false),
      alRecargar: ref.read(sesionProvider.notifier).refrescar,
      children: [
        if (r.hasError && datos == null)
          Hoja(
            children: [
              MensajeError(r.error is ErrorApi ? (r.error! as ErrorApi).mensaje : 'No se pudo cargar el inicio.'),
              BotonGrande(titulo: 'Reintentar', icono: Icons.refresh, alPulsar: () => ref.invalidate(docenteProvider)),
            ],
          ),
        if (datos == null && !r.hasError) const Vacio('Cargando…'),
        if (datos != null) ...[
          Hoja(
            children: [
              // Sin ficha de personal (docente que también es de oficina), el nombre de su cuenta.
              Text(
                '¡${saludo()}, ${(datos.nombres ?? ref.watch(sesionProvider).sesion?.usuario.nombres ?? '').split(' ').first}!'.replaceFirst(', !', '!'),
                style: tema.f(21, peso: FontWeight.w700),
              ),
              Text('${fechaDeHoy()}${datos.tutorDe.isNotEmpty ? ' · Tutor(a) de ${datos.tutorDe.join(', ')}' : ''}', style: tema.f(14, color: c.suave)),
            ],
          ),
          if (datos.modulos.contains('AUL'))
            Semantics(
              button: true,
              child: InkWell(
                borderRadius: BorderRadius.circular(18),
                onTap: () => ref.read(pestanaProvider.notifier).abrir(Pestana.revisar),
                child: Hoja(
                  children: [
                    Row(
                      spacing: 12,
                      children: [
                        Container(
                          width: 44,
                          height: 44,
                          decoration: BoxDecoration(
                            color: datos.porRevisar > 0 && !tema.acc.contraste ? tonos[Tono.atencion]!.fondo : c.suaveAcento,
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Icon(Icons.description_outlined, color: datos.porRevisar > 0 ? colorTono(tema, Tono.atencion) : c.acento),
                        ),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                datos.porRevisar > 0
                                    ? '${datos.porRevisar} ${datos.porRevisar == 1 ? 'entrega por revisar' : 'entregas por revisar'}'
                                    : 'Sin entregas por revisar',
                                style: tema.f(17, peso: FontWeight.w700),
                              ),
                              Text('Tareas del aula de todos tus cursos', style: tema.f(14, color: c.suave)),
                            ],
                          ),
                        ),
                        Icon(Icons.chevron_right, color: c.suave),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          if (usaMensajes(Grupo.docente, modulos)) const AccesoMensajes(),
          if (faltan.isNotEmpty && datos.modulos.contains('CAL'))
            Hoja(
              children: [
                Text(
                  'Asistencia de hoy por tomar: ${faltan.map((s) => s.nombre).join(', ')}',
                  style: tema.f(15, peso: FontWeight.w700, color: colorTono(tema, Tono.atencion)),
                ),
                BotonGrande(titulo: 'Tomar asistencia', icono: Icons.check_box_outlined, alPulsar: () => _tomarAsistencia(ref, faltan.first.id)),
              ],
            ),
          Hoja(
            children: [
              const TituloHoja(icono: Icons.schedule, titulo: 'Mis clases de hoy'),
              if (datos.clases.isEmpty) const Vacio('Hoy no tienes clases en el horario.'),
              for (final (i, k) in datos.clases.indexed)
                ClaseLinea(
                  inicio: k.inicio,
                  fin: k.fin,
                  titulo: k.area,
                  detalle: '${k.seccion}${k.ambiente != null ? ' · ${k.ambiente}' : ''}',
                  enCurso: i == enCurso,
                  pie: !datos.modulos.contains('CAL')
                      ? null
                      : datos.secciones.any((s) => s.id == k.seccionId && s.tomada)
                      ? Text(
                          'Asistencia tomada ✓',
                          style: tema.f(14, peso: FontWeight.w600, color: colorTono(tema, Tono.bien)),
                        )
                      : Enlace('Tomar asistencia', alPulsar: () => _tomarAsistencia(ref, k.seccionId)),
                ),
              Enlace(
                _verHorario ? 'Ocultar mi horario' : 'Ver mi horario de la semana',
                icono: _verHorario ? Icons.expand_less : Icons.expand_more,
                alPulsar: () => setState(() => _verHorario = !_verHorario),
              ),
            ],
          ),
          if (_verHorario) const HorarioDe(ruta: '/mi/horario', vacio: 'Aún no tienes horario publicado.'),
        ],
        const BannerAnuncio(),
        if (modulos?.contains('MDL') ?? false) const EntrarMoodle(),
      ],
    );
  }
}

// ── Asistencia (EDUN-94): la misma de operación, con la barra de conexión (sin señal se guarda en la cola).

class AsistenciaDocente extends ConsumerWidget {
  const AsistenciaDocente({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) => Pantalla(
    cabecera: const CabeceraRol(titulo: 'Asistencia', conAvisos: false),
    alRecargar: ref.read(sesionProvider.notifier).refrescar,
    children: const [BarraConexion(), TomarAsistencia(), EstadoConexion()],
  );
}

// ── Revisar: entregas del aula de todos mis cursos, con nota y comentario desde el celular.

class RevisarDocente extends ConsumerWidget {
  const RevisarDocente({super.key});

  static const ruta = '/aula/por-revisar';

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tema = ref.watch(temaProvider);
    final c = tema.c;
    return Pantalla(
      cabecera: const CabeceraRol(titulo: 'Por revisar', conAvisos: false),
      alRecargar: ref.read(sesionProvider.notifier).refrescar,
      children: [
        Consulta(
          ruta,
          alFallar: MensajeError.new,
          contenido: (datos) {
            final entregas = lista(mapa(datos)['data']);
            if (entregas.isEmpty) return const Hoja(children: [Vacio('¡Al día! No tienes entregas por revisar.')]);
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: 14,
              children: [
                for (final e in entregas)
                  Semantics(
                    button: true,
                    label: 'Revisar ${e['tarea']} de ${e['alumno']}',
                    child: InkWell(
                      borderRadius: BorderRadius.circular(18),
                      onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => RevisarEntrega(entrega: e))),
                      child: Hoja(
                        children: [
                          Wrap(
                            spacing: 6,
                            runSpacing: 6,
                            children: [Insignia('${e['curso']}', Tono.neutro), if (e['tardia'] == true) const Insignia('Tardía', Tono.atencion)],
                          ),
                          Text('${e['tarea']}', style: tema.f(16, peso: FontWeight.w700)),
                          Text('${e['alumno']}', style: tema.f(15)),
                          Text(
                            'Entregó el ${fechaHora('${e['entregado_at']}')}${e['tiene_archivo'] == true ? ' · con archivo' : ''}',
                            style: tema.f(13, color: c.suave),
                          ),
                        ],
                      ),
                    ),
                  ),
              ],
            );
          },
        ),
      ],
    );
  }
}

/// Pantalla para poner la nota y el comentario de una entrega; el alumno y su familia reciben el aviso.
class RevisarEntrega extends ConsumerStatefulWidget {
  const RevisarEntrega({super.key, required this.entrega});

  final Json entrega;

  @override
  ConsumerState<RevisarEntrega> createState() => _RevisarEntregaState();
}

class _RevisarEntregaState extends ConsumerState<RevisarEntrega> with Envio {
  var _nota = '';
  var _comentario = '';

  String get _base => '/aula/cursos/${widget.entrega['curso_id']}/tareas/${widget.entrega['tarea_id']}/entregas/${widget.entrega['alumno_id']}';

  @override
  Widget build(BuildContext context) {
    final tema = ref.watch(temaProvider);
    final c = tema.c;
    final e = widget.entrega;
    final escala = '${e['escala'] ?? 'literal'}';
    final opciones = notasDeEscala(escala);
    return Scaffold(
      backgroundColor: c.fondo,
      body: Pantalla(
        cabecera: Cabecera(titulo: 'Revisar entrega', alVolver: () => Navigator.of(context).pop()),
        children: [
          Hoja(
            children: [
              Align(alignment: Alignment.centerLeft, child: Insignia('${e['curso']}', Tono.neutro)),
              Text('${e['tarea']}', style: tema.f(18, peso: FontWeight.w700)),
              Text('${e['alumno']}', style: tema.f(16)),
              Text('Entregó el ${fechaHora('${e['entregado_at']}')}${e['tardia'] == true ? ' (tardía)' : ''}', style: tema.f(14, color: c.suave)),
              if (e['texto'] != null)
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(color: c.suaveAcento, borderRadius: BorderRadius.circular(10)),
                  child: Text('${e['texto']}', style: tema.f(15).copyWith(height: 1.4)),
                ),
              if (e['tiene_archivo'] == true)
                BotonBorde(
                  titulo: 'Ver archivo entregado',
                  icono: Icons.attach_file,
                  alPulsar: () => ejecutar(() async => abrirEnlace((await ref.read(clienteProvider).pedirMapa('$_base/archivo'))['url'] as String)),
                ),
            ],
          ),
          Hoja(
            children: [
              const TituloHoja(icono: Icons.workspace_premium_outlined, titulo: 'Nota'),
              if (opciones != null)
                Segmentos(
                  opciones: [for (final o in opciones) (o, o)],
                  valor: _nota,
                  alCambiar: (v) => setState(() {
                    _nota = v;
                    error = null;
                  }),
                )
              else
                Campo(
                  etiqueta: 'Nota de 0 a 20',
                  valor: _nota,
                  teclado: TextInputType.number,
                  alCambiar: (v) => setState(() {
                    _nota = v.replaceAll(RegExp(r'\D'), '');
                    error = null;
                  }),
                ),
              Campo(etiqueta: 'Comentario para el alumno (opcional)', valor: _comentario, lineas: 3, alCambiar: (v) => _comentario = v),
              if (error != null) MensajeError(error),
              BotonGrande(
                titulo: 'Guardar revisión',
                icono: Icons.check,
                cargando: enviando,
                alPulsar: () {
                  if (!notaValida(_nota, escala)) {
                    setState(() => error = opciones != null ? 'Elige la nota.' : 'La nota va de 0 a 20.');
                    return;
                  }
                  ejecutar(() async {
                    await ref
                        .read(clienteProvider)
                        .pedir(
                          '$_base/revision',
                          metodo: 'POST',
                          cuerpo: {'nota': _nota.trim().toUpperCase(), 'comentario': _comentario.trim().isEmpty ? null : _comentario.trim()},
                        );
                    ref
                      ..invalidate(consultaProvider(RevisarDocente.ruta))
                      ..invalidate(docenteProvider);
                    if (context.mounted) Navigator.of(context).pop();
                  });
                },
              ),
              Text('El alumno y su familia reciben un aviso con la nota.', style: tema.f(13, color: c.suave)),
            ],
          ),
        ],
      ),
    );
  }
}

// ── Conducta: méritos e incidencias de los alumnos de mis secciones.

class ConductaDocente extends ConsumerStatefulWidget {
  const ConductaDocente({super.key});

  @override
  ConsumerState<ConductaDocente> createState() => _ConductaDocenteState();
}

class _ConductaDocenteState extends ConsumerState<ConductaDocente> {
  int? _seccion;
  String? _ok;

  @override
  Widget build(BuildContext context) {
    final tema = ref.watch(temaProvider);
    final c = tema.c;
    return Pantalla(
      cabecera: const CabeceraRol(titulo: 'Conducta', conAvisos: false),
      alRecargar: ref.read(sesionProvider.notifier).refrescar,
      children: [
        Consulta(
          '/asistencia/secciones',
          alFallar: (m) => Hoja(children: [MensajeError(m)]),
          contenido: (datos) {
            final secciones = lista(mapa(datos)['data']);
            if (secciones.isEmpty) return const Hoja(children: [Vacio('No tienes secciones asignadas.')]);
            final seccion = _seccion ?? entero(secciones.first['id'])!;
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: 14,
              children: [
                Hoja(
                  children: [
                    Text('Registra un mérito o una incidencia. Si eliges avisar, la familia recibe una notificación.', style: tema.f(14, color: c.suave)),
                    if (secciones.length > 1)
                      Fichas(
                        opciones: [for (final s in secciones) (entero(s['id'])!, '${s['nombre']}')],
                        valor: seccion,
                        alElegir: (v) => setState(() => _seccion = v),
                      ),
                  ],
                ),
                if (_ok != null)
                  Hoja(
                    children: [
                      Text(
                        _ok!,
                        style: tema.f(15, peso: FontWeight.w600, color: colorTono(tema, Tono.bien)),
                      ),
                    ],
                  ),
                Consulta(
                  '/asistencia/secciones/$seccion?fecha=${hoyIso()}',
                  alFallar: (m) => MensajeError(m),
                  // Una sola lista (no una tarjeta por alumno), con las iniciales de cada uno.
                  contenido: (datos) => Hoja(
                    padding: const EdgeInsets.symmetric(vertical: 6),
                    children: [
                      Column(
                        children: [
                          for (final (i, a) in lista(mapa(datos)['alumnos']).indexed)
                            Semantics(
                              button: true,
                              label: 'Registrar conducta de ${a['nombre']}',
                              excludeSemantics: true,
                              child: InkWell(
                                onTap: () async {
                                  setState(() => _ok = null);
                                  final ok = await Navigator.of(context).push<String>(
                                    MaterialPageRoute(
                                      builder: (_) => RegistrarConducta(id: entero(a['id'])!, nombre: '${a['nombre']}'),
                                    ),
                                  );
                                  if (ok != null) setState(() => _ok = ok);
                                },
                                child: Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                                  decoration: BoxDecoration(
                                    border: i == 0 ? null : Border(top: BorderSide(color: c.borde)),
                                  ),
                                  child: Row(
                                    spacing: 12,
                                    children: [
                                      CircleAvatar(
                                        radius: 18,
                                        backgroundColor: c.acento.withAlpha(0x1A),
                                        child: Text(
                                          iniciales('${a['nombre']}'.split(', ').reversed.join(' ')),
                                          style: tema.f(13, peso: FontWeight.w700, color: c.acento),
                                        ),
                                      ),
                                      Expanded(child: Text('${a['nombre']}', style: tema.f(16))),
                                      Icon(Icons.add_circle_outline, color: c.acento),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            );
          },
        ),
      ],
    );
  }
}

/// Mérito o incidencia de un alumno, con aviso a la familia (devuelve el texto de confirmación).
class RegistrarConducta extends ConsumerStatefulWidget {
  const RegistrarConducta({super.key, required this.id, required this.nombre});

  final int id;
  final String nombre;

  @override
  ConsumerState<RegistrarConducta> createState() => _RegistrarConductaState();
}

class _RegistrarConductaState extends ConsumerState<RegistrarConducta> with Envio {
  var _tipo = 'merito';
  var _gravedad = 'leve';
  var _detalle = '';
  var _avisar = true;

  @override
  Widget build(BuildContext context) {
    final tema = ref.watch(temaProvider);
    final c = tema.c;
    return Scaffold(
      backgroundColor: c.fondo,
      body: Pantalla(
        cabecera: Cabecera(titulo: widget.nombre, subtitulo: 'Conducta', alVolver: () => Navigator.of(context).pop()),
        children: [
          Hoja(
            children: [
              Segmentos(opciones: const [('merito', 'Mérito'), ('incidencia', 'Incidencia')], valor: _tipo, alCambiar: (v) => setState(() => _tipo = v)),
              if (_tipo == 'incidencia') ...[
                Text('Gravedad', style: tema.f(14, color: c.suave)),
                Segmentos(
                  opciones: const [('leve', 'Leve'), ('moderada', 'Moderada'), ('grave', 'Grave')],
                  valor: _gravedad,
                  alCambiar: (v) => setState(() => _gravedad = v),
                ),
              ],
              Campo(etiqueta: _tipo == 'merito' ? '¿Qué hizo bien?' : '¿Qué ocurrió?', valor: _detalle, lineas: 4, alCambiar: (v) => _detalle = v),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                value: _avisar,
                title: Text('Avisar a la familia', style: tema.f(16)),
                onChanged: (v) => setState(() => _avisar = v),
              ),
              if (error != null) MensajeError(error),
              BotonGrande(
                titulo: 'Registrar',
                icono: Icons.check,
                cargando: enviando,
                alPulsar: () {
                  if (_detalle.trim().length < 5) {
                    setState(() => error = 'Describe lo ocurrido (al menos 5 caracteres).');
                    return;
                  }
                  ejecutar(() async {
                    await ref
                        .read(clienteProvider)
                        .pedir(
                          '/tutoria/alumnos/${widget.id}/conducta',
                          metodo: 'POST',
                          cuerpo: {'tipo': _tipo, 'gravedad': _tipo == 'incidencia' ? _gravedad : null, 'detalle': _detalle.trim(), 'avisar_padre': _avisar},
                        );
                    if (context.mounted) {
                      Navigator.of(
                        context,
                      ).pop('${_tipo == 'merito' ? 'Mérito' : 'Incidencia'} registrado para ${widget.nombre}${_avisar ? '; la familia fue avisada' : ''}.');
                    }
                  });
                },
              ),
            ],
          ),
        ],
      ),
    );
  }
}
