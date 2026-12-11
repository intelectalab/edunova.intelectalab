import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../logica/aula.dart';
import '../logica/familia.dart';
import '../logica/navegacion.dart';
import '../nucleo/api.dart';
import '../nucleo/aula.dart';
import '../nucleo/familia.dart';
import '../nucleo/sesion.dart';
import '../tema/paleta.dart';
import '../widgets/comunes.dart';
import 'aula.dart';
import 'familia/academico.dart';
import 'familia/avisos.dart';
import 'familia/piezas.dart';
import 'familia/servicios.dart' show Biblioteca;

// App del alumno (MOB-02): inicio con clases de hoy y pendientes, aula, notas y avisos.

class InicioAlumno extends ConsumerWidget {
  const InicioAlumno({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tema = ref.watch(temaProvider);
    final c = tema.c;
    final r = ref.watch(alumnoProvider);
    final datos = r.value;
    final a = datos?.alumno;
    final modulos = ref.watch(sesionProvider).colegio?.modulos;
    final horario = modulos == null || modulos.contains('ADM') ? ref.watch(miHorarioProvider).value : null;
    final hoy = DateTime.now();
    final clases = horario != null && hoy.weekday != DateTime.sunday ? clasesDelDia(horario, hoy.weekday).where((k) => !k.recreo).toList() : <Clase>[];
    final enCurso = claseEnCurso([for (final k in clases) (inicio: k.inicio, fin: k.fin)], hoy);
    final pendientes = (datos?.tareas.length ?? 0) + (datos?.cuestionarios.length ?? 0);
    void abrirCurso(Object? curso) {
      ref.read(cursoAulaProvider.notifier).fijar(entero(curso));
      ref.read(pestanaProvider.notifier).abrir(Pestana.aula);
    }

    Widget pendiente(List<Widget> insignias, String titulo, String detalle, Color colorDetalle, String boton, IconData icono, Object? curso) => Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(color: c.suaveAcento, borderRadius: BorderRadius.circular(12)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 6,
        children: [
          Wrap(spacing: 6, runSpacing: 6, children: insignias),
          Text(titulo, style: tema.f(16, peso: FontWeight.w700)),
          Text(detalle, style: tema.f(14, color: colorDetalle)),
          BotonGrande(titulo: boton, icono: icono, alPulsar: () => abrirCurso(curso)),
        ],
      ),
    );

    return Pantalla(
      cabecera: CabeceraRol(subtitulo: ref.watch(vistaProvider).value?.bienvenida),
      alRecargar: ref.read(sesionProvider.notifier).refrescar,
      children: [
        if (r.hasError && datos == null)
          Hoja(
            children: [
              MensajeError(r.error is ErrorApi ? (r.error! as ErrorApi).mensaje : 'No se pudo cargar el inicio.'),
              BotonGrande(titulo: 'Reintentar', icono: Icons.refresh, alPulsar: () => ref.invalidate(alumnoProvider)),
            ],
          ),
        if (datos == null && !r.hasError) const Vacio('Cargando…'),
        if (datos != null && a == null) const Hoja(children: [Vacio('Tu cuenta aún no está vinculada a una matrícula. Comunícate con secretaría.')]),
        if (a != null) ...[
          // Lo memorable del inicio: el saludo en una tarjeta en el tono del colegio (como el kit).
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: tema.acc.contraste ? c.tarjeta : null,
              gradient: tema.acc.contraste
                  ? null
                  : LinearGradient(
                      colors: [Color.alphaBlend(c.acento.withAlpha(0x1C), c.tarjeta), c.tarjeta],
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                    ),
              borderRadius: BorderRadius.circular(radioHoja),
              border: tema.acc.contraste ? Border.all(color: c.borde) : null,
              boxShadow: tema.acc.contraste ? null : sombraHoja,
            ),
            child: Row(
              spacing: 14,
              children: [
                FotoAlumno(hijo: a, tamano: 64),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    spacing: 2,
                    children: [
                      Text('¡${saludo(hoy)}, ${a.nombres.split(' ').first}!', style: tema.f(23, peso: FontWeight.w700)),
                      if (a.seccion != null)
                        Text(
                          a.seccion!,
                          style: tema.f(15, peso: FontWeight.w600, color: c.acento),
                        ),
                      Row(
                        spacing: 6,
                        children: [
                          Icon(Icons.calendar_today_outlined, size: 15, color: c.suave),
                          Flexible(
                            child: Text(fechaDeHoy(hoy), style: tema.f(14, color: c.suave)),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          // Accesos rápidos a lo que el alumno más abre.
          Row(
            spacing: 10,
            children: [
              if (datos!.modulos.contains('AUL'))
                Expanded(
                  child: Acceso(icono: Icons.school_outlined, titulo: 'Mis cursos', alPulsar: () => ref.read(pestanaProvider.notifier).abrir(Pestana.aula)),
                ),
              Expanded(
                child: Acceso(
                  icono: Icons.chrome_reader_mode_outlined,
                  titulo: 'Mis notas',
                  alPulsar: () {
                    ref.read(seccionAcademicoProvider.notifier).elegir(SeccionAcademico.notas);
                    ref.read(pestanaProvider.notifier).abrir(Pestana.notas);
                  },
                ),
              ),
              Expanded(
                child: Acceso(
                  icono: Icons.schedule,
                  titulo: 'Horario',
                  alPulsar: () {
                    ref.read(seccionAcademicoProvider.notifier).elegir(SeccionAcademico.horario);
                    ref.read(pestanaProvider.notifier).abrir(Pestana.notas);
                  },
                ),
              ),
            ],
          ),
          if (clases.isNotEmpty)
            Hoja(
              children: [
                const TituloHoja(icono: Icons.schedule, titulo: 'Clases de hoy'),
                for (final (i, k) in clases.indexed)
                  ClaseLinea(
                    inicio: k.inicio,
                    fin: k.fin,
                    titulo: k.area ?? '',
                    detalle: 'Prof. ${k.docente}${k.ambiente != null ? ' · ${k.ambiente}' : ''}',
                    enCurso: i == enCurso,
                  ),
              ],
            ),
          if (datos.modulos.contains('AUL'))
            Hoja(
              children: [
                TituloHoja(
                  icono: Icons.assignment_outlined,
                  titulo: 'Pendientes de la semana',
                  derecha: pendientes > 0 ? Insignia('$pendientes', Tono.atencion) : null,
                ),
                if (pendientes == 0) const Vacio('¡Todo al día! No tienes tareas ni cuestionarios pendientes.'),
                for (final x in datos.tareas)
                  pendiente(
                    [Insignia('${x['curso']}', Tono.neutro), if (x['atrasada'] == true) const Insignia('Atrasada', Tono.mal)],
                    '${x['titulo']}',
                    x['atrasada'] == true ? 'Aún puedes entregarla (tardía)' : plazo('${x['vence_at']}'),
                    x['atrasada'] == true ? colorTono(tema, Tono.mal) : c.suave,
                    'Subir tarea',
                    Icons.cloud_upload_outlined,
                    x['curso_id'],
                  ),
                for (final q in datos.cuestionarios)
                  pendiente(
                    [Insignia('${q['curso']}', Tono.neutro), const Insignia('Cuestionario', Tono.bien)],
                    '${q['titulo']}',
                    [
                      if (q['minutos'] != null) '${q['minutos']} minutos',
                      '${q['intentos_restantes']} ${q['intentos_restantes'] == 1 ? 'intento' : 'intentos'}',
                      if (q['cierra_at'] != null) 'cierra ${plazo('${q['cierra_at']}').replaceFirst(RegExp('^vence '), '')}',
                    ].join(' · '),
                    c.suave,
                    'Iniciar cuestionario',
                    Icons.play_circle_outline,
                    q['curso_id'],
                  ),
              ],
            ),
        ],
        const BannerAnuncio(),
        if (a != null && datos!.notas.isNotEmpty)
          Hoja(
            children: [
              const TituloHoja(icono: Icons.chrome_reader_mode_outlined, titulo: 'Mis notas recientes'),
              for (final n in datos.notas)
                Row(
                  spacing: 12,
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(n.area, style: tema.f(16, peso: FontWeight.w700)),
                          Text(
                            n.actividad,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: tema.f(14, color: c.suave),
                          ),
                        ],
                      ),
                    ),
                    Insignia(n.valor, tonoNota(n.valor)),
                  ],
                ),
              Enlace(
                'Ver todas mis notas',
                alPulsar: () {
                  ref.read(seccionAcademicoProvider.notifier).elegir(SeccionAcademico.notas);
                  ref.read(pestanaProvider.notifier).abrir(Pestana.notas);
                },
              ),
            ],
          ),
        if (a != null && datos!.modulos.contains('BIB'))
          Hoja(
            children: [
              const TituloHoja(icono: Icons.local_library_outlined, titulo: 'Biblioteca escolar'),
              if (datos.prestamos.isEmpty) const Vacio('No tienes libros prestados.'),
              for (final p in datos.prestamos)
                Row(
                  spacing: 12,
                  children: [
                    Icon(Icons.book_outlined, color: c.acento),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('${p['titulo']}', style: tema.f(16, peso: FontWeight.w600)),
                          if (p['autor'] != null) Text('${p['autor']}', style: tema.f(13, color: c.suave)),
                        ],
                      ),
                    ),
                    Insignia(p['vencido'] == true ? 'Vencido' : 'Hasta el ${fechaLarga('${p['vence']}')}', p['vencido'] == true ? Tono.mal : Tono.neutro),
                  ],
                ),
              Text('Busca y reserva libros en la pestaña Aula › Biblioteca.', style: tema.f(13, color: c.suave)),
            ],
          ),
      ],
    );
  }
}

/// Una clase del día con su hora, resaltada si está en curso.
class ClaseLinea extends ConsumerWidget {
  const ClaseLinea({super.key, required this.inicio, required this.fin, required this.titulo, required this.detalle, this.enCurso = false, this.pie});

  final String inicio;
  final String fin;
  final String titulo;
  final String detalle;
  final bool enCurso;
  final Widget? pie;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tema = ref.watch(temaProvider);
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
              Text('$inicio – $fin', style: tema.f(13, color: c.suave)),
              if (enCurso) const Insignia('En curso ahora', Tono.bien),
            ],
          ),
          Text(titulo, style: tema.f(17, peso: FontWeight.w700)),
          Text(detalle, style: tema.f(14, color: c.suave)),
          ?pie,
        ],
      ),
    );
  }
}

enum _SeccionAula { cursos, biblioteca }

final _seccionAulaProvider = NotifierProvider<_SeccionAulaNotifier, _SeccionAula>(_SeccionAulaNotifier.new);

class _SeccionAulaNotifier extends Notifier<_SeccionAula> {
  @override
  _SeccionAula build() => _SeccionAula.cursos;

  void elegir(_SeccionAula s) => state = s;
}

class AulaAlumno extends ConsumerWidget {
  const AulaAlumno({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final modulos = ref.watch(sesionProvider).colegio?.modulos;
    final conBiblioteca = modulos == null || modulos.contains('BIB');
    // Al abrir un curso desde el inicio se vuelve a «Mis cursos».
    ref.listen(cursoAulaProvider, (_, v) {
      if (v != null) ref.read(_seccionAulaProvider.notifier).elegir(_SeccionAula.cursos);
    });
    final seccion = ref.watch(_seccionAulaProvider);
    return Pantalla(
      cabecera: const CabeceraRol(titulo: 'Aula'),
      alRecargar: ref.read(sesionProvider.notifier).refrescar,
      children: [
        if (conBiblioteca)
          Segmentos(
            opciones: const [(_SeccionAula.cursos, 'Mis cursos'), (_SeccionAula.biblioteca, 'Biblioteca')],
            valor: seccion,
            alCambiar: ref.read(_seccionAulaProvider.notifier).elegir,
          ),
        if (seccion == _SeccionAula.cursos) ...[const AulaCursos(), if (modulos?.contains('MDL') ?? false) const EntrarMoodle()],
        if (seccion == _SeccionAula.biblioteca) const Biblioteca(),
      ],
    );
  }
}

class NotasAlumno extends ConsumerWidget {
  const NotasAlumno({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final datos = ref.watch(alumnoProvider).value;
    final id = datos?.alumno?.id;
    final seccion = ref.watch(seccionAcademicoProvider);
    return Pantalla(
      cabecera: const CabeceraRol(titulo: 'Notas'),
      alRecargar: ref.read(sesionProvider.notifier).refrescar,
      children: [
        Segmentos(
          opciones: const [(SeccionAcademico.notas, 'Notas'), (SeccionAcademico.asistencia, 'Asistencia'), (SeccionAcademico.horario, 'Horario')],
          valor: seccion == SeccionAcademico.tareas ? SeccionAcademico.notas : seccion,
          alCambiar: ref.read(seccionAcademicoProvider.notifier).elegir,
        ),
        if (datos == null) const Vacio('Cargando…'),
        if (datos != null && id == null) const Hoja(children: [Vacio('Tu cuenta aún no está vinculada a una matrícula.')]),
        if (id != null)
          ...switch (seccion) {
            SeccionAcademico.asistencia => [AsistenciaMes(alumnoId: id)],
            SeccionAcademico.horario => [const HorarioDe(ruta: '/mi/horario', vacio: 'Aún no hay horario publicado para tu sección.')],
            _ => [NotasPeriodo(alumnoId: id), Libretas(alumnoId: id, vacio: 'Tus libretas aparecen aquí cuando el colegio las publica.')],
          },
      ],
    );
  }
}

class AvisosAlumno extends ConsumerWidget {
  const AvisosAlumno({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) => Pantalla(
    cabecera: const CabeceraRol(titulo: 'Avisos'),
    alRecargar: ref.read(sesionProvider.notifier).refrescar,
    children: const [
      Comunicados(vacio: 'No tienes comunicados.'),
      Agenda(),
    ],
  );
}
