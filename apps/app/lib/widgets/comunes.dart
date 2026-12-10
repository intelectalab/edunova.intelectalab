import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';

import '../logica/navegacion.dart' show Tono;
import '../logica/vista.dart';
import '../nucleo/api.dart';
import '../nucleo/sesion.dart';
import '../tema/paleta.dart';

// Piezas visuales de las pantallas (según los diseños del kit): cabecera con el colegio, hojas,
// botones grandes, segmentos y el anuncio del colegio. Respetan la letra grande y el alto contraste.

/// Envío con «cargando» y error legible para los formularios.
mixin Envio<T extends StatefulWidget> on State<T> {
  bool enviando = false;
  String? error;

  Future<void> ejecutar(Future<void> Function() accion) async {
    setState(() {
      enviando = true;
      error = null;
    });
    try {
      await accion();
    } on ErrorApi catch (e) {
      if (mounted) setState(() => error = e.mensaje);
    } on Exception {
      if (mounted) setState(() => error = 'No se pudo completar la acción.');
    } finally {
      if (mounted) setState(() => enviando = false);
    }
  }
}

class MensajeError extends ConsumerWidget {
  const MensajeError(this.texto, {super.key});

  final String? texto;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (texto == null) return const SizedBox.shrink();
    final contraste = ref.watch(temaProvider).acc.contraste;
    return Semantics(
      liveRegion: true,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: Text(texto!, style: ref.watch(temaProvider).f(14, color: contraste ? const Color(0xFFFFB4B4) : tonos[Tono.mal]!.texto)),
      ),
    );
  }
}

/// Logo del colegio (o el de Edunova si no subió uno, como en la web).
class Escudo extends ConsumerWidget {
  const Escudo({super.key, this.tamano = 44});

  final double tamano;

  static Widget edunova(double tamano) => ClipRRect(
    borderRadius: BorderRadius.circular(tamano * 0.22),
    child: Image.asset('assets/imagenes/logo.png', width: tamano, height: tamano, semanticLabel: 'Logo de Edunova'),
  );

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colegio = ref.watch(sesionProvider.select((s) => s.colegio));
    final vista = ref.watch(vistaProvider).value;
    final tieneLogo = vista?.tieneLogo ?? colegio?.marca?.tieneLogo ?? false;
    if (colegio == null || !tieneLogo) return edunova(tamano);
    final api = ref.read(clienteProvider);
    final version = vista?.version ?? 0;
    return ClipRRect(
      borderRadius: BorderRadius.circular(10),
      child: Container(
        color: Colors.white,
        width: tamano,
        height: tamano,
        child: Semantics(
          label: 'Logo de ${colegio.nombre}',
          image: true,
          child: CachedNetworkImage(
            imageUrl: '${api.base}/institucion/logo?v=$version',
            cacheKey: 'logo-${colegio.id}-$version',
            httpHeaders: {...api.cabeceras(), 'X-Institucion': '${colegio.id}'},
            fit: BoxFit.contain,
            errorWidget: (_, _, _) => edunova(tamano),
            placeholder: (_, _) => const SizedBox.shrink(),
          ),
        ),
      ),
    );
  }
}

/// Cabecera de cada pantalla con el logo, el colegio y la persona.
class Cabecera extends ConsumerWidget {
  const Cabecera({super.key, this.titulo, this.subtitulo});

  final String? titulo;
  final String? subtitulo;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tema = ref.watch(temaProvider);
    final c = tema.c;
    final estado = ref.watch(sesionProvider);
    final nombreColegio = ref.watch(vistaProvider).value?.nombre ?? estado.colegio?.nombre ?? 'Edunova';
    return Container(
      decoration: BoxDecoration(
        color: c.tarjeta,
        border: Border(bottom: BorderSide(color: c.borde)),
      ),
      padding: EdgeInsets.only(top: MediaQuery.paddingOf(context).top + 10, bottom: 12, left: 16, right: 16),
      child: Row(
        children: [
          const Escudo(tamano: 40),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Semantics(
                  header: true,
                  child: Text(
                    titulo ?? nombreColegio,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: tema.f(titulo != null ? 18 : 17, peso: FontWeight.w700),
                  ),
                ),
                Text(
                  subtitulo ?? (titulo != null ? nombreColegio : estado.sesion?.usuario.nombreCompleto ?? ''),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: tema.f(13, color: c.suave),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Pantalla con cabecera fija y contenido que se desplaza (y se recarga al deslizar hacia abajo).
class Pantalla extends ConsumerWidget {
  const Pantalla({super.key, required this.cabecera, required this.children, this.alRecargar});

  final Widget cabecera;
  final List<Widget> children;
  final Future<void> Function()? alRecargar;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = ref.watch(temaProvider).c;
    final lista = ListView.separated(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
      physics: const AlwaysScrollableScrollPhysics(),
      itemCount: children.length,
      separatorBuilder: (_, _) => const SizedBox(height: 14),
      itemBuilder: (_, i) => children[i],
    );
    return ColoredBox(
      color: c.fondo,
      child: Column(
        children: [
          cabecera,
          Expanded(
            child: alRecargar == null ? lista : RefreshIndicator(onRefresh: alRecargar!, color: c.acento, child: lista),
          ),
        ],
      ),
    );
  }
}

class Hoja extends ConsumerWidget {
  const Hoja({super.key, required this.children, this.padding = const EdgeInsets.all(16)});

  final List<Widget> children;
  final EdgeInsets padding;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = ref.watch(temaProvider).c;
    return Container(
      padding: padding,
      decoration: BoxDecoration(
        color: c.tarjeta,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: c.borde),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, spacing: 12, children: children),
    );
  }
}

class TituloHoja extends ConsumerWidget {
  const TituloHoja({super.key, this.icono, required this.titulo, this.derecha});

  final IconData? icono;
  final String titulo;
  final Widget? derecha;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tema = ref.watch(temaProvider);
    return Row(
      spacing: 10,
      children: [
        if (icono != null)
          Container(
            width: 36,
            height: 36,
            decoration: BoxDecoration(color: tema.c.suaveAcento, borderRadius: BorderRadius.circular(10)),
            child: Icon(icono, size: 20, color: tema.c.acento),
          ),
        Expanded(
          child: Semantics(
            header: true,
            child: Text(titulo, style: tema.f(18, peso: FontWeight.w700)),
          ),
        ),
        ?derecha,
      ],
    );
  }
}

class BotonGrande extends ConsumerWidget {
  const BotonGrande({super.key, required this.titulo, required this.alPulsar, this.icono, this.fondo, this.cargando = false});

  final String titulo;
  final VoidCallback? alPulsar;
  final IconData? icono;

  /// Fondo propio (por ejemplo rojo para cerrar sesión); el texto va en blanco.
  final Color? fondo;
  final bool cargando;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tema = ref.watch(temaProvider);
    final sobre = fondo != null ? Colors.white : tema.c.sobreAcento;
    return FilledButton(
      onPressed: cargando ? null : alPulsar,
      style: FilledButton.styleFrom(
        backgroundColor: fondo ?? tema.c.acento,
        foregroundColor: sobre,
        disabledBackgroundColor: (fondo ?? tema.c.acento).withAlpha(0xB3),
        disabledForegroundColor: sobre,
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        spacing: 10,
        children: [
          if (cargando)
            SizedBox.square(dimension: 20, child: CircularProgressIndicator(strokeWidth: 2.5, color: sobre))
          else if (icono != null)
            Icon(icono, size: 20),
          Flexible(child: Text(cargando ? 'Un momento…' : titulo, textAlign: TextAlign.center)),
        ],
      ),
    );
  }
}

class Segmentos<T> extends ConsumerWidget {
  const Segmentos({super.key, required this.opciones, required this.valor, required this.alCambiar});

  final List<(T, String)> opciones;
  final T valor;
  final ValueChanged<T> alCambiar;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tema = ref.watch(temaProvider);
    final c = tema.c;
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        for (final (v, texto) in opciones)
          Semantics(
            selected: v == valor,
            button: true,
            child: Material(
              color: v == valor ? c.acento : c.tarjeta,
              shape: StadiumBorder(side: BorderSide(color: v == valor ? c.acento : c.borde)),
              child: InkWell(
                customBorder: const StadiumBorder(),
                onTap: () => alCambiar(v),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 9),
                  child: Text(
                    texto,
                    style: tema.f(14, peso: FontWeight.w600, color: v == valor ? c.sobreAcento : c.texto),
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }
}

class Vacio extends ConsumerWidget {
  const Vacio(this.texto, {super.key});

  final String texto;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tema = ref.watch(temaProvider);
    return Text(texto, style: tema.f(15, color: tema.c.suave).copyWith(height: 1.4));
  }
}

/// Anuncio del colegio (Configuración → Vista de la app): imagen, título, texto y enlace, solo en sus fechas.
class BannerAnuncio extends ConsumerWidget {
  const BannerAnuncio({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final vista = ref.watch(vistaProvider).value;
    final b = vista?.banner;
    if (vista == null || b == null) return const SizedBox.shrink();
    final tema = ref.watch(temaProvider);
    final c = tema.c;
    final api = ref.read(clienteProvider);
    final enlace = enlaceSeguro(b.enlace);
    final hayTexto = b.titulo != null || b.texto != null || enlace != null;
    return Semantics(
      link: enlace != null,
      child: Material(
        color: c.acento,
        borderRadius: BorderRadius.circular(18),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: enlace == null ? null : () => launchUrl(Uri.parse(enlace), mode: LaunchMode.externalApplication),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (b.tieneImagen)
                AspectRatio(
                  aspectRatio: 2.4,
                  child: CachedNetworkImage(
                    imageUrl: '${api.base}/app/vista/banner?v=${vista.version}',
                    httpHeaders: api.cabeceras(),
                    fit: BoxFit.cover,
                    errorWidget: (_, _, _) => const SizedBox.shrink(),
                  ),
                ),
              if (hayTexto)
                Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    spacing: 4,
                    children: [
                      if (b.titulo != null)
                        Text(
                          b.titulo!,
                          style: tema.f(18, peso: FontWeight.w700, color: c.sobreAcento),
                        ),
                      if (b.texto != null) Text(b.texto!, style: tema.f(15, color: c.sobreAcento).copyWith(height: 1.4)),
                      if (enlace != null)
                        Padding(
                          padding: const EdgeInsets.only(top: 6),
                          child: Row(
                            spacing: 6,
                            children: [
                              Text(
                                b.textoEnlace ?? 'Ver más',
                                style: tema.f(15, peso: FontWeight.w700, color: c.sobreAcento),
                              ),
                              Icon(Icons.arrow_forward, size: 18, color: c.sobreAcento),
                            ],
                          ),
                        ),
                    ],
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
