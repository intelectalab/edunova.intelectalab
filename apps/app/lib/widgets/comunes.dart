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
  const Cabecera({super.key, this.titulo, this.subtitulo, this.acciones = const [], this.alVolver});

  final String? titulo;
  final String? subtitulo;

  /// Botones a la derecha (avisos sin leer, perfil).
  final List<Widget> acciones;

  /// Flecha para volver (pantallas que se abren encima de las pestañas).
  final VoidCallback? alVolver;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tema = ref.watch(temaProvider);
    final c = tema.c;
    final estado = ref.watch(sesionProvider);
    final nombreColegio = ref.watch(vistaProvider).value?.nombre ?? estado.colegio?.nombre ?? 'Edunova';
    return Container(
      decoration: BoxDecoration(
        color: c.tarjeta,
        border: tema.acc.contraste ? Border(bottom: BorderSide(color: c.borde)) : null,
        boxShadow: tema.acc.contraste ? null : const [BoxShadow(color: Color(0x0A000000), blurRadius: 8, offset: Offset(0, 1))],
      ),
      padding: EdgeInsets.only(top: MediaQuery.paddingOf(context).top + 10, bottom: 12, left: 16, right: 16),
      child: Row(
        children: [
          if (alVolver != null)
            IconButton(
              onPressed: alVolver,
              tooltip: 'Volver',
              icon: Icon(Icons.arrow_back, color: c.acento),
            )
          else ...[
            const Escudo(tamano: 40),
            const SizedBox(width: 12),
          ],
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
                // Un subtítulo vacío ('') se omite: la pantalla ya dice lo suyo debajo.
                if ((subtitulo ?? 'x').isNotEmpty)
                  Text(
                    subtitulo ?? (titulo != null ? nombreColegio : estado.sesion?.usuario.nombreCompleto ?? ''),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: tema.f(13, color: c.suave),
                  ),
              ],
            ),
          ),
          ...acciones,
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
    final tema = ref.watch(temaProvider);
    final c = tema.c;
    return Container(
      padding: padding,
      decoration: BoxDecoration(
        color: c.tarjeta,
        borderRadius: BorderRadius.circular(radioHoja),
        // Como el kit: tarjeta blanca con una sombra apenas visible; en alto contraste, borde blanco.
        border: tema.acc.contraste ? Border.all(color: c.borde) : null,
        boxShadow: tema.acc.contraste ? null : sombraHoja,
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, spacing: 12, children: children),
    );
  }
}

/// Radio de las tarjetas y su sombra (kit v1.4: rounded-xl y shadow-sm en el azul de la marca).
const radioHoja = 14.0;
const sombraHoja = [
  BoxShadow(color: Color(0x0F1F3D5E), blurRadius: 3, offset: Offset(0, 1)),
  BoxShadow(color: Color(0x0A1F3D5E), blurRadius: 2, offset: Offset(0, 1), spreadRadius: -1),
];

/// Botón secundario de tono suave (ver la libreta, ver el récord): fondo del color del colegio muy claro.
class BotonTono extends ConsumerWidget {
  const BotonTono({super.key, required this.titulo, required this.alPulsar, this.icono});

  final String titulo;
  final VoidCallback? alPulsar;
  final IconData? icono;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tema = ref.watch(temaProvider);
    final c = tema.c;
    return Material(
      color: tema.acc.contraste ? c.tarjeta : c.acento.withAlpha(0x1F),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(10),
        side: tema.acc.contraste ? BorderSide(color: c.borde) : BorderSide.none,
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(10),
        onTap: alPulsar,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 46),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              spacing: 8,
              children: [
                Flexible(
                  child: Text(
                    titulo,
                    textAlign: TextAlign.center,
                    style: tema.f(15, peso: FontWeight.w600, color: c.acento),
                  ),
                ),
                if (icono != null) Icon(icono, size: 18, color: c.acento),
              ],
            ),
          ),
        ),
      ),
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
    final titular = Row(
      spacing: 10,
      children: [
        if (icono != null)
          Container(
            width: 36,
            height: 36,
            decoration: BoxDecoration(color: tema.c.acento.withAlpha(0x17), borderRadius: BorderRadius.circular(10)),
            child: Icon(icono, size: 20, color: tema.c.acento),
          ),
        Expanded(
          child: Semantics(
            header: true,
            child: Text(titulo, style: tema.f(18, peso: FontWeight.w700)),
          ),
        ),
        if (!letraGrande(context)) ?derecha,
      ],
    );
    // Con letra grande la etiqueta de la derecha baja a su propia línea: así el título no se parte a media palabra.
    if (derecha == null || !letraGrande(context)) return titular;
    return Column(crossAxisAlignment: CrossAxisAlignment.start, spacing: 8, children: [titular, derecha!]);
  }
}

/// La persona eligió letra grande (en la app o en el teléfono): las filas apretadas pasan a columnas.
bool letraGrande(BuildContext context) => MediaQuery.textScalerOf(context).scale(10) > 11.5;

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
      // Mientras carga, solo el indicador (con su nombre para lectores de pantalla): el texto «Un momento…» junto al
      // indicador se partía en dos líneas en los botones angostos (mitad de ancho).
      child: cargando
          ? Semantics(
              label: 'Un momento…',
              child: SizedBox.square(dimension: 22, child: CircularProgressIndicator(strokeWidth: 2.5, color: sobre)),
            )
          : Row(
              mainAxisSize: MainAxisSize.min,
              spacing: 10,
              children: [
                if (icono != null) Icon(icono, size: 20),
                Flexible(child: Text(titulo, textAlign: TextAlign.center)),
              ],
            ),
    );
  }
}

class Segmentos<T> extends ConsumerStatefulWidget {
  const Segmentos({super.key, required this.opciones, required this.valor, required this.alCambiar});

  final List<(T, String)> opciones;
  final T valor;
  final ValueChanged<T> alCambiar;

  @override
  ConsumerState<Segmentos<T>> createState() => _SegmentosState<T>();
}

class _SegmentosState<T> extends ConsumerState<Segmentos<T>> {
  final _elegido = GlobalKey();
  Object? _mostrado;

  @override
  Widget build(BuildContext context) {
    final tema = ref.watch(temaProvider);
    final c = tema.c;
    // La opción elegida siempre a la vista (p. ej. el bimestre en curso, que suele ser el último).
    // También al cambiar el tamaño de letra (las opciones se ensanchan).
    final clave = (widget.valor, MediaQuery.textScalerOf(context).scale(10));
    if (_mostrado != clave) {
      _mostrado = clave;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        final ctx = _elegido.currentContext;
        if (ctx != null && ctx.mounted) {
          Scrollable.ensureVisible(ctx, alignmentPolicy: ScrollPositionAlignmentPolicy.keepVisibleAtEnd, duration: const Duration(milliseconds: 200));
        }
      });
    }
    // Una sola fila que se desliza (como las pestañas del kit): no se parte en dos líneas.
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        spacing: 8,
        children: [
          for (final (v, texto) in widget.opciones)
            Semantics(
              key: v == widget.valor ? _elegido : null,
              selected: v == widget.valor,
              button: true,
              child: Material(
                color: v == widget.valor ? c.acento : c.tarjeta,
                shape: StadiumBorder(side: BorderSide(color: v == widget.valor ? c.acento : c.borde)),
                child: InkWell(
                  customBorder: const StadiumBorder(),
                  onTap: () => widget.alCambiar(v),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 9),
                    child: Text(
                      texto,
                      style: tema.f(14, peso: FontWeight.w600, color: v == widget.valor ? c.sobreAcento : c.texto),
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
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

/// Etiqueta de color (al día, vencido, nota…).
class Insignia extends ConsumerWidget {
  const Insignia(this.texto, this.tono, {super.key});

  final String texto;
  final Tono tono;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tema = ref.watch(temaProvider);
    final k = tonos[tono]!;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: tema.acc.contraste ? Colors.black : k.fondo,
        borderRadius: BorderRadius.circular(999),
        border: tema.acc.contraste ? Border.all(color: Colors.white) : null,
      ),
      child: Text(
        texto,
        style: tema.f(13, peso: FontWeight.w700, color: tema.acc.contraste ? Colors.white : k.texto),
      ),
    );
  }
}

/// Color de un tono que se lee también en alto contraste.
Color colorTono(TemaApp tema, Tono t) => tema.acc.contraste ? tema.c.texto : tonos[t]!.texto;

/// Enlace con flecha al pie de una hoja («Ver todas las notas»).
class Enlace extends ConsumerWidget {
  const Enlace(this.texto, {super.key, required this.alPulsar, this.icono = Icons.arrow_forward});

  final String texto;
  final VoidCallback alPulsar;

  /// Flecha a la derecha si abre otra pantalla; para mostrar u ocultar algo aquí mismo, un chevrón.
  final IconData icono;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tema = ref.watch(temaProvider);
    return Semantics(
      link: true,
      child: InkWell(
        onTap: alPulsar,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 6),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  texto,
                  style: tema.f(15, peso: FontWeight.w600, color: tema.c.acento),
                ),
              ),
              Icon(icono, size: 18, color: tema.c.acento),
            ],
          ),
        ),
      ),
    );
  }
}

/// Botón secundario con borde del color del colegio.
class BotonBorde extends ConsumerWidget {
  const BotonBorde({super.key, required this.titulo, required this.alPulsar, this.icono, this.color});

  final String titulo;
  final VoidCallback? alPulsar;
  final IconData? icono;
  final Color? color;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tema = ref.watch(temaProvider);
    final k = color ?? tema.c.acento;
    return OutlinedButton(
      onPressed: alPulsar,
      style: OutlinedButton.styleFrom(
        foregroundColor: k,
        side: BorderSide(color: alPulsar == null ? tema.c.borde : k, width: 1.5),
        minimumSize: const Size(0, 50),
        padding: const EdgeInsets.symmetric(horizontal: 14),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        textStyle: tema.f(15, peso: FontWeight.w600),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        spacing: 8,
        children: [
          if (icono != null) Icon(icono, size: 20),
          Flexible(child: Text(titulo, textAlign: TextAlign.center)),
        ],
      ),
    );
  }
}

/// Campo de texto con su etiqueta arriba.
class Campo extends ConsumerWidget {
  const Campo({
    super.key,
    required this.etiqueta,
    required this.valor,
    required this.alCambiar,
    this.lineas = 1,
    this.teclado,
    this.pista,
    this.mayusculas = false,
  });

  final String etiqueta;
  final String valor;
  final ValueChanged<String> alCambiar;
  final int lineas;
  final TextInputType? teclado;
  final String? pista;
  final bool mayusculas;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tema = ref.watch(temaProvider);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 6,
      children: [
        Text(etiqueta, style: tema.f(14, peso: FontWeight.w600)),
        TextFormField(
          initialValue: valor,
          onChanged: alCambiar,
          minLines: lineas,
          maxLines: lineas == 1 ? 1 : lineas + 3,
          keyboardType: teclado ?? (lineas > 1 ? TextInputType.multiline : null),
          textCapitalization: mayusculas ? TextCapitalization.characters : TextCapitalization.sentences,
          style: tema.f(16),
          decoration: InputDecoration(hintText: pista, semanticCounterText: etiqueta),
        ),
      ],
    );
  }
}

/// Opciones en fichas para elegir una (hijo, tipo de trámite, quién recoge).
class Fichas<T> extends ConsumerWidget {
  const Fichas({super.key, required this.opciones, required this.valor, required this.alElegir});

  final List<(T, String)> opciones;
  final T? valor;
  final ValueChanged<T> alElegir;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tema = ref.watch(temaProvider);
    final c = tema.c;
    return Wrap(
      spacing: 6,
      runSpacing: 6,
      children: [
        for (final (v, texto) in opciones)
          Semantics(
            selected: v == valor,
            button: true,
            child: Material(
              color: v == valor ? c.acento : Colors.transparent,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(10),
                side: BorderSide(color: c.acento),
              ),
              child: InkWell(
                borderRadius: BorderRadius.circular(10),
                onTap: () => alElegir(v),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                  child: Text(
                    texto,
                    style: tema.f(14, peso: FontWeight.w600, color: v == valor ? c.sobreAcento : c.acento),
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }
}

/// Fila de texto con un separador arriba (listas dentro de una hoja).
class Fila extends ConsumerWidget {
  const Fila({super.key, required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = ref.watch(temaProvider).c;
    return Container(
      padding: const EdgeInsets.only(top: 10),
      decoration: BoxDecoration(
        border: Border(top: BorderSide(color: c.borde)),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, spacing: 4, children: children),
    );
  }
}

/// Abre los enlaces fuera de la app; las pruebas lo reemplazan para ver qué se abrió.
Future<bool> Function(Uri) lanzador = (u) => launchUrl(u, mode: LaunchMode.externalApplication);

/// Abre un enlace (pago, PDF, documento) en el navegador o la app que corresponda.
Future<void> abrirEnlace(String url) async {
  if (!await lanzador(Uri.parse(url))) {
    throw const ErrorApi('No se pudo abrir el enlace en el teléfono.', 0);
  }
}

/// Una clase del día (como el kit): recuadro de tono suave con la hora, el curso y el docente; la que está en
/// curso lleva la raya del color del colegio y la ficha «En curso ahora».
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
      padding: const EdgeInsets.fromLTRB(14, 10, 12, 10),
      decoration: BoxDecoration(
        color: tema.acc.contraste ? c.tarjeta : c.acento.withAlpha(enCurso ? 0x1A : 0x0D),
        borderRadius: BorderRadius.circular(10),
        border: tema.acc.contraste
            ? Border.all(color: c.borde, width: enCurso ? 3 : 1)
            : Border(left: BorderSide(color: enCurso ? c.acento : Colors.transparent, width: 4)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: 2,
        children: [
          // Wrap: en pantallas angostas (o letra grande) la ficha «En curso ahora» baja de línea en vez de desbordar.
          Wrap(
            spacing: 8,
            runSpacing: 4,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text(
                '$inicio – $fin',
                style: tema.f(13, peso: FontWeight.w600, color: enCurso ? c.acento : c.suave),
              ),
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
