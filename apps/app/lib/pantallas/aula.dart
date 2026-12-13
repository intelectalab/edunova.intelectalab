import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';

import '../logica/accesibilidad.dart';
import '../logica/aula.dart';
import '../logica/familia.dart';
import '../logica/json.dart';
import '../logica/navegacion.dart' show Tono;
import '../nucleo/familia.dart';
import '../nucleo/sesion.dart';
import '../tema/paleta.dart';
import '../widgets/comunes.dart';
import 'familia/academico.dart' show tomarFoto;
import 'familia/piezas.dart' show Consulta;

// Aula del alumno (EDUN-126, 130, 131, 135, 139, 142): cursos, avance en orden, lecturas, entrega de tareas
// con foto, cuestionarios y encuesta de la unidad. La letra grande y el alto contraste son los del perfil.

class AulaCursos extends ConsumerStatefulWidget {
  const AulaCursos({super.key});

  @override
  ConsumerState<AulaCursos> createState() => _AulaCursosState();
}

class _Cuestionario {
  _Cuestionario(this.q, this.preguntas);

  final Json q;
  final List<Json> preguntas;
  final respuestas = <int, Object?>{};
  String? resultado;
}

class _AulaCursosState extends ConsumerState<AulaCursos> with Envio {
  Json? _curso;
  Json? _lectura;
  Json? _tarea;
  _Cuestionario? _cuest;

  String get _base => '/aula/cursos/${_curso!['id']}';

  Future<void> _abrir(Object? id) => ejecutar(() async {
    final c = await ref.read(clienteProvider).pedirMapa('/aula/cursos/$id');
    setState(() {
      _curso = c;
      _lectura = null;
      _tarea = null;
      _cuest = null;
    });
  });

  Future<void> _avanzar(Json r) => ref.read(clienteProvider).pedir('$_base/recursos/${r['id']}/avance', metodo: 'POST', cuerpo: {'porcentaje': 100});

  Future<void> _recurso(Json r) => ejecutar(() async {
    if (r['bloqueado'] == true) {
      setState(() => error = 'Completa primero el contenido anterior.');
      return;
    }
    if (r['tipo'] == 'texto') {
      setState(() => _lectura = r);
      await _avanzar(r);
      return;
    }
    final url = r['archivo_id'] != null
        ? (await ref.read(clienteProvider).pedirMapa('$_base/recursos/${r['id']}/archivo'))['url'] as String?
        : r['url'] as String?;
    if (url != null) await abrirEnlace(url);
    // Los videos subidos registran el porcentaje visto en la web; los demás se completan al abrirlos.
    if (r['tipo'] != 'video' || r['archivo_id'] == null) await _avanzar(r);
    await _abrir(_curso!['id']);
  });

  @override
  Widget build(BuildContext context) {
    // El inicio pidió abrir un curso (una tarea o un cuestionario pendiente).
    final pedido = ref.watch(cursoAulaProvider);
    if (pedido != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        ref.read(cursoAulaProvider.notifier).fijar(null);
        _abrir(pedido);
      });
    }
    final tema = ref.watch(temaProvider);
    if (_curso == null) return _lista(tema);
    if (_cuest != null) return _cuestionario(tema, _cuest!);
    return _verCurso(tema, _curso!);
  }

  Widget _accesibilidad(TemaApp tema) {
    final acc = tema.acc;
    final cambiar = ref.read(accesibilidadProvider.notifier).cambiar;
    final siguiente = Accesibilidad.escalas[(Accesibilidad.escalas.indexOf(acc.escala) + 1) % Accesibilidad.escalas.length];
    // Dos fichas pequeñas (las mismas preferencias del perfil), sin quitarle espacio al curso.
    Widget ficha(IconData icono, String texto, VoidCallback alPulsar) => ActionChip(
      avatar: Icon(icono, size: 18, color: tema.c.acento),
      label: Text(
        texto,
        style: tema.f(14, peso: FontWeight.w600, color: tema.c.acento),
      ),
      backgroundColor: tema.c.acento.withAlpha(0x14),
      side: BorderSide(color: tema.acc.contraste ? tema.c.borde : Colors.transparent),
      shape: const StadiumBorder(),
      onPressed: alPulsar,
    );
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        ficha(
          Icons.text_increase,
          'Letra ${acc.escala == 1 ? 'normal' : (acc.escala == 1.25 ? 'grande' : 'muy grande')}',
          () => cambiar(acc.copiar(escala: siguiente)),
        ),
        ficha(Icons.contrast, acc.contraste ? 'Contraste normal' : 'Alto contraste', () => cambiar(acc.copiar(contraste: !acc.contraste))),
      ],
    );
  }

  Widget _lista(TemaApp tema) => Consulta(
    '/aula/cursos',
    alFallar: (m) => Hoja(children: [MensajeError(m)]),
    contenido: (datos) {
      final cursos = lista(mapa(datos)['data']);
      return Hoja(
        children: [
          const TituloHoja(icono: Icons.school_outlined, titulo: 'Aula virtual'),
          _accesibilidad(tema),
          if (cursos.isEmpty) const Vacio('Aún no tienes cursos en el aula.'),
          for (final x in cursos)
            InkWell(
              onTap: () => _abrir(x['id']),
              child: Fila(
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text('${x['area']}', style: tema.f(16, peso: FontWeight.w700)),
                            Text('${x['docente']}', style: tema.f(13, color: tema.c.suave)),
                          ],
                        ),
                      ),
                      if ((entero(x['pendientes']) ?? 0) > 0) Insignia(pendientes(entero(x['pendientes'])!), Tono.atencion),
                      Icon(Icons.chevron_right, color: tema.c.suave),
                    ],
                  ),
                ],
              ),
            ),
          if (error != null) MensajeError(error),
        ],
      );
    },
  );

  Widget _verCurso(TemaApp tema, Json curso) {
    final c = tema.c;
    final continuar = curso['continuar'] is Map ? mapa(curso['continuar']) : null;
    return Hoja(
      children: [
        TituloHoja(icono: Icons.menu_book_outlined, titulo: '${curso['titulo'] ?? curso['area']}'),
        _accesibilidad(tema),
        // El error (contenido bloqueado, cuestionario sin preguntas) va arriba, donde se ve.
        if (error != null) MensajeError(error),
        // Sin unidades no hay avance que mostrar: se dice que el curso aún no tiene contenido.
        if (lista(curso['unidades']).isEmpty)
          const Vacio('Tu docente aún no publicó contenido en este curso.')
        else if (curso['avance'] != null)
          Text('Tu avance: ${curso['avance']} %${continuar != null ? ' · sigue con «${continuar['titulo']}»' : ''}', style: tema.f(15)),
        if (_lectura != null) ...[
          Text('${_lectura!['titulo']}', style: tema.f(17, peso: FontWeight.w700)),
          Text('${_lectura!['contenido'] ?? ''}', style: tema.f(16).copyWith(height: 1.5)),
          BotonBorde(titulo: 'Cerrar lectura', alPulsar: () => _abrir(curso['id'])),
        ] else
          for (final u in lista(curso['unidades'])) _unidad(tema, u),
        if (_tarea != null)
          _EntregaTarea(
            key: ValueKey(_tarea!['id']),
            ruta: '$_base/tareas/${_tarea!['id']}/entrega',
            tarea: _tarea!,
            alTerminar: () => _abrir(curso['id']),
            alCancelar: () => setState(() => _tarea = null),
          ),
        BotonBorde(titulo: 'Mis cursos', icono: Icons.arrow_back, color: c.suave, alPulsar: () => setState(() => _curso = null)),
      ],
    );
  }

  Widget _unidad(TemaApp tema, Json u) {
    final c = tema.c;
    final encuesta = u['encuesta'] is Map ? mapa(u['encuesta']) : null;
    return Fila(
      children: [
        Text('${u['titulo']}', style: tema.f(16, peso: FontWeight.w700)),
        for (final r in lista(u['recursos']))
          InkWell(
            onTap: () => _recurso(r),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 6),
              child: Row(
                spacing: 8,
                children: [
                  Icon(
                    r['bloqueado'] == true
                        ? Icons.lock_outline
                        : r['completado'] == true
                        ? Icons.check_circle
                        : Icons.circle_outlined,
                    size: 20,
                    color: r['bloqueado'] == true ? c.suave : c.acento,
                  ),
                  Expanded(
                    child: Text('${r['titulo']}', style: tema.f(15, color: r['bloqueado'] == true ? c.suave : c.texto)),
                  ),
                ],
              ),
            ),
          ),
        for (final x in lista(u['tareas'])) ...[
          Text(
            'Tarea: ${x['titulo']} · ${plazo('${x['vence_at']}')}${x['entrega'] is Map ? (mapa(x['entrega'])['nota'] != null ? ' · nota ${mapa(x['entrega'])['nota']}' : ' · entregada') : ''}',
            style: tema.f(15),
          ),
          // La devolución de la docente va junto a la nota.
          if (mapa(x['entrega'])['nota'] != null && '${mapa(x['entrega'])['comentario'] ?? ''}'.trim().isNotEmpty)
            Text('Comentario de tu docente: ${mapa(x['entrega'])['comentario']}', style: tema.f(14).copyWith(height: 1.4)),
          // Las instrucciones se ven antes de abrir la entrega (con la entrega abierta ya están en el formulario).
          if ('${x['instrucciones'] ?? ''}'.trim().isNotEmpty && _tarea?['id'] != x['id'])
            Text(
              '${x['instrucciones']}',
              maxLines: 3,
              overflow: TextOverflow.ellipsis,
              style: tema.f(14, color: c.suave).copyWith(height: 1.4),
            ),
          if (mapa(x['entrega'])['nota'] == null)
            BotonBorde(
              titulo: x['entrega'] is Map ? 'Volver a entregar' : 'Entregar',
              icono: Icons.upload_outlined,
              alPulsar: () => setState(() => _tarea = x),
            ),
        ],
        for (final q in lista(u['cuestionarios']))
          BotonBorde(
            titulo: '${q['bloqueado'] == true ? '🔒 ' : ''}Cuestionario: ${q['titulo']}',
            icono: Icons.quiz_outlined,
            alPulsar: q['bloqueado'] == true || enviando
                ? null
                : () => ejecutar(() async {
                    final r = await ref.read(clienteProvider).pedirMapa('$_base/cuestionarios/${q['id']}/intento', metodo: 'POST');
                    setState(() => _cuest = _Cuestionario(q, lista(r['preguntas'])));
                  }),
          ),
        if (encuesta?['disponible'] == true && encuesta?['respondida'] != true)
          Row(
            spacing: 4,
            children: [
              Expanded(child: Text('¿Qué te pareció?', style: tema.f(14))),
              for (final (i, e) in ['😞', '😐', '🙂', '😄'].indexed)
                Semantics(
                  label: '${i + 1} de 4',
                  button: true,
                  child: InkWell(
                    onTap: () => ejecutar(() async {
                      await ref.read(clienteProvider).pedir('$_base/unidades/${u['id']}/encuesta', metodo: 'POST', cuerpo: {'valor': i + 1});
                      await _abrir(_curso!['id']);
                    }),
                    child: Padding(
                      padding: const EdgeInsets.all(4),
                      child: ExcludeSemantics(child: Text(e, style: tema.f(26))),
                    ),
                  ),
                ),
            ],
          ),
      ],
    );
  }

  Widget _cuestionario(TemaApp tema, _Cuestionario q) {
    final c = tema.c;
    final faltan = faltanRespuestas(q.preguntas, q.respuestas);
    void fijar(int id, Object? v) => setState(() => q.respuestas[id] = v);
    Widget opcion(String texto, bool elegida, VoidCallback alElegir) => Semantics(
      checked: elegida,
      inMutuallyExclusiveGroup: true,
      child: Material(
        color: elegida ? c.acento : Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(10),
          side: BorderSide(color: c.acento),
        ),
        child: InkWell(
          borderRadius: BorderRadius.circular(10),
          onTap: alElegir,
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Text(texto, style: tema.f(15, color: elegida ? c.sobreAcento : c.texto)),
          ),
        ),
      ),
    );
    return Hoja(
      children: [
        TituloHoja(icono: Icons.quiz_outlined, titulo: '${q.q['titulo']}'),
        if (q.resultado != null)
          Text(q.resultado!, style: tema.f(16, peso: FontWeight.w600))
        else
          for (final (i, p) in q.preguntas.indexed)
            Fila(
              children: [
                Text('${i + 1}. ${p['enunciado']}', style: tema.f(15, peso: FontWeight.w600)),
                ...switch (p['tipo']) {
                  'opcion_multiple' => [
                    for (final (j, o) in (p['opciones'] is List ? p['opciones'] as List : const []).indexed)
                      Padding(
                        padding: const EdgeInsets.only(top: 6),
                        child: opcion('$o', q.respuestas[entero(p['id'])] == j, () => fijar(entero(p['id'])!, j)),
                      ),
                  ],
                  'verdadero_falso' => [
                    for (final v in [true, false])
                      Padding(
                        padding: const EdgeInsets.only(top: 6),
                        child: opcion(v ? 'Verdadero' : 'Falso', q.respuestas[entero(p['id'])] == v, () => fijar(entero(p['id'])!, v)),
                      ),
                  ],
                  'respuesta_corta' => [
                    Padding(
                      padding: const EdgeInsets.only(top: 6),
                      child: Campo(etiqueta: 'Tu respuesta', valor: '${q.respuestas[entero(p['id'])] ?? ''}', alCambiar: (v) => fijar(entero(p['id'])!, v)),
                    ),
                  ],
                  'relacionar' => _relacionar(tema, p, q, fijar),
                  _ => [Text('Responde esta pregunta en la web del aula.', style: tema.f(14, color: c.suave))],
                },
              ],
            ),
        if (q.resultado == null)
          BotonGrande(
            titulo: faltan > 0 ? 'Enviar (faltan $faltan)' : 'Enviar respuestas',
            cargando: enviando,
            alPulsar: () => ejecutar(() async {
              final r = await ref
                  .read(clienteProvider)
                  .pedirMapa(
                    '$_base/cuestionarios/${q.q['id']}/envio',
                    metodo: 'POST',
                    cuerpo: {
                      'respuestas': {
                        for (final e in q.respuestas.entries) '${e.key}': e.value is Map ? (e.value! as Map).map((k, v) => MapEntry('$k', v)) : e.value,
                      },
                    },
                  );
              setState(() => q.resultado = 'Nota ${r['nota']} (${r['porcentaje']} %). Te quedan ${r['intentos_disponibles']} intento(s).');
            }),
          ),
        BotonBorde(titulo: 'Volver al curso', color: c.suave, alPulsar: () => _abrir(_curso!['id'])),
        if (error != null) MensajeError(error),
      ],
    );
  }

  List<Widget> _relacionar(TemaApp tema, Json p, _Cuestionario q, void Function(int, Object?) fijar) {
    final o = mapa(p['opciones']);
    final izquierda = o['izquierda'] is List ? o['izquierda'] as List : const [];
    final derecha = o['derecha'] is List ? o['derecha'] as List : const [];
    final id = entero(p['id'])!;
    final actual = q.respuestas[id] is Map ? Map<int, int>.from(q.respuestas[id]! as Map) : <int, int>{};
    return [
      for (final (k, izq) in izquierda.indexed) ...[
        Padding(
          padding: const EdgeInsets.only(top: 6),
          child: Text('$izq →', style: tema.f(14)),
        ),
        Fichas(opciones: [for (final (m, d) in derecha.indexed) (m, '$d')], valor: actual[k], alElegir: (m) => fijar(id, {...actual, k: m})),
      ],
    ];
  }
}

/// Entrega de una tarea: texto y foto (cámara o galería).
class _EntregaTarea extends ConsumerStatefulWidget {
  const _EntregaTarea({super.key, required this.ruta, required this.tarea, required this.alTerminar, required this.alCancelar});

  final String ruta;
  final Json tarea;
  final VoidCallback alTerminar;
  final VoidCallback alCancelar;

  @override
  ConsumerState<_EntregaTarea> createState() => _EntregaTareaState();
}

class _EntregaTareaState extends ConsumerState<_EntregaTarea> with Envio {
  var _texto = '';
  XFile? _foto;

  @override
  void initState() {
    super.initState();
    // El formulario se abre al pie del curso: se lleva a la vista para que se note que «Entregar» respondió.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) Scrollable.ensureVisible(context, duration: const Duration(milliseconds: 300), alignment: 0.1);
    });
  }

  Future<void> _elegir({required bool camara}) async {
    try {
      final f = await tomarFoto(camara: camara);
      if (f != null) setState(() => _foto = f);
    } on Exception {
      setState(() => error = 'Da permiso para adjuntar la foto.');
    }
  }

  @override
  Widget build(BuildContext context) {
    final tema = ref.watch(temaProvider);
    return Fila(
      children: [
        Text('${widget.tarea['titulo']}', style: tema.f(16, peso: FontWeight.w700)),
        if (widget.tarea['instrucciones'] != null) Text('${widget.tarea['instrucciones']}', style: tema.f(15).copyWith(height: 1.4)),
        Campo(
          etiqueta: 'Tu respuesta',
          valor: _texto,
          lineas: 3,
          pista: 'Escribe tu respuesta (opcional si adjuntas foto)',
          alCambiar: (v) => setState(() => _texto = v),
        ),
        Padding(
          padding: const EdgeInsets.only(top: 8),
          child: Row(
            spacing: 8,
            children: [
              Expanded(
                child: BotonBorde(titulo: 'Tomar foto', icono: Icons.photo_camera_outlined, alPulsar: () => _elegir(camara: true)),
              ),
              Expanded(
                child: BotonBorde(titulo: 'Galería', icono: Icons.photo_library_outlined, alPulsar: () => _elegir(camara: false)),
              ),
            ],
          ),
        ),
        if (_foto != null) Text('✓ Foto adjunta: ${_foto!.name}', style: tema.f(14, color: colorTono(tema, Tono.bien))),
        Padding(
          padding: const EdgeInsets.only(top: 8),
          child: Row(
            spacing: 8,
            children: [
              Expanded(
                child: BotonBorde(titulo: 'Cancelar', color: tema.c.suave, alPulsar: widget.alCancelar),
              ),
              Expanded(
                flex: 2,
                child: BotonGrande(
                  titulo: 'Entregar',
                  icono: Icons.upload,
                  cargando: enviando,
                  alPulsar: _texto.trim().isEmpty && _foto == null
                      ? null
                      : () => ejecutar(() async {
                          final datos = FormData.fromMap({
                            if (_texto.trim().isNotEmpty) 'texto': _texto.trim(),
                            if (_foto != null) 'archivo': await MultipartFile.fromFile(_foto!.path, filename: _foto!.name),
                          });
                          await ref.read(clienteProvider).pedir(widget.ruta, metodo: 'POST', cuerpo: datos);
                          widget.alTerminar();
                        }),
                ),
              ),
            ],
          ),
        ),
        if (error != null) MensajeError(error),
      ],
    );
  }
}

/// EDUN-144 · «Entrar a Moodle» con la misma cuenta (enlace firmado de un minuto).
class EntrarMoodle extends ConsumerStatefulWidget {
  const EntrarMoodle({super.key});

  @override
  ConsumerState<EntrarMoodle> createState() => _EntrarMoodleState();
}

class _EntrarMoodleState extends ConsumerState<EntrarMoodle> with Envio {
  @override
  Widget build(BuildContext context) => Hoja(
    children: [
      const TituloHoja(icono: Icons.open_in_new, titulo: 'Moodle del colegio'),
      BotonGrande(
        titulo: 'Entrar a Moodle',
        cargando: enviando,
        alPulsar: () => ejecutar(() async => abrirEnlace((await ref.read(clienteProvider).pedirMapa('/moodle/sso'))['url'] as String)),
      ),
      if (error != null) MensajeError(error),
    ],
  );
}
