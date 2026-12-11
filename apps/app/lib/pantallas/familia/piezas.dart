import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../logica/familia.dart';
import '../../logica/marca.dart';
import '../../logica/navegacion.dart';
import '../../nucleo/api.dart';
import '../../nucleo/familia.dart';
import '../../nucleo/sesion.dart';
import '../../tema/paleta.dart';
import '../../widgets/comunes.dart';

// Piezas de las pantallas de la familia: cabecera con los avisos sin leer, foto y selector del hijo,
// accesos a los servicios y la carga de cada tarjeta.

const iconosServicio = <ClaveServicio, IconData>{
  ClaveServicio.movilidad: Icons.directions_bus_outlined,
  ClaveServicio.comedor: Icons.restaurant_outlined,
  ClaveServicio.recojo: Icons.directions_walk,
  ClaveServicio.autorizaciones: Icons.assignment_turned_in_outlined,
  ClaveServicio.tramites: Icons.description_outlined,
  ClaveServicio.salud: Icons.medical_services_outlined,
  ClaveServicio.biblioteca: Icons.local_library_outlined,
};

/// Cabecera de las pestañas de la familia: campana con los comunicados sin leer y acceso al perfil.
class CabeceraFamilia extends ConsumerWidget {
  const CabeceraFamilia({super.key, this.titulo, this.subtitulo});

  final String? titulo;
  final String? subtitulo;

  @override
  Widget build(BuildContext context, WidgetRef ref) =>
      CabeceraRol(titulo: titulo, subtitulo: subtitulo, sinLeer: ref.watch(familiaProvider).value?.comunicadosSinLeer ?? 0);
}

/// Cabecera de las pestañas de un rol: campana a Avisos (si el rol la tiene) y acceso al perfil.
class CabeceraRol extends ConsumerWidget {
  const CabeceraRol({super.key, this.titulo, this.subtitulo, this.sinLeer = 0, this.conAvisos = true});

  final String? titulo;
  final String? subtitulo;
  final int sinLeer;
  final bool conAvisos;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = ref.watch(temaProvider).c;
    final pestana = ref.read(pestanaProvider.notifier);
    return Cabecera(
      titulo: titulo,
      subtitulo: subtitulo,
      acciones: [
        if (conAvisos)
          IconButton(
            tooltip: sinLeer > 0 ? 'Avisos, $sinLeer sin leer' : 'Avisos',
            onPressed: () => pestana.abrir(Pestana.avisos),
            icon: Badge(
              isLabelVisible: sinLeer > 0,
              label: Text('$sinLeer'),
              child: Icon(Icons.notifications_outlined, color: c.texto),
            ),
          ),
        IconButton(
          tooltip: 'Perfil',
          onPressed: () => pestana.abrir(Pestana.perfil),
          // Como el kit: círculo del color del colegio con la persona.
          icon: CircleAvatar(
            radius: 16,
            backgroundColor: c.acento,
            child: Icon(Icons.person, size: 18, color: c.sobreAcento),
          ),
        ),
      ],
    );
  }
}

/// Foto del alumno (protegida: va con el token) o sus iniciales.
class FotoAlumno extends ConsumerWidget {
  const FotoAlumno({super.key, required this.hijo, this.tamano = 56});

  final Hijo hijo;
  final double tamano;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tema = ref.watch(temaProvider);
    final c = tema.c;
    final letras = Container(
      width: tamano,
      height: tamano,
      alignment: Alignment.center,
      decoration: BoxDecoration(color: c.suaveAcento, shape: BoxShape.circle),
      child: Text(
        iniciales('${hijo.nombres} ${hijo.apellidos}'),
        style: tema.f(tamano * 0.36, peso: FontWeight.w700, color: c.acento),
      ),
    );
    if (!hijo.tieneFoto) return ExcludeSemantics(child: letras);
    final api = ref.read(clienteProvider);
    return Semantics(
      label: 'Foto de ${hijo.nombres}',
      image: true,
      child: ClipOval(
        child: CachedNetworkImage(
          imageUrl: '${api.base}/familia/alumnos/${hijo.id}/foto',
          httpHeaders: api.cabeceras(),
          width: tamano,
          height: tamano,
          fit: BoxFit.cover,
          errorWidget: (_, _, _) => letras,
          placeholder: (_, _) => letras,
        ),
      ),
    );
  }
}

/// El hijo que se está viendo, con el botón para cambiar a otro (si hay varios).
class SelectorHijo extends ConsumerWidget {
  const SelectorHijo({super.key, this.compacto = false});

  final bool compacto;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final resumen = ref.watch(familiaProvider).value;
    final hijo = ref.watch(hijoProvider);
    if (resumen == null || hijo == null) return const SizedBox.shrink();
    final tema = ref.watch(temaProvider);
    final c = tema.c;
    final matriculado = hijo.matricula == 'matriculado';
    final matricula = matriculado
        ? 'Matriculado ${hijo.anio ?? ''}'.trim()
        : hijo.matricula == 'reservado'
        ? 'Vacante reservada ${hijo.anio ?? ''}'.trim()
        : 'Sin matrícula vigente';
    return Hoja(
      padding: EdgeInsets.all(compacto ? 12 : 16),
      children: [
        Row(
          spacing: 14,
          children: [
            FotoAlumno(hijo: hijo, tamano: compacto ? 44 : 60),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: 2,
                children: [
                  Text(
                    compacto ? nombreCorto(hijo.nombres, hijo.apellidos) : '${hijo.nombres} ${hijo.apellidos}',
                    maxLines: compacto ? 1 : 2,
                    overflow: TextOverflow.ellipsis,
                    style: tema.f(compacto ? 16 : 19, peso: FontWeight.w700),
                  ),
                  if (hijo.seccion != null) Text(hijo.seccion!, style: tema.f(14, color: c.suave)),
                  if (!compacto)
                    Row(
                      spacing: 6,
                      children: [
                        Container(
                          width: 8,
                          height: 8,
                          decoration: BoxDecoration(shape: BoxShape.circle, color: colorTono(tema, matriculado ? Tono.bien : Tono.atencion)),
                        ),
                        Flexible(
                          child: Text(
                            matricula,
                            style: tema.f(13, peso: FontWeight.w600, color: colorTono(tema, matriculado ? Tono.bien : Tono.atencion)),
                          ),
                        ),
                      ],
                    ),
                ],
              ),
            ),
            if (resumen.hijos.length > 1)
              IconButton.filledTonal(
                tooltip: 'Cambiar de hijo',
                style: IconButton.styleFrom(backgroundColor: c.suaveAcento, minimumSize: const Size(44, 44)),
                onPressed: () => _elegir(context, ref, resumen.hijos, hijo.id),
                icon: Icon(Icons.swap_horiz, color: c.acento),
              ),
          ],
        ),
      ],
    );
  }

  void _elegir(BuildContext context, WidgetRef ref, List<Hijo> hijos, int actual) {
    final tema = ref.read(temaProvider);
    final c = tema.c;
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: c.tarjeta,
      showDragHandle: true,
      builder: (contexto) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: 6,
            children: [
              Text('¿De quién quieres ver la información?', style: tema.f(18, peso: FontWeight.w700)),
              for (final h in hijos)
                Semantics(
                  selected: h.id == actual,
                  child: ListTile(
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                    tileColor: h.id == actual ? c.suaveAcento : null,
                    leading: FotoAlumno(hijo: h, tamano: 44),
                    title: Text('${h.nombres} ${h.apellidos}', style: tema.f(16, peso: FontWeight.w600)),
                    subtitle: h.seccion == null ? null : Text(h.seccion!, style: tema.f(14, color: c.suave)),
                    trailing: h.id == actual ? Icon(Icons.check_circle, color: c.acento) : null,
                    onTap: () {
                      ref.read(hijoGuardadoProvider.notifier).elegir(h.id);
                      Navigator.pop(contexto);
                    },
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Acceso cuadrado a un servicio del colegio (tres por fila).
class Acceso extends ConsumerWidget {
  const Acceso({super.key, required this.icono, required this.titulo, required this.alPulsar});

  final IconData icono;
  final String titulo;
  final VoidCallback alPulsar;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tema = ref.watch(temaProvider);
    final c = tema.c;
    // Como las tarjetas: blanca con sombra suave; en alto contraste, con borde.
    return DecoratedBox(
      decoration: BoxDecoration(borderRadius: BorderRadius.circular(radioHoja), boxShadow: tema.acc.contraste ? null : sombraHoja),
      child: Material(
        color: c.tarjeta,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(radioHoja),
          side: tema.acc.contraste ? BorderSide(color: c.borde) : BorderSide.none,
        ),
        child: InkWell(
          borderRadius: BorderRadius.circular(radioHoja),
          onTap: alPulsar,
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 6),
            child: Column(
              spacing: 8,
              children: [
                Container(
                  width: 44,
                  height: 44,
                  decoration: BoxDecoration(color: c.suaveAcento, borderRadius: BorderRadius.circular(12)),
                  child: Icon(icono, size: 22, color: c.acento),
                ),
                Text(
                  titulo,
                  textAlign: TextAlign.center,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: tema.f(13, peso: FontWeight.w600),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Carga una ruta de la API y dibuja la tarjeta con la respuesta. Mientras carga muestra «Cargando…»
/// (o nada, con [silencioso]); si falla, [alFallar] o nada, como la app de React Native.
class Consulta extends ConsumerWidget {
  const Consulta(this.ruta, {super.key, required this.contenido, this.alFallar, this.silencioso = false});

  final String ruta;
  final Widget Function(Object? datos) contenido;
  final Widget Function(String mensaje)? alFallar;
  final bool silencioso;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final r = ref.watch(consultaProvider(ruta));
    if (r.hasValue) return contenido(r.value);
    if (r.hasError) {
      final e = r.error;
      return alFallar?.call(e is ErrorApi ? e.mensaje : 'No se pudo cargar.') ?? const SizedBox.shrink();
    }
    return silencioso ? const SizedBox.shrink() : const Vacio('Cargando…');
  }
}
