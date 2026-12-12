import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../logica/familia.dart';
import '../logica/json.dart';
import '../logica/mensajes.dart';
import '../logica/navegacion.dart';
import '../nucleo/api.dart';
import '../nucleo/familia.dart';
import '../nucleo/sesion.dart';
import '../tema/paleta.dart';
import '../widgets/comunes.dart';
import 'familia/academico.dart' show tomarFoto;
import 'familia/piezas.dart';

// Mensajes en la app (S38, COM-H03): la familia conversa con el tutor, los docentes de sus hijos y dirección;
// el docente responde desde el celular. Las fotos van como archivo confidencial: solo las ven los de la conversación.

const rutaBandeja = '/conversaciones';

void abrirBandeja(BuildContext context) => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const BandejaMensajes()));

void abrirConversacion(BuildContext context, int id) => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => ConversacionPantalla(id: id)));

String _cuando(String iso) {
  final f = leerFecha(iso).toLocal();
  final hoy = DateTime.now();
  return f.year == hoy.year && f.month == hoy.month && f.day == hoy.day ? horaDe(iso) : fechaLarga(hoyIso(f));
}

/// Tarjeta de acceso a los mensajes con los no leídos (Avisos de la familia, inicio del docente).
class AccesoMensajes extends ConsumerWidget {
  const AccesoMensajes({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tema = ref.watch(temaProvider);
    final sinLeer = totalSinLeer(lista(mapa(ref.watch(consultaProvider(rutaBandeja)).value)['data']));
    final familia = ref.watch(grupoProvider) == Grupo.familia;
    return Semantics(
      button: true,
      label: sinLeer > 0 ? 'Mensajes, $sinLeer sin leer' : 'Mensajes',
      excludeSemantics: true,
      child: InkWell(
        borderRadius: BorderRadius.circular(18),
        onTap: () => abrirBandeja(context),
        child: Hoja(
          children: [
            TituloHoja(
              icono: Icons.forum_outlined,
              titulo: 'Mensajes',
              derecha: sinLeer > 0 ? Insignia('$sinLeer sin leer', Tono.bien) : Icon(Icons.chevron_right, color: tema.c.suave),
            ),
            Text(
              familia ? 'Conversa con el tutor, los docentes de tus hijos y dirección.' : 'Mensajes de las familias de tus secciones.',
              style: tema.f(14, color: tema.c.suave),
            ),
          ],
        ),
      ),
    );
  }
}

/// Bandeja: conversaciones con el último mensaje y los no leídos; la familia puede empezar una nueva.
class BandejaMensajes extends ConsumerStatefulWidget {
  const BandejaMensajes({super.key});

  @override
  ConsumerState<BandejaMensajes> createState() => _BandejaMensajesState();
}

class _BandejaMensajesState extends ConsumerState<BandejaMensajes> {
  var _nuevo = false;

  Future<void> _abrir(int id) async {
    await Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => ConversacionPantalla(id: id)));
    ref.invalidate(consultaProvider(rutaBandeja));
  }

  @override
  Widget build(BuildContext context) {
    final tema = ref.watch(temaProvider);
    final c = tema.c;
    final esFamilia = ref.watch(grupoProvider) == Grupo.familia;
    final r = ref.watch(consultaProvider(rutaBandeja));
    final datos = r.hasValue ? mapa(r.value) : null;
    final horario = horarioDesde(datos?['horario']);
    final conversaciones = lista(datos?['data']);
    return Scaffold(
      backgroundColor: c.fondo,
      body: Pantalla(
        cabecera: Cabecera(
          titulo: 'Mensajes',
          subtitulo: horario != null ? 'Atención: ${horarioTexto(horario)}' : null,
          alVolver: () => Navigator.of(context).pop(),
        ),
        alRecargar: () async => ref.invalidate(consultaProvider(rutaBandeja)),
        children: [
          if (esFamilia && !_nuevo) BotonGrande(titulo: 'Nuevo mensaje', icono: Icons.edit_outlined, alPulsar: () => setState(() => _nuevo = true)),
          if (esFamilia && _nuevo && datos != null)
            NuevoMensaje(
              contactos: mapa(datos['contactos']),
              horario: horario,
              alCancelar: () => setState(() => _nuevo = false),
              alCrear: (id) {
                setState(() => _nuevo = false);
                _abrir(id);
              },
            ),
          if (r.hasError) MensajeError(r.error is ErrorApi ? (r.error! as ErrorApi).mensaje : 'No se pudieron leer los mensajes.'),
          if (datos == null && !r.hasError) const Vacio('Cargando…'),
          if (datos != null && conversaciones.isEmpty && !_nuevo)
            Hoja(
              children: [
                Vacio(
                  esFamilia ? 'Aún no tienes conversaciones. Escribe al tutor o a un docente con «Nuevo mensaje».' : 'Aún no tienes mensajes de las familias.',
                ),
              ],
            ),
          if (conversaciones.isNotEmpty)
            Hoja(
              padding: EdgeInsets.zero,
              children: [for (final (i, cv) in conversaciones.indexed) _fila(tema, cv, primera: i == 0)],
            ),
        ],
      ),
    );
  }

  Widget _fila(TemaApp tema, Json cv, {required bool primera}) {
    final c = tema.c;
    final sinLeer = entero(cv['sin_leer']) ?? 0;
    return Semantics(
      button: true,
      label: '${cv['con'] ?? ''}, ${cv['asunto']}${sinLeer > 0 ? ', $sinLeer sin leer' : ''}',
      excludeSemantics: true,
      child: InkWell(
        onTap: () => _abrir(entero(cv['id'])!),
        child: Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            border: primera ? null : Border(top: BorderSide(color: c.borde)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: 3,
            children: [
              Row(
                spacing: 8,
                children: [
                  Expanded(
                    child: Text(
                      '${cv['con'] ?? 'Conversación'}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: tema.f(16, peso: sinLeer > 0 ? FontWeight.w700 : FontWeight.w600),
                    ),
                  ),
                  Text(
                    _cuando('${cv['updated_at']}'),
                    style: tema.f(13, peso: sinLeer > 0 ? FontWeight.w700 : FontWeight.w400, color: sinLeer > 0 ? c.acento : c.suave),
                  ),
                ],
              ),
              Text(
                '${cv['asunto']}${cv['alumno'] != null ? ' · ${cv['alumno']}' : ''}',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: tema.f(14, peso: FontWeight.w600),
              ),
              Row(
                spacing: 8,
                children: [
                  Expanded(
                    child: Text(
                      vistaPrevia(cv),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: tema.f(14, color: c.suave),
                    ),
                  ),
                  if (sinLeer > 0)
                    Container(
                      constraints: const BoxConstraints(minWidth: 22),
                      height: 22,
                      padding: const EdgeInsets.symmetric(horizontal: 6),
                      alignment: Alignment.center,
                      decoration: BoxDecoration(color: c.acento, borderRadius: BorderRadius.circular(11)),
                      child: Text(
                        '$sinLeer',
                        style: tema.f(12, peso: FontWeight.w700, color: c.sobreAcento),
                      ),
                    ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Mensaje nuevo de la familia: para quién (según el hijo elegido), asunto y mensaje.
class NuevoMensaje extends ConsumerStatefulWidget {
  const NuevoMensaje({super.key, required this.contactos, required this.horario, required this.alCancelar, required this.alCrear});

  final Json contactos;
  final HorarioAtencion? horario;
  final VoidCallback alCancelar;
  final ValueChanged<int> alCrear;

  @override
  ConsumerState<NuevoMensaje> createState() => _NuevoMensajeState();
}

class _NuevoMensajeState extends ConsumerState<NuevoMensaje> with Envio {
  Contacto? _elegido;
  int? _hijoDelElegido;
  var _asunto = '';
  var _mensaje = '';

  @override
  Widget build(BuildContext context) {
    final tema = ref.watch(temaProvider);
    final c = tema.c;
    final hijo = ref.watch(hijoProvider);
    final contactos = hijo == null ? <Contacto>[] : lista(widget.contactos['${hijo.id}']).map(Contacto.desde).toList();
    // Al cambiar de hijo se elige de nuevo el destinatario.
    final elegido = _hijoDelElegido == hijo?.id ? _elegido : null;
    return Hoja(
      children: [
        const TituloHoja(icono: Icons.edit_outlined, titulo: 'Nuevo mensaje'),
        const SelectorHijo(compacto: true),
        Text(
          'PARA',
          style: tema.f(13, peso: FontWeight.w700, color: c.suave),
        ),
        if (contactos.isEmpty) const Vacio('La sección de este hijo aún no tiene tutor ni docentes con cuenta.'),
        for (final k in contactos)
          Builder(
            builder: (_) {
              final e = etiquetaContacto(k);
              final activo = elegido?.userId == k.userId && elegido?.rol == k.rol;
              return Semantics(
                selected: activo,
                inMutuallyExclusiveGroup: true,
                child: Material(
                  color: activo ? c.suaveAcento : c.tarjeta,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                    side: BorderSide(color: activo ? c.acento : c.borde),
                  ),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(12),
                    onTap: () => setState(() {
                      _elegido = k;
                      _hijoDelElegido = hijo?.id;
                    }),
                    child: Padding(
                      padding: const EdgeInsets.all(12),
                      child: Row(
                        spacing: 10,
                        children: [
                          Icon(activo ? Icons.radio_button_checked : Icons.radio_button_off, color: activo ? c.acento : c.suave),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(e.titulo, style: tema.f(15, peso: FontWeight.w600)),
                                Text(e.detalle, style: tema.f(13, color: c.suave)),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              );
            },
          ),
        Campo(etiqueta: 'Asunto', valor: _asunto, alCambiar: (v) => _asunto = v),
        Campo(etiqueta: 'Mensaje', valor: _mensaje, lineas: 4, alCambiar: (v) => _mensaje = v),
        if (widget.horario != null)
          Text('Fuera del horario de atención (${horarioTexto(widget.horario)}) el mensaje se entrega al abrir el colegio.', style: tema.f(13, color: c.suave)),
        if (error != null) MensajeError(error),
        BotonGrande(
          titulo: 'Enviar',
          icono: Icons.send,
          cargando: enviando,
          alPulsar: () {
            final falta = errorNuevoMensaje(contacto: elegido, asunto: _asunto, mensaje: _mensaje);
            if (falta != null || hijo == null) {
              setState(() => error = falta ?? 'Elige a tu hijo.');
              return;
            }
            ejecutar(() async {
              final r = await ref
                  .read(clienteProvider)
                  .pedirMapa(
                    rutaBandeja,
                    metodo: 'POST',
                    cuerpo: {'alumno_id': hijo.id, ...destinatario(elegido!), 'asunto': _asunto.trim(), 'mensaje': _mensaje.trim()},
                  );
              widget.alCrear(entero(r['id'])!);
            });
          },
        ),
        TextButton(
          onPressed: widget.alCancelar,
          child: Text(
            'Cancelar',
            style: tema.f(15, peso: FontWeight.w600, color: c.acento),
          ),
        ),
      ],
    );
  }
}

/// Conversación tipo chat: burbujas por día, foto adjunta y estado de cada mensaje propio (se actualiza cada 10 s).
class ConversacionPantalla extends ConsumerStatefulWidget {
  const ConversacionPantalla({super.key, required this.id});

  final int id;

  @override
  ConsumerState<ConversacionPantalla> createState() => _ConversacionPantallaState();
}

class _ConversacionPantallaState extends ConsumerState<ConversacionPantalla> {
  Json? _datos;
  String? _error;

  /// Aviso informativo (no es un error): el mensaje sale en el horario de atención.
  String? _aviso;
  var _enviando = false;
  final _texto = TextEditingController();
  final _lista = ScrollController();
  Timer? _reloj;

  String get _ruta => '$rutaBandeja/${widget.id}';

  @override
  void initState() {
    super.initState();
    _cargar();
    _reloj = Timer.periodic(const Duration(seconds: 10), (_) => _cargar());
  }

  @override
  void dispose() {
    _reloj?.cancel();
    _texto.dispose();
    _lista.dispose();
    super.dispose();
  }

  void _alFinal() => WidgetsBinding.instance.addPostFrameCallback((_) {
    if (_lista.hasClients) _lista.jumpTo(_lista.position.maxScrollExtent);
  });

  void _mostrar(Json datos) {
    final antes = lista(_datos?['mensajes']).length;
    setState(() {
      _datos = datos;
      _error = null;
    });
    if (lista(datos['mensajes']).length != antes) _alFinal();
  }

  Future<void> _cargar() async {
    try {
      final r = await ref.read(clienteProvider).pedirMapa(_ruta);
      if (mounted) _mostrar(r);
    } on ErrorApi catch (e) {
      if (mounted) setState(() => _error = e.mensaje);
    }
  }

  Future<void> _enviar({String? contenido, int? archivoId}) async {
    setState(() {
      _enviando = true;
      _error = null;
    });
    try {
      final r = await ref.read(clienteProvider).pedirMapa('$_ruta/mensajes', metodo: 'POST', cuerpo: {'contenido': ?contenido, 'archivo_id': ?archivoId});
      if (!mounted) return;
      _mostrar(r);
      if (contenido != null) _texto.clear();
      setState(() => _aviso = r['entregado'] == false ? 'Se entregará en el horario de atención (${horarioTexto(horarioDesde(r['horario']))}).' : null);
    } on ErrorApi catch (e) {
      if (mounted) setState(() => _error = e.mensaje);
    } finally {
      if (mounted) setState(() => _enviando = false);
    }
  }

  Future<void> _adjuntar({required bool camara}) async {
    try {
      final foto = await tomarFoto(camara: camara);
      if (foto == null) return;
      setState(() => _enviando = true);
      final datos = FormData.fromMap({'archivo': await MultipartFile.fromFile(foto.path, filename: foto.name), 'confidencial': '1'});
      final archivo = await ref.read(clienteProvider).pedirMapa('/archivos', metodo: 'POST', cuerpo: datos);
      await _enviar(archivoId: entero(archivo['id']), contenido: _texto.text.trim().isEmpty ? null : _texto.text.trim());
    } on ErrorApi catch (e) {
      if (mounted) setState(() => _error = e.mensaje);
    } on Exception {
      if (mounted) setState(() => _error = camara ? 'Permite el uso de la cámara para enviar una foto.' : 'Permite el acceso a tus fotos para enviar una.');
    } finally {
      if (mounted) setState(() => _enviando = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final tema = ref.watch(temaProvider);
    final c = tema.c;
    final d = _datos;
    final mensajes = lista(d?['mensajes']).map(Mensaje.desde).toList();
    final docente = ref.watch(grupoProvider) == Grupo.docente;
    return Scaffold(
      backgroundColor: c.fondo,
      body: Column(
        children: [
          Cabecera(
            titulo: '${d?['con'] ?? 'Conversación'}',
            subtitulo: d == null ? null : '${d['asunto']}${d['alumno'] != null ? ' · ${d['alumno']}' : ''}',
            alVolver: () => Navigator.of(context).pop(),
          ),
          Expanded(
            child: ListView(
              controller: _lista,
              padding: const EdgeInsets.all(14),
              children: [
                if (d == null && _error == null) const Vacio('Cargando…'),
                if (d != null && mensajes.isEmpty) const Vacio('Sin mensajes todavía.'),
                for (final g in agruparPorDia(mensajes)) ...[
                  Center(
                    child: Container(
                      margin: const EdgeInsets.symmetric(vertical: 8),
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
                      decoration: BoxDecoration(color: c.tarjeta, borderRadius: BorderRadius.circular(999)),
                      child: Text(
                        g.dia,
                        style: tema.f(12, peso: FontWeight.w600, color: c.suave),
                      ),
                    ),
                  ),
                  for (final m in g.mensajes) Burbuja(mensaje: m),
                ],
              ],
            ),
          ),
          if (_error != null) Padding(padding: const EdgeInsets.symmetric(horizontal: 14), child: MensajeError(_error)),
          if (_error == null && _aviso != null)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14),
              child: Text(_aviso!, style: ref.watch(temaProvider).f(14, color: ref.watch(temaProvider).c.suave)),
            ),
          if (d?['cerrada'] == true)
            SafeArea(
              top: false,
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Text(
                  'La conversación está cerrada.',
                  textAlign: TextAlign.center,
                  style: tema.f(14, color: c.suave),
                ),
              ),
            )
          else
            Container(
              decoration: BoxDecoration(
                color: c.tarjeta,
                border: Border(top: BorderSide(color: c.borde)),
              ),
              child: SafeArea(
                top: false,
                child: Padding(
                  padding: const EdgeInsets.all(8),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      IconButton(
                        tooltip: 'Tomar foto',
                        onPressed: _enviando ? null : () => _adjuntar(camara: true),
                        icon: Icon(Icons.photo_camera_outlined, color: c.acento),
                      ),
                      IconButton(
                        tooltip: 'Enviar una foto de la galería',
                        onPressed: _enviando ? null : () => _adjuntar(camara: false),
                        icon: Icon(Icons.image_outlined, color: c.acento),
                      ),
                      Expanded(
                        child: TextField(
                          controller: _texto,
                          minLines: 1,
                          maxLines: 5,
                          maxLength: 5000,
                          onChanged: (_) => setState(() {}),
                          style: tema.f(16),
                          decoration: InputDecoration(
                            hintText: docente ? 'Responder…' : 'Escribe un mensaje…',
                            counterText: '',
                            isDense: true,
                            contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                            border: OutlineInputBorder(borderRadius: BorderRadius.circular(20)),
                          ),
                        ),
                      ),
                      const SizedBox(width: 6),
                      IconButton.filled(
                        tooltip: 'Enviar',
                        style: IconButton.styleFrom(backgroundColor: c.acento, foregroundColor: c.sobreAcento, minimumSize: const Size(44, 44)),
                        onPressed: _enviando || _texto.text.trim().isEmpty ? null : () => _enviar(contenido: _texto.text.trim()),
                        icon: const Icon(Icons.send),
                      ),
                    ],
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class Burbuja extends ConsumerWidget {
  const Burbuja({super.key, required this.mensaje});

  final Mensaje mensaje;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tema = ref.watch(temaProvider);
    final c = tema.c;
    final m = mensaje;
    final estado = estadoMensaje(m);
    final color = m.mio ? c.sobreAcento : c.texto;
    return Align(
      alignment: m.mio ? Alignment.centerRight : Alignment.centerLeft,
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: MediaQuery.sizeOf(context).width * 0.84),
        child: Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: Column(
            crossAxisAlignment: m.mio ? CrossAxisAlignment.end : CrossAxisAlignment.start,
            spacing: 2,
            children: [
              if (!m.mio)
                Padding(
                  padding: const EdgeInsets.only(left: 6),
                  child: Text(
                    m.autor,
                    style: tema.f(12, peso: FontWeight.w600, color: c.suave),
                  ),
                ),
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: m.mio ? c.acento : c.tarjeta,
                  border: m.mio ? null : Border.all(color: c.borde),
                  borderRadius: BorderRadius.only(
                    topLeft: const Radius.circular(16),
                    topRight: const Radius.circular(16),
                    bottomLeft: Radius.circular(m.mio ? 16 : 4),
                    bottomRight: Radius.circular(m.mio ? 4 : 16),
                  ),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  spacing: 6,
                  children: [
                    if (m.archivoId != null) _Adjunto(archivoId: m.archivoId!, nombre: m.adjunto, imagen: m.esImagen, color: m.mio ? c.sobreAcento : c.acento),
                    if (m.contenido.isNotEmpty) Text(m.contenido, style: tema.f(16, color: color).copyWith(height: 1.4)),
                    Align(
                      alignment: Alignment.centerRight,
                      widthFactor: 1,
                      child: Text('${horaDe(m.fecha)}${estado != null ? ' · $estado' : ''}', style: tema.f(11, color: color.withAlpha(0xD9))),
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

/// Foto o archivo de un mensaje: se pide un enlace temporal y se abre al tocarlo.
class _Adjunto extends ConsumerWidget {
  const _Adjunto({required this.archivoId, required this.nombre, required this.imagen, required this.color});

  final int archivoId;
  final String? nombre;
  final bool imagen;
  final Color color;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tema = ref.watch(temaProvider);
    final url = mapa(ref.watch(consultaProvider('/archivos/$archivoId/enlace')).value)['url'] as String?;
    if (imagen) {
      return Semantics(
        button: true,
        label: 'Foto adjunta, tocar para abrir',
        child: InkWell(
          onTap: url == null ? null : () => abrirEnlace(url),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(10),
            child: Container(
              width: 220,
              height: 220,
              color: tema.c.borde,
              child: url == null
                  ? null
                  : Image.network(
                      url,
                      fit: BoxFit.cover,
                      errorBuilder: (_, _, _) => Icon(Icons.broken_image_outlined, color: tema.c.suave),
                    ),
            ),
          ),
        ),
      );
    }
    return InkWell(
      onTap: url == null ? null : () => abrirEnlace(url),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        spacing: 6,
        children: [
          Icon(Icons.attach_file, color: color, size: 20),
          Flexible(
            child: Text(
              nombre ?? 'Archivo adjunto',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: tema.f(15, peso: FontWeight.w600, color: color).copyWith(decoration: TextDecoration.underline, decorationColor: color),
            ),
          ),
        ],
      ),
    );
  }
}
