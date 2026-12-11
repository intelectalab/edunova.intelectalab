import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';

import '../../logica/familia.dart';
import '../../logica/json.dart';
import '../../logica/navegacion.dart' show Tono;
import '../../nucleo/familia.dart';
import '../../nucleo/sesion.dart';
import '../../tema/paleta.dart';
import '../../widgets/comunes.dart';
import 'piezas.dart';

// Académico de la familia: notas del periodo y libretas, asistencia del mes en calendario y justificar
// inasistencias (EDUN-96), tareas del aula (EDUN-134) y horario.

class AcademicoFamilia extends ConsumerWidget {
  const AcademicoFamilia({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final hijo = ref.watch(hijoProvider);
    final seccion = ref.watch(seccionAcademicoProvider);
    final modulos = ref.watch(sesionProvider).colegio?.modulos;
    final opciones = [
      (SeccionAcademico.notas, 'Notas'),
      (SeccionAcademico.asistencia, 'Asistencia'),
      if (modulos == null || modulos.contains('AUL')) (SeccionAcademico.tareas, 'Tareas'),
      (SeccionAcademico.horario, 'Horario'),
    ];
    return Pantalla(
      cabecera: const CabeceraFamilia(titulo: 'Académico'),
      alRecargar: ref.read(sesionProvider.notifier).refrescar,
      children: [
        const SelectorHijo(compacto: true),
        Segmentos(opciones: opciones, valor: seccion, alCambiar: ref.read(seccionAcademicoProvider.notifier).elegir),
        if (hijo != null)
          ...switch (seccion) {
            SeccionAcademico.notas => [NotasPeriodo(key: ValueKey('n${hijo.id}'), alumnoId: hijo.id), Libretas(alumnoId: hijo.id)],
            SeccionAcademico.asistencia => [AsistenciaMes(key: ValueKey('a${hijo.id}'), alumnoId: hijo.id), Justificar(alumnoId: hijo.id)],
            SeccionAcademico.tareas => [TareasHijo(alumnoId: hijo.id)],
            SeccionAcademico.horario => [HorarioDe(ruta: '/familia/horario?alumno_id=${hijo.id}', vacio: 'Aún no hay horario publicado para su sección.')],
          },
      ],
    );
  }
}

/// Notas de las actividades del periodo por curso, con el periodo a elegir.
class NotasPeriodo extends ConsumerStatefulWidget {
  const NotasPeriodo({super.key, required this.alumnoId});

  final int alumnoId;

  @override
  ConsumerState<NotasPeriodo> createState() => _NotasPeriodoState();
}

class _NotasPeriodoState extends ConsumerState<NotasPeriodo> {
  int? _periodo;

  @override
  Widget build(BuildContext context) {
    final tema = ref.watch(temaProvider);
    final c = tema.c;
    final ruta = '/familia/notas-periodo?alumno_id=${widget.alumnoId}${_periodo != null ? '&periodo_id=$_periodo' : ''}';
    return Hoja(
      children: [
        const TituloHoja(icono: Icons.chrome_reader_mode_outlined, titulo: 'Notas del periodo'),
        Consulta(
          ruta,
          alFallar: MensajeError.new,
          contenido: (datos) {
            final j = mapa(datos);
            final periodos = lista(j['periodos']);
            final cursos = lista(j['cursos']);
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: 10,
              children: [
                if (periodos.length > 1)
                  Segmentos(
                    opciones: [for (final p in periodos) (entero(p['id']), '${p['nombre']}')],
                    valor: entero(mapa(j['periodo'])['id']),
                    alCambiar: (v) => setState(() => _periodo = v),
                  ),
                if (cursos.isEmpty) const Vacio('Aún no hay notas registradas en este periodo.'),
                for (final k in cursos)
                  Fila(
                    children: [
                      Text('${k['area']}', style: tema.f(16, peso: FontWeight.w700)),
                      Text('Prof. ${k['docente']}', style: tema.f(13, color: c.suave)),
                      for (final n in lista(k['notas']))
                        Padding(
                          padding: const EdgeInsets.only(top: 4),
                          child: Row(
                            spacing: 10,
                            children: [
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text('${n['actividad']}', style: tema.f(15)),
                                    if (n['comentario'] != null) Text('${n['comentario']}', style: tema.f(13, color: c.suave)),
                                  ],
                                ),
                              ),
                              Insignia('${n['valor']}', tonoNota('${n['valor']}')),
                            ],
                          ),
                        ),
                    ],
                  ),
              ],
            );
          },
        ),
      ],
    );
  }
}

/// EDUN-100 · Libreta del último periodo publicado, por competencias, y su descarga.
class Libretas extends ConsumerStatefulWidget {
  const Libretas({super.key, required this.alumnoId, this.vacio = 'Las libretas aparecen aquí cuando el colegio las publica.'});

  final int alumnoId;
  final String vacio;

  @override
  ConsumerState<Libretas> createState() => _LibretasState();
}

class _LibretasState extends ConsumerState<Libretas> with Envio {
  @override
  Widget build(BuildContext context) {
    final tema = ref.watch(temaProvider);
    return Consulta(
      '/familia/notas',
      silencioso: true,
      contenido: (datos) {
        final hijos = lista(mapa(datos)['hijos']).where((h) => entero(h['alumno_id']) == widget.alumnoId).toList();
        final periodos = hijos.isEmpty ? <Json>[] : lista(hijos.first['periodos']);
        return Hoja(
          children: [
            const TituloHoja(icono: Icons.description_outlined, titulo: 'Notas y libretas'),
            if (periodos.isEmpty) Vacio(widget.vacio),
            if (periodos.isNotEmpty) ...[
              Text('${hijos.first['alumno']} · ${periodos.last['periodo']}', style: tema.f(16, peso: FontWeight.w700)),
              for (final a in lista(periodos.last['areas']))
                Text('${a['area']}: ${lista(a['competencias']).map((k) => k['valor'] ?? '—').join(' · ')}', style: tema.f(15)),
              BotonBorde(
                titulo: 'Descargar libreta',
                icono: Icons.download_outlined,
                alPulsar: () =>
                    ejecutar(() async => abrirEnlace((await ref.read(clienteProvider).pedirMapa('/familia/libretas/${periodos.last['id']}'))['url'] as String)),
              ),
            ],
            if (error != null) MensajeError(error),
          ],
        );
      },
    );
  }
}

const _tonoDia = {'P': Tono.bien, 'T': Tono.atencion, 'F': Tono.mal, 'J': Tono.neutro};
const _nombreEstado = {'P': 'Presente', 'T': 'Tardanza', 'F': 'Falta', 'J': 'Justificada'};

/// Asistencia del mes en calendario, con el resumen y las faltas y tardanzas.
class AsistenciaMes extends ConsumerStatefulWidget {
  const AsistenciaMes({super.key, required this.alumnoId});

  final int alumnoId;

  @override
  ConsumerState<AsistenciaMes> createState() => _AsistenciaMesState();
}

class _AsistenciaMesState extends ConsumerState<AsistenciaMes> {
  var _mes = hoyIso().substring(0, 7);

  @override
  Widget build(BuildContext context) {
    final tema = ref.watch(temaProvider);
    final c = tema.c;
    final esActual = _mes == hoyIso().substring(0, 7);
    return Hoja(
      children: [
        Row(
          children: [
            IconButton(
              tooltip: 'Mes anterior',
              onPressed: () => setState(() => _mes = moverMes(_mes, -1)),
              icon: Icon(Icons.chevron_left, color: c.acento),
            ),
            Expanded(
              child: Text(
                nombreMes(_mes),
                textAlign: TextAlign.center,
                style: tema.f(17, peso: FontWeight.w700),
              ),
            ),
            IconButton(
              tooltip: 'Mes siguiente',
              onPressed: esActual ? null : () => setState(() => _mes = moverMes(_mes, 1)),
              icon: Icon(Icons.chevron_right, color: esActual ? c.borde : c.acento),
            ),
          ],
        ),
        Consulta(
          '/familia/asistencia?alumno_id=${widget.alumnoId}&mes=$_mes',
          alFallar: MensajeError.new,
          contenido: (datos) {
            final j = mapa(datos);
            final dias = [for (final d in lista(j['dias'])) (fecha: '${d['fecha']}', estado: '${d['estado']}', hora: d['hora'] as String?)];
            final resumen = mapa(j['resumen']);
            final incidencias = dias.where((d) => d.estado != 'P').toList();
            final porcentaje = j['porcentaje'];
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: 12,
              children: [
                Row(
                  spacing: 8,
                  children: [
                    for (final k in ['P', 'T', 'F', 'J'])
                      Expanded(
                        child: Container(
                          padding: const EdgeInsets.symmetric(vertical: 8),
                          decoration: BoxDecoration(
                            color: tema.acc.contraste ? c.tarjeta : tonos[_tonoDia[k]]!.fondo,
                            borderRadius: BorderRadius.circular(10),
                            border: tema.acc.contraste ? Border.all(color: c.borde) : null,
                          ),
                          child: Column(
                            children: [
                              Text(
                                '${entero(resumen[k]) ?? 0}',
                                style: tema.f(20, peso: FontWeight.w800, color: colorTono(tema, _tonoDia[k]!)),
                              ),
                              Text(_nombreEstado[k]!, style: tema.f(12, color: colorTono(tema, _tonoDia[k]!))),
                            ],
                          ),
                        ),
                      ),
                  ],
                ),
                if (porcentaje != null)
                  Text.rich(
                    TextSpan(
                      text: 'Asistencia del mes: ',
                      children: [
                        TextSpan(
                          text: '${numero(porcentaje).round()} %',
                          style: const TextStyle(fontWeight: FontWeight.w700),
                        ),
                      ],
                    ),
                    style: tema.f(15),
                  ),
                _Calendario(mes: _mes, dias: [for (final d in dias) (fecha: d.fecha, estado: d.estado)]),
                if (incidencias.isNotEmpty) ...[
                  Text('Faltas y tardanzas', style: tema.f(15, peso: FontWeight.w700)),
                  for (final d in incidencias)
                    Row(
                      children: [
                        Expanded(child: Text(fechaLarga(d.fecha), style: tema.f(14))),
                        Text(
                          '${_nombreEstado[d.estado] ?? d.estado}${d.hora != null ? ' · ${d.hora}' : ''}',
                          style: tema.f(14, peso: FontWeight.w600, color: colorTono(tema, _tonoDia[d.estado] ?? Tono.neutro)),
                        ),
                      ],
                    ),
                ],
                if (dias.isEmpty) const Vacio('No hay registros de asistencia en este mes.'),
              ],
            );
          },
        ),
      ],
    );
  }
}

class _Calendario extends ConsumerWidget {
  const _Calendario({required this.mes, required this.dias});

  final String mes;
  final List<({String fecha, String estado})> dias;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tema = ref.watch(temaProvider);
    final c = tema.c;
    return Semantics(
      label: 'Calendario de asistencia de ${nombreMes(mes)}',
      child: ExcludeSemantics(
        child: Column(
          children: [
            Row(
              children: [
                for (final d in ['L', 'M', 'M', 'J', 'V', 'S', 'D'])
                  Expanded(
                    child: Text(
                      d,
                      textAlign: TextAlign.center,
                      style: tema.f(12, peso: FontWeight.w600, color: c.suave),
                    ),
                  ),
              ],
            ),
            for (final semana in calendarioMes(mes, dias))
              Row(
                children: [
                  for (final d in semana)
                    Expanded(
                      child: AspectRatio(
                        aspectRatio: 1,
                        child: Padding(
                          padding: const EdgeInsets.all(3),
                          child: d == null
                              ? null
                              : Container(
                                  alignment: Alignment.center,
                                  decoration: BoxDecoration(
                                    borderRadius: BorderRadius.circular(8),
                                    color: d.estado == null || tema.acc.contraste ? null : tonos[_tonoDia[d.estado] ?? Tono.neutro]!.fondo,
                                    border: d.estado != null && tema.acc.contraste ? Border.all(color: c.borde) : null,
                                  ),
                                  child: Text(
                                    '${d.dia}',
                                    style: tema.f(
                                      13,
                                      peso: d.estado != null ? FontWeight.w700 : FontWeight.w400,
                                      color: d.estado == null ? c.suave : colorTono(tema, _tonoDia[d.estado] ?? Tono.neutro),
                                    ),
                                  ),
                                ),
                        ),
                      ),
                    ),
                ],
              ),
          ],
        ),
      ),
    );
  }
}

const _estadoJustificacion = {'pendiente': ('En revisión del tutor', Tono.atencion), 'aceptada': ('Aceptada', Tono.bien), 'rechazada': ('Rechazada', Tono.mal)};

/// Foto del sustento o de un requisito (cámara o galería), reducida para enviarla con poca señal.
Future<XFile?> tomarFoto({required bool camara}) =>
    ImagePicker().pickImage(source: camara ? ImageSource.camera : ImageSource.gallery, imageQuality: 60, maxWidth: 1600);

/// EDUN-96 · La familia justifica una inasistencia: días, motivo y la foto del sustento. El tutor la
/// acepta o rechaza y llega el aviso.
class Justificar extends ConsumerStatefulWidget {
  const Justificar({super.key, required this.alumnoId});

  final int alumnoId;

  @override
  ConsumerState<Justificar> createState() => _JustificarState();
}

class _JustificarState extends ConsumerState<Justificar> with Envio {
  static const _ruta = '/familia/justificaciones';
  var _abierto = false;
  var _desde = hoyIso();
  var _hasta = hoyIso();
  var _motivo = '';
  XFile? _foto;
  String? _mensaje;
  var _formulario = 0;

  Future<void> _enviar() => ejecutar(() async {
    if (!fechaValida(_desde) || !fechaValida(_hasta)) {
      setState(() => error = 'Escribe las fechas como AAAA-MM-DD.');
      return;
    }
    final datos = FormData.fromMap({
      'alumno_id': '${widget.alumnoId}',
      'fecha_desde': _desde,
      'fecha_hasta': _hasta,
      'motivo': _motivo.trim(),
      if (_foto != null) 'sustento': await MultipartFile.fromFile(_foto!.path, filename: _foto!.name),
    });
    await ref.read(clienteProvider).pedir(_ruta, metodo: 'POST', cuerpo: datos);
    setState(() {
      _mensaje = 'Justificación enviada. El tutor la revisará y te avisaremos.';
      _abierto = false;
      _motivo = '';
      _foto = null;
      _formulario++;
    });
    ref.invalidate(consultaProvider(_ruta));
  });

  @override
  Widget build(BuildContext context) {
    final tema = ref.watch(temaProvider);
    final c = tema.c;
    return Hoja(
      key: ValueKey(_formulario),
      children: [
        const TituloHoja(icono: Icons.edit_note, titulo: 'Justificar una inasistencia'),
        if (!_abierto)
          BotonGrande(
            titulo: 'Nueva justificación',
            icono: Icons.add,
            alPulsar: () => setState(() {
              _abierto = true;
              _mensaje = null;
            }),
          )
        else ...[
          Row(
            spacing: 8,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Campo(etiqueta: 'Desde (AAAA-MM-DD)', valor: _desde, teclado: TextInputType.datetime, alCambiar: (v) => _desde = v.trim()),
              ),
              Expanded(
                child: Campo(etiqueta: 'Hasta', valor: _hasta, teclado: TextInputType.datetime, alCambiar: (v) => _hasta = v.trim()),
              ),
            ],
          ),
          Campo(
            etiqueta: 'Motivo',
            valor: _motivo,
            lineas: 2,
            pista: 'Ej.: fiebre, cita médica, viaje familiar',
            alCambiar: (v) => setState(() => _motivo = v),
          ),
          Text('Sustento (opcional pero recomendado): receta, constancia o certificado.', style: tema.f(14, color: c.suave)),
          Row(
            spacing: 8,
            children: [
              Expanded(
                child: BotonBorde(titulo: 'Tomar foto', icono: Icons.photo_camera_outlined, alPulsar: () => _elegirFoto(camara: true)),
              ),
              Expanded(
                child: BotonBorde(titulo: 'Galería', icono: Icons.photo_library_outlined, alPulsar: () => _elegirFoto(camara: false)),
              ),
            ],
          ),
          if (_foto != null) Text('✓ Foto adjunta: ${_foto!.name}', style: tema.f(14, color: colorTono(tema, Tono.bien))),
          BotonGrande(titulo: 'Enviar al tutor', cargando: enviando, alPulsar: _motivo.trim().length >= 5 ? _enviar : null),
          BotonBorde(titulo: 'Cancelar', color: c.suave, alPulsar: () => setState(() => _abierto = false)),
        ],
        if (_mensaje != null) Text(_mensaje!, style: tema.f(14, color: c.suave)),
        if (error != null) MensajeError(error),
        Consulta(
          _ruta,
          silencioso: true,
          contenido: (datos) => Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: 8,
            children: [
              for (final j in lista(mapa(datos)['data']).take(5))
                Fila(
                  children: [
                    Text(
                      '${j['alumno']} · ${j['fecha_desde'] == j['fecha_hasta'] ? fechaLarga('${j['fecha_desde']}') : '${fechaLarga('${j['fecha_desde']}')} al ${fechaLarga('${j['fecha_hasta']}')}'}',
                      style: tema.f(15, peso: FontWeight.w600),
                    ),
                    if (_estadoJustificacion[j['estado']] case (final texto, final tono))
                      Text(
                        '$texto${j['estado'] == 'aceptada' && (entero(j['dias_justificados']) ?? 0) > 0 ? ' · ${j['dias_justificados']} día(s)' : ''}',
                        style: tema.f(14, color: colorTono(tema, tono)),
                      ),
                    if (j['respuesta'] != null) Text('${j['respuesta']}', style: tema.f(14, color: c.suave)),
                  ],
                ),
            ],
          ),
        ),
      ],
    );
  }

  Future<void> _elegirFoto({required bool camara}) async {
    try {
      final f = await tomarFoto(camara: camara);
      if (f != null) setState(() => _foto = f);
    } on Exception {
      setState(() => error = 'Da permiso para adjuntar la foto del sustento.');
    }
  }
}

const _estadoTarea = {'pendiente': 'Pendiente', 'entregada': 'Entregada', 'revisada': 'Revisada', 'vencida': 'No entregó'};

/// EDUN-134 · Tareas del aula del hijo.
class TareasHijo extends ConsumerWidget {
  const TareasHijo({super.key, required this.alumnoId});

  final int alumnoId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tema = ref.watch(temaProvider);
    final c = tema.c;
    return Hoja(
      children: [
        const TituloHoja(icono: Icons.assignment_outlined, titulo: 'Tareas del aula'),
        Consulta(
          '/aula/familia/tareas',
          alFallar: (_) => const Vacio('No hay tareas recientes.'),
          contenido: (datos) {
            final tareas = lista(mapa(datos)['data']).where((t) => entero(t['alumno_id']) == alumnoId).take(8).toList();
            if (tareas.isEmpty) return const Vacio('No hay tareas recientes.');
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: 8,
              children: [
                for (final t in tareas)
                  Fila(
                    children: [
                      Text('${t['curso']}: ${t['titulo']}', style: tema.f(15, peso: FontWeight.w600)),
                      Text(
                        'Vence ${fechaLarga('${t['vence_at']}')} · ${t['estado'] == 'revisada' ? 'nota ${t['nota']}' : _estadoTarea[t['estado']] ?? t['estado']}',
                        style: tema.f(14, color: t['estado'] == 'vencida' ? colorTono(tema, Tono.mal) : c.suave),
                      ),
                    ],
                  ),
              ],
            );
          },
        ),
      ],
    );
  }
}

/// Carga un horario (de un hijo o el propio, /mi/horario) y lo muestra por día.
class HorarioDe extends ConsumerWidget {
  const HorarioDe({super.key, required this.ruta, required this.vacio});

  final String ruta;
  final String vacio;

  @override
  Widget build(BuildContext context, WidgetRef ref) => Consulta(
    ruta,
    alFallar: (m) => Hoja(children: [MensajeError(m)]),
    contenido: (datos) {
      final h = mapa(datos)['horario'];
      if (h is! Map) return Hoja(children: [Vacio(vacio)]);
      return HorarioDia(horario: Horario.desde(mapa(h)));
    },
  );
}

/// Clases de un día (lunes a sábado) con recreos y la clase en curso resaltada.
class HorarioDia extends ConsumerStatefulWidget {
  const HorarioDia({super.key, required this.horario});

  final Horario horario;

  @override
  ConsumerState<HorarioDia> createState() => _HorarioDiaState();
}

class _HorarioDiaState extends ConsumerState<HorarioDia> {
  var _dia = diaInicialHorario();

  @override
  Widget build(BuildContext context) {
    final tema = ref.watch(temaProvider);
    final c = tema.c;
    final h = widget.horario;
    final clases = clasesDelDia(h, _dia);
    final ahora = DateTime.now();
    final horaActual = '${ahora.hour.toString().padLeft(2, '0')}:${ahora.minute.toString().padLeft(2, '0')}';
    final esHoy = ahora.weekday == _dia;
    return Hoja(
      children: [
        TituloHoja(icono: Icons.schedule, titulo: h.titulo),
        Segmentos(
          opciones: [for (final e in h.dias.entries) (e.key, e.value.length > 3 ? e.value.substring(0, 3) : e.value)],
          valor: _dia,
          alCambiar: (v) => setState(() => _dia = v),
        ),
        if (clases.isEmpty) const Vacio('No hay clases este día.'),
        for (final k in clases)
          if (k.recreo)
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(color: c.suaveAcento, borderRadius: BorderRadius.circular(10)),
              child: Row(
                children: [
                  Expanded(child: Text('Recreo', style: tema.f(14))),
                  Text('${k.inicio} – ${k.fin}', style: tema.f(14, color: c.suave)),
                ],
              ),
            )
          else
            _clase(tema, h, k, esHoy && horaActual.compareTo(k.inicio) >= 0 && horaActual.compareTo(k.fin) < 0),
      ],
    );
  }

  Widget _clase(TemaApp tema, Horario h, Clase k, bool enCurso) {
    final c = tema.c;
    return Container(
      padding: const EdgeInsets.only(left: 12, top: 4, bottom: 4),
      decoration: BoxDecoration(
        border: Border(left: BorderSide(color: enCurso ? c.acento : c.borde, width: 4)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: 2,
        children: [
          Row(
            spacing: 8,
            children: [
              Text('${k.inicio} – ${k.fin}', style: tema.f(13, color: c.suave)),
              if (enCurso) const Insignia('En curso', Tono.bien),
            ],
          ),
          Text(k.area ?? '', style: tema.f(17, peso: FontWeight.w700)),
          Text('${h.modoDocente ? k.docente : 'Prof. ${k.docente}'}${k.ambiente != null ? ' · ${k.ambiente}' : ''}', style: tema.f(14, color: c.suave)),
        ],
      ),
    );
  }
}
