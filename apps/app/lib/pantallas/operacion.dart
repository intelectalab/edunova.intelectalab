import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mobile_scanner/mobile_scanner.dart';

import '../logica/cifrado.dart' show sha256Hex;
import '../logica/cola.dart' show Tipo, avisoListaVieja, buscarEnLista, buscarEnRuta, describir, verificar;
import '../logica/familia.dart' show entero, fechaDeHoy, hoyIso, horaDe;
import '../logica/json.dart';
import '../logica/navegacion.dart';
import '../nucleo/api.dart';
import '../nucleo/aula.dart' show docenteProvider;
import '../nucleo/cola.dart';
import '../nucleo/familia.dart';
import '../nucleo/recorrido.dart';
import '../nucleo/sesion.dart';
import '../tema/paleta.dart';
import '../widgets/comunes.dart';
import 'familia/piezas.dart';

// Operación (S38, F5): auxiliar, portería, movilidad, enfermería y comedor. Botones grandes según el rol y la
// conexión siempre a la vista: se trabaja sin señal y lo guardado (cifrado) se envía solo al volver la conexión.

const _iconos = {
  ClaveOperacion.puerta: Icons.qr_code_scanner,
  ClaveOperacion.porteria: Icons.how_to_reg_outlined,
  ClaveOperacion.recorrido: Icons.directions_bus_outlined,
  ClaveOperacion.asistencia: Icons.check_box_outlined,
  ClaveOperacion.topico: Icons.medical_services_outlined,
  ClaveOperacion.comedor: Icons.restaurant_outlined,
};

String _ahora() => DateTime.now().toUtc().toIso8601String();

bool _documento(String d) => RegExp(r'^(\d{8}|[A-Z0-9]{9,12})$').hasMatch(d);

/// Barra fija con la conexión y los registros guardados en el teléfono que faltan enviar.
class BarraConexion extends ConsumerWidget {
  const BarraConexion({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tema = ref.watch(temaProvider);
    final red = ref.watch(colaProvider);
    final base = textoConexion(red.enLinea, red.pendientes, red.sincronizando);
    // Lo que el servidor rechazó no cuenta como «por enviar», pero se avisa (se reintenta o descarta abajo).
    final errores = red.errores.length;
    final texto = errores == 0 ? base.texto : '${base.texto} · $errores con error';
    final tono = errores == 0 ? base.tono : Tono.mal;
    final color = colorTono(tema, tono);
    return Semantics(
      liveRegion: true,
      label: texto,
      excludeSemantics: true,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        decoration: BoxDecoration(
          color: tema.acc.contraste ? tema.c.tarjeta : tonos[tono]!.fondo,
          borderRadius: BorderRadius.circular(12),
          border: tema.acc.contraste ? Border.all(color: tema.c.borde) : null,
        ),
        child: Row(
          spacing: 8,
          children: [
            Icon(red.enLinea ? Icons.cloud_done_outlined : Icons.cloud_off_outlined, color: color),
            Expanded(
              child: Text(
                texto,
                style: tema.f(15, peso: FontWeight.w700, color: color),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// EDUN-217 · Lo que quedó con error al enviar (para reintentar o descartar) y el aviso de lo sincronizado.
class EstadoConexion extends ConsumerWidget {
  const EstadoConexion({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tema = ref.watch(temaProvider);
    final red = ref.watch(colaProvider);
    final cola = ref.read(colaProvider.notifier);
    if (red.errores.isEmpty && red.mensaje == null && (red.pendientes == 0 || !red.enLinea)) return const SizedBox.shrink();
    return Hoja(
      children: [
        if (red.mensaje != null) Text(red.mensaje!, style: tema.f(14, color: tema.c.suave)),
        if (red.enLinea && red.pendientes > 0 && !red.sincronizando)
          BotonBorde(titulo: 'Enviar ahora', icono: Icons.cloud_upload_outlined, alPulsar: cola.sincronizarAhora),
        for (final o in red.errores) ...[
          Text('${describir(o)}: ${o.error}', style: tema.f(14, color: colorTono(tema, Tono.mal))),
          Row(
            spacing: 8,
            children: [
              Expanded(
                child: BotonBorde(titulo: 'Reintentar', alPulsar: () => cola.reintentar(o.id)),
              ),
              Expanded(
                child: BotonBorde(titulo: 'Descartar', color: colorTono(tema, Tono.mal), alPulsar: () => cola.descartar(o.id)),
              ),
            ],
          ),
        ],
      ],
    );
  }
}

// ── Inicio de operación: la tarea en curso arriba y, debajo, cada función con su estado real (lo guardado en el
// teléfono: lista del turno, marcas del recorrido, señal). Se usa de pie y con una mano: un toque para empezar.

/// Lo que el inicio muestra de cada función, leído del teléfono (no pide nada al servidor: sirve sin señal).
typedef ResumenTurno = ({Json? lista, Json? ruta, Map<String, String> marcas});

final resumenTurnoProvider = FutureProvider.autoDispose<ResumenTurno>((ref) async {
  final activo = ref.watch(recorridoProvider);
  final cola = ref.read(colaProvider.notifier);
  final l = await cola.leerCifrado(claveListaPorteria);
  Json? ruta;
  final marcas = <String, String>{};
  if (activo != null) {
    ruta = lista(await cola.leerCifrado(claveRutas)).where((r) => r['id'] == activo.ruta).firstOrNull;
    // Las del servidor (si la ruta se descargó con el recorrido ya iniciado) y encima las de este teléfono.
    final servidor = lista(ruta?['recorridos']).where((x) => x['id'] == activo.recorrido).map((x) => x['marcas']).firstOrNull;
    if (servidor is Map) servidor.forEach((k, v) => marcas['$k'] = '$v');
    final m = await cola.leerCifrado(claveMarcasRecorrido);
    if (m is Map && m['recorrido'] == activo.recorrido && m['marcas'] is Map) (m['marcas'] as Map).forEach((k, v) => marcas['$k'] = '$v');
  }
  return (lista: l is Map ? mapa(l) : null, ruta: ruta, marcas: marcas);
});

/// Estado de una función en una línea, con su tono (atención cuando algo impide o falta para trabajar).
({String texto, Tono tono}) estadoFuncion(ClaveOperacion fn, {required bool enLinea, Json? listaTurno}) => switch (fn) {
  ClaveOperacion.puerta => (texto: 'También sin señal: se envía después', tono: Tono.neutro),
  ClaveOperacion.asistencia => (texto: 'También sin señal: se envía después', tono: Tono.neutro),
  ClaveOperacion.porteria =>
    listaTurno == null
        ? (texto: enLinea ? 'Falta descargar la lista del turno' : 'Sin lista: hace falta señal para descargarla', tono: Tono.atencion)
        : (texto: 'Lista de las ${horaDe('${listaTurno['generado_at']}')}, ${lista(listaTurno['alumnos']).length} alumnos', tono: Tono.neutro),
  ClaveOperacion.recorrido => (texto: 'Ruta, subidas y bajadas', tono: Tono.neutro),
  ClaveOperacion.topico => enLinea ? (texto: 'Registrar una atención', tono: Tono.neutro) : (texto: 'Sin señal: se guarda lo básico', tono: Tono.neutro),
  ClaveOperacion.comedor => enLinea ? (texto: 'Marcar a quién se sirvió', tono: Tono.neutro) : (texto: 'Necesita señal', tono: Tono.atencion),
};

class InicioOperacion extends ConsumerWidget {
  const InicioOperacion({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tema = ref.watch(temaProvider);
    final c = tema.c;
    final estado = ref.watch(sesionProvider);
    final colegio = estado.colegio;
    final funciones = funcionesOperacion(colegio?.roles ?? const [], colegio?.modulos);
    if (funciones.contains(ClaveOperacion.recorrido)) ref.watch(retomarRecorridoProvider);
    final activo = ref.watch(recorridoProvider);
    final red = ref.watch(colaProvider);
    final enLinea = red.enLinea;
    // Con señal y nada por enviar no hay nada que avisar: la barra solo aparece cuando importa.
    final conAvisoDeRed = !red.enLinea || red.pendientes > 0 || red.sincronizando || red.errores.isNotEmpty;
    final resumen = ref.watch(resumenTurnoProvider).value;

    Future<void> abrir(ClaveOperacion fn) async {
      await Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => FuncionOperacion(clave: fn)));
      // Al volver: la lista, las marcas o el recorrido pudieron cambiar.
      ref.invalidate(resumenTurnoProvider);
    }

    // Arriba va lo que está en curso; si no hay nada, la primera función del rol.
    final enCurso = activo != null && funciones.contains(ClaveOperacion.recorrido);
    final principal = enCurso || funciones.isEmpty ? null : funciones.first;
    final resto = funciones.where((f) => f != principal && !(enCurso && f == ClaveOperacion.recorrido)).toList();

    return Pantalla(
      // Solo el colegio arriba: el saludo con la fecha va debajo y el mensaje de bienvenida es para las familias.
      cabecera: const CabeceraRol(subtitulo: '', conAvisos: false),
      alRecargar: ref.read(sesionProvider.notifier).refrescar,
      children: [
        if (conAvisoDeRed) const BarraConexion(),
        if (colegio?.estado == 'suspendido') const MensajeError('El acceso del colegio está pausado. Comunícate con el colegio.'),
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Hola, ${estado.sesion?.usuario.nombres ?? ''}', style: tema.f(22, peso: FontWeight.w700)),
            Text(fechaDeHoy(), style: tema.f(15, color: c.suave)),
          ],
        ),
        if (funciones.isEmpty)
          const Hoja(children: [Vacio('Tu rol no tiene funciones en la app con los módulos que usa el colegio. Tu trabajo está en la web.')]),
        if (enCurso) PanelRecorrido(activo: activo, ruta: resumen?.ruta, marcas: resumen?.marcas ?? const {}, alAbrir: () => abrir(ClaveOperacion.recorrido)),
        if (principal != null)
          _FuncionPrincipal(
            fn: principal,
            estado: estadoFuncion(principal, enLinea: enLinea, listaTurno: resumen?.lista),
            alAbrir: () => abrir(principal),
          ),
        if (resto.isNotEmpty)
          // Una sola hoja con filas y líneas finas (sin el espacio entre hijos de Hoja): se lee como una tablilla.
          DecoratedBox(
            decoration: BoxDecoration(
              color: c.tarjeta,
              borderRadius: BorderRadius.circular(radioHoja),
              border: tema.acc.contraste ? Border.all(color: c.borde) : null,
              boxShadow: tema.acc.contraste ? null : sombraHoja,
            ),
            child: Column(
              children: [
                for (final (i, fn) in resto.indexed) ...[
                  if (i > 0) Divider(height: 1, thickness: 1, indent: 72, color: c.borde),
                  _FilaFuncion(
                    fn: fn,
                    estado: estadoFuncion(fn, enLinea: enLinea, listaTurno: resumen?.lista),
                    alAbrir: () => abrir(fn),
                  ),
                ],
              ],
            ),
          ),
        // Sin el anuncio del colegio: esta es la pantalla de trabajo del personal.
        const EstadoConexion(),
      ],
    );
  }
}

/// El recorrido en curso: lo único llamativo del inicio. Cada alumno es un asiento que se llena al marcarlo, y el
/// GPS dice si las familias ven la movilidad.
class PanelRecorrido extends ConsumerWidget {
  const PanelRecorrido({super.key, required this.activo, required this.ruta, required this.marcas, required this.alAbrir});

  final RecorridoActivo activo;
  final Json? ruta;
  final Map<String, String> marcas;
  final VoidCallback alAbrir;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tema = ref.watch(temaProvider);
    final c = tema.c;
    final aviso = ref.watch(avisoUbicacionProvider);
    final enLinea = ref.watch(colaProvider.select((r) => r.enLinea));
    final alumnos = lista(ruta?['alumnos']);
    final tipos = [for (final a in alumnos) marcas['${a['asignacion_id']}']];
    final listos = tipos.where((t) => t == 'subio' || t == 'bajo').length;
    final noSubieron = tipos.where((t) => t == 'no_subio').length;
    final faltan = tipos.where((t) => t == null).length;
    final vuelta = activo.sentido == 'vuelta';
    final cuenta = [
      '$listos ${vuelta ? (listos == 1 ? 'bajó' : 'bajaron') : (listos == 1 ? 'subió' : 'subieron')}',
      if (noSubieron > 0) '$noSubieron no ${noSubieron == 1 ? 'subió' : 'subieron'}',
      if (faltan > 0) '$faltan por marcar',
    ].join(', ');
    final sobre = c.sobreAcento;
    return Semantics(
      container: true,
      label:
          'Recorrido en curso: ${ruta?['nombre'] ?? 'tu ruta'}, ${vuelta ? 'vuelta' : 'ida'}. ${alumnos.isEmpty ? '' : '$cuenta. '}'
          '${aviso ?? (enLinea ? 'Las familias ven la movilidad.' : '$textoSinSenal.')}',
      child: Material(
        color: c.acento,
        borderRadius: BorderRadius.circular(18),
        child: InkWell(
          borderRadius: BorderRadius.circular(18),
          onTap: alAbrir,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(18, 16, 18, 16),
            child: ExcludeSemantics(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: 12,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    spacing: 12,
                    children: [
                      Icon(Icons.directions_bus_rounded, size: 30, color: sobre),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Recorrido en curso',
                              style: tema.f(14, peso: FontWeight.w600, color: sobre.withAlpha(0xD9)),
                            ),
                            Text(
                              '${ruta?['nombre'] ?? 'Tu ruta'}, ${vuelta ? 'vuelta' : 'ida'}',
                              style: tema.f(20, peso: FontWeight.w700, color: sobre),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  if (alumnos.isNotEmpty) ...[
                    // Un asiento por alumno se lee bien en rutas chicas; en las grandes, una barra por tramos.
                    if (tipos.length <= maxAsientos)
                      Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        children: [for (final t in tipos) _Asiento(tipo: t, color: sobre)],
                      )
                    else
                      _BarraAvance(listos: listos, noSubieron: noSubieron, faltan: faltan, color: sobre),
                    Text(
                      cuenta,
                      style: tema.f(15, peso: FontWeight.w600, color: sobre),
                    ),
                  ],
                  // El GPS: en verde claro si comparte; si no, el aviso sobre fondo blanco para que no se pierda.
                  if (aviso == null)
                    Row(
                      spacing: 8,
                      children: [
                        // Sin señal las posiciones se guardan y salen después: decirlo, en vez de «las familias ven».
                        enLinea ? _Pulso(color: sobre) : Icon(Icons.cloud_off_outlined, size: 18, color: sobre),
                        Expanded(
                          child: Text(enLinea ? 'Las familias ven la movilidad' : textoSinSenal, style: tema.f(15, color: sobre)),
                        ),
                      ],
                    )
                  else
                    Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(color: c.tarjeta, borderRadius: BorderRadius.circular(10)),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        spacing: 8,
                        children: [
                          Icon(Icons.location_off_outlined, size: 22, color: colorTono(tema, Tono.mal)),
                          Expanded(
                            child: Text(
                              aviso,
                              style: tema.f(14, peso: FontWeight.w600, color: colorTono(tema, Tono.mal)),
                            ),
                          ),
                        ],
                      ),
                    ),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.end,
                    spacing: 4,
                    children: [
                      Flexible(
                        child: Text(
                          'Abrir la ruta',
                          style: tema.f(16, peso: FontWeight.w700, color: sobre),
                        ),
                      ),
                      Icon(Icons.chevron_right, size: 24, color: sobre),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Un alumno de la ruta: lleno si subió (o bajó), tachado si no subió, vacío si falta marcarlo.
/// Lo que dice el panel sin señal: la ubicación no llega a las familias hasta que vuelva la conexión.
const textoSinSenal = 'Sin señal: la ubicación se envía al volver';

/// Desde cuántos alumnos el panel deja los asientos y muestra la barra de avance.
const maxAsientos = 20;

/// Barra de la ruta en tres tramos: los que ya subieron (lleno), los que no subieron (medio) y los que faltan (tenue).
class _BarraAvance extends StatelessWidget {
  const _BarraAvance({required this.listos, required this.noSubieron, required this.faltan, required this.color});

  final int listos;
  final int noSubieron;
  final int faltan;
  final Color color;

  @override
  Widget build(BuildContext context) {
    Widget tramo(int n, int alfa) => n == 0
        ? const SizedBox.shrink()
        : Expanded(
            flex: n,
            child: ColoredBox(color: color.withAlpha(alfa)),
          );
    return ClipRRect(
      borderRadius: BorderRadius.circular(6),
      child: SizedBox(height: 12, child: Row(spacing: 2, children: [tramo(listos, 0xFF), tramo(noSubieron, 0x80), tramo(faltan, 0x33)])),
    );
  }
}

class _Asiento extends StatelessWidget {
  const _Asiento({required this.tipo, required this.color});

  final String? tipo;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final listo = tipo == 'subio' || tipo == 'bajo';
    return Container(
      width: 22,
      height: 22,
      decoration: BoxDecoration(
        color: listo ? color : Colors.transparent,
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: color.withAlpha(listo ? 0xFF : 0x99), width: 2),
      ),
      child: tipo == 'no_subio' ? Icon(Icons.close, size: 14, color: color.withAlpha(0xB3)) : null,
    );
  }
}

/// Punto que late mientras se comparte la ubicación (quieto si el teléfono pide menos movimiento).
class _Pulso extends StatefulWidget {
  const _Pulso({required this.color});

  final Color color;

  @override
  State<_Pulso> createState() => _PulsoState();
}

class _PulsoState extends State<_Pulso> with SingleTickerProviderStateMixin {
  late final _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 1600));

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context)) {
      _c.stop();
    } else if (!_c.isAnimating) {
      unawaited(_c.repeat());
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => SizedBox(
    width: 22,
    height: 22,
    child: AnimatedBuilder(
      animation: _c,
      builder: (_, _) => Stack(
        alignment: Alignment.center,
        children: [
          Container(
            width: 10 + 12 * _c.value,
            height: 10 + 12 * _c.value,
            decoration: BoxDecoration(shape: BoxShape.circle, color: widget.color.withAlpha((0x66 * (1 - _c.value)).round())),
          ),
          Container(
            width: 10,
            height: 10,
            decoration: BoxDecoration(shape: BoxShape.circle, color: widget.color),
          ),
        ],
      ),
    ),
  );
}

/// La función principal del rol cuando no hay nada en curso: el botón grande del color del colegio.
class _FuncionPrincipal extends ConsumerWidget {
  const _FuncionPrincipal({required this.fn, required this.estado, required this.alAbrir});

  final ClaveOperacion fn;
  final ({String texto, Tono tono}) estado;
  final VoidCallback alAbrir;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tema = ref.watch(temaProvider);
    final c = tema.c;
    final sobre = c.sobreAcento;
    return Semantics(
      button: true,
      label: '${fn.titulo}. ${estado.texto}',
      excludeSemantics: true,
      child: Material(
        color: c.acento,
        borderRadius: BorderRadius.circular(18),
        child: InkWell(
          borderRadius: BorderRadius.circular(18),
          onTap: alAbrir,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(18, 20, 14, 20),
            child: Row(
              spacing: 14,
              children: [
                Icon(_iconos[fn], size: 40, color: sobre),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    spacing: 2,
                    children: [
                      Text(
                        fn.titulo,
                        style: tema.f(21, peso: FontWeight.w700, color: sobre),
                      ),
                      Text(
                        estado.texto,
                        style: tema.f(15, peso: estado.tono == Tono.atencion ? FontWeight.w700 : FontWeight.w400, color: sobre),
                      ),
                    ],
                  ),
                ),
                Icon(Icons.chevron_right, size: 28, color: sobre),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Otra función del rol: una fila de la hoja, con su estado debajo del nombre.
class _FilaFuncion extends ConsumerWidget {
  const _FilaFuncion({required this.fn, required this.estado, required this.alAbrir});

  final ClaveOperacion fn;
  final ({String texto, Tono tono}) estado;
  final VoidCallback alAbrir;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tema = ref.watch(temaProvider);
    final c = tema.c;
    final atencion = estado.tono == Tono.atencion;
    return Semantics(
      button: true,
      label: '${fn.titulo}. ${estado.texto}',
      excludeSemantics: true,
      child: InkWell(
        onTap: alAbrir,
        borderRadius: BorderRadius.circular(radioHoja),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 68),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 10, 12),
            child: Row(
              spacing: 14,
              children: [
                Container(
                  width: 42,
                  height: 42,
                  decoration: BoxDecoration(color: c.suaveAcento, borderRadius: BorderRadius.circular(12)),
                  child: Icon(_iconos[fn], size: 24, color: c.acento),
                ),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    spacing: 2,
                    children: [
                      Text(fn.titulo, style: tema.f(17, peso: FontWeight.w700)),
                      Row(
                        spacing: 6,
                        children: [
                          if (atencion) Icon(Icons.error_outline, size: 16, color: colorTono(tema, Tono.atencion)),
                          Flexible(
                            child: Text(
                              estado.texto,
                              style: tema.f(14, peso: atencion ? FontWeight.w600 : FontWeight.w400, color: atencion ? colorTono(tema, Tono.atencion) : c.suave),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                Icon(Icons.chevron_right, size: 24, color: c.suave),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// La función elegida, encima del inicio, con la barra de conexión arriba.
class FuncionOperacion extends ConsumerWidget {
  const FuncionOperacion({super.key, required this.clave});

  final ClaveOperacion clave;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = ref.watch(temaProvider).c;
    // Con el recorrido ya iniciado, el título dice lo que pasa y no la acción del menú.
    final enCurso = clave == ClaveOperacion.recorrido && ref.watch(recorridoProvider) != null;
    return Scaffold(
      backgroundColor: c.fondo,
      body: Pantalla(
        cabecera: Cabecera(titulo: enCurso ? 'Recorrido en curso' : clave.titulo, alVolver: () => Navigator.of(context).pop()),
        children: [
          const BarraConexion(),
          switch (clave) {
            ClaveOperacion.asistencia => const TomarAsistencia(),
            ClaveOperacion.puerta => const Puerta(),
            ClaveOperacion.porteria => const Porteria(),
            ClaveOperacion.recorrido => const Recorrido(),
            ClaveOperacion.topico => const Topico(),
            ClaveOperacion.comedor => const PaseComedor(),
          },
          const EstadoConexion(),
        ],
      ),
    );
  }
}

// ── Escáner del QR del carné (cámara).

/// Cámara que lee el QR del carné; la misma lectura seguida se ignora 2,5 s.
class Escaner extends StatefulWidget {
  const Escaner({super.key, required this.alLeer, this.alto = 260});

  final ValueChanged<String> alLeer;
  final double alto;

  @override
  State<Escaner> createState() => _EscanerState();
}

class _EscanerState extends State<Escaner> {
  final _control = MobileScannerController(formats: const [BarcodeFormat.qrCode]);
  String? _ultimo;
  Timer? _olvidar;

  @override
  void dispose() {
    _olvidar?.cancel();
    _control.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ClipRRect(
    borderRadius: BorderRadius.circular(12),
    child: SizedBox(
      height: widget.alto,
      child: MobileScanner(
        controller: _control,
        errorBuilder: (_, _) => const ColoredBox(
          color: Colors.black,
          child: Center(
            child: Padding(
              padding: EdgeInsets.all(16),
              child: Text(
                'Da permiso de cámara para escanear los carnés.',
                textAlign: TextAlign.center,
                style: TextStyle(color: Colors.white),
              ),
            ),
          ),
        ),
        onDetect: (captura) {
          final codigo = captura.barcodes.map((b) => b.rawValue).whereType<String>().firstOrNull;
          if (codigo == null || codigo == _ultimo) return;
          _ultimo = codigo;
          _olvidar?.cancel();
          _olvidar = Timer(const Duration(milliseconds: 2500), () => _ultimo = null);
          widget.alLeer(codigo);
        },
      ),
    ),
  );
}

/// Abrir y cerrar el escáner con un botón.
class _ConEscaner extends StatefulWidget {
  const _ConEscaner({required this.alLeer});

  final ValueChanged<String> alLeer;

  @override
  State<_ConEscaner> createState() => _ConEscanerState();
}

class _ConEscanerState extends State<_ConEscaner> {
  var _activo = false;

  @override
  Widget build(BuildContext context) => _activo
      ? Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 10,
          children: [
            Escaner(alLeer: widget.alLeer),
            BotonBorde(titulo: 'Cerrar escáner', alPulsar: () => setState(() => _activo = false)),
          ],
        )
      : BotonGrande(titulo: 'Abrir escáner', icono: Icons.qr_code_scanner, alPulsar: () => setState(() => _activo = true));
}

// ── Asistencia de la sección (EDUN-94): todos presentes por defecto; sin señal se guarda cifrada en la cola.

class TomarAsistencia extends ConsumerStatefulWidget {
  const TomarAsistencia({super.key});

  @override
  ConsumerState<TomarAsistencia> createState() => _TomarAsistenciaState();
}

class _TomarAsistenciaState extends ConsumerState<TomarAsistencia> with Envio {
  List<Json>? _secciones;
  int? _seccion;
  List<({int id, String nombre, String estado})>? _alumnos;
  String? _mensaje;
  var _diaDeClases = true;

  @override
  void initState() {
    super.initState();
    _cargarSecciones();
  }

  /// Las secciones y sus alumnos se guardan cifrados al cargarlos con señal: así se toma asistencia aunque la
  /// app se abra sin conexión.
  Future<void> _cargarSecciones() async {
    try {
      final r = await ref.read(colaProvider.notifier).pedirConRespaldo('/asistencia/secciones', claveSecciones);
      if (!mounted) return;
      final secciones = lista(mapa(r)['data']);
      setState(() => _secciones = secciones);
      final pedido = ref.read(seccionAsistenciaProvider);
      if (_seccion == null && pedido == null && secciones.isNotEmpty) await _cargar(entero(secciones.first['id'])!);
    } on ErrorApi catch (e) {
      if (mounted) setState(() => error = e.mensaje);
    }
  }

  Future<void> _cargar(int seccion) async {
    setState(() {
      _seccion = seccion;
      _alumnos = null;
      _mensaje = null;
      _diaDeClases = true;
      error = null;
    });
    final cola = ref.read(colaProvider.notifier);
    final hoy = hoyIso();
    List<Json> alumnos;
    var guardada = false;
    try {
      final r = await ref.read(clienteProvider).pedirMapa('/asistencia/secciones/$seccion?fecha=$hoy');
      alumnos = lista(r['alumnos']);
      if (mounted) setState(() => _diaDeClases = r['dia_de_clases'] != false);
      final todas = mapa(await cola.leerCifrado(claveAlumnosSeccion));
      await cola.guardarCifrado(claveAlumnosSeccion, {
        ...todas,
        '$seccion': {'fecha': hoy, 'alumnos': alumnos},
      });
    } on ErrorApi catch (e) {
      final copia = mapa(mapa(await cola.leerCifrado(claveAlumnosSeccion))['$seccion']);
      if (e.estado != 0 || copia.isEmpty) {
        if (mounted) setState(() => error = e.estado == 0 ? 'Sin conexión y sin la lista de esta sección guardada en el teléfono.' : e.mensaje);
        return;
      }
      // Lista guardada: si es de otro día, todos presentes.
      alumnos = [
        for (final a in lista(copia['alumnos'])) {...a, if (copia['fecha'] != hoy) 'estado': 'P'},
      ];
      guardada = true;
    }
    if (mounted && _seccion == seccion) {
      setState(() {
        _alumnos = [for (final a in alumnos) (id: entero(a['id'])!, nombre: '${a['nombre']}', estado: '${a['estado'] ?? 'P'}')];
        if (guardada) _mensaje = 'Sin conexión: usas la lista guardada en el teléfono.';
      });
    }
  }

  Future<void> _guardar(List<({int id, String nombre, String estado})> alumnos) => ejecutar(() async {
    final ahora = _ahora();
    final lote = {
      'seccion_id': _seccion,
      'fecha': hoyIso(),
      'registros': [
        for (final a in alumnos) {'alumno_id': a.id, 'estado': a.estado, 'registrado_at': ahora},
      ],
    };
    final cola = ref.read(colaProvider.notifier);
    Future<void> aCola() async {
      await cola.guardarLista(lote);
      setState(() => _mensaje = 'Sin conexión: la lista quedó guardada (cifrada) en el teléfono y se enviará al volver la señal.');
    }

    if (!ref.read(colaProvider).enLinea) return aCola();
    try {
      await ref
          .read(clienteProvider)
          .pedir('/asistencia/secciones/$_seccion', metodo: 'PUT', cuerpo: {'fecha': lote['fecha'], 'origen': 'movil', 'registros': lote['registros']});
      setState(() => _mensaje = 'Asistencia guardada.');
      ref.invalidate(docenteProvider);
    } on ErrorApi catch (e) {
      if (e.estado != 0) rethrow;
      await aCola();
    }
  });

  @override
  Widget build(BuildContext context) {
    final tema = ref.watch(temaProvider);
    final c = tema.c;
    // El inicio del docente pidió una sección (clase de hoy o aviso de asistencia por tomar).
    final pedido = ref.watch(seccionAsistenciaProvider);
    if (pedido != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        ref.read(seccionAsistenciaProvider.notifier).fijar(null);
        _cargar(pedido);
      });
    }
    final secciones = _secciones;
    if (secciones == null) return error != null ? Hoja(children: [MensajeError(error)]) : const Vacio('Cargando…');
    if (secciones.isEmpty) return const Hoja(children: [Vacio('No tienes secciones asignadas.')]);
    return Builder(
      builder: (_) {
        final alumnos = _alumnos;
        return Hoja(
          children: [
            const TituloHoja(icono: Icons.check_box_outlined, titulo: 'Asistencia de hoy'),
            Fichas(opciones: [for (final s in secciones) (entero(s['id'])!, '${s['nombre']}')], valor: _seccion, alElegir: _cargar),
            if (!_diaDeClases) const AvisoSinClases('Hoy no es día de clases. Si hay clase de recuperación, puedes registrarla igual.'),
            Text('Toca a un alumno para cambiar: P → T → F.', style: tema.f(14, color: c.suave)),
            if (alumnos == null && error == null) const Vacio('Cargando…'),
            for (final (i, a) in (alumnos ?? const <({int id, String nombre, String estado})>[]).indexed)
              Semantics(
                button: true,
                label: '${a.nombre}: ${const {'P': 'presente', 'T': 'tardanza', 'F': 'falta', 'J': 'justificada'}[a.estado] ?? a.estado}',
                excludeSemantics: true,
                child: InkWell(
                  onTap: a.estado == 'J'
                      ? null
                      : () => setState(() => _alumnos![i] = (id: a.id, nombre: a.nombre, estado: const {'P': 'T', 'T': 'F'}[a.estado] ?? 'P')),
                  child: Fila(
                    children: [
                      Row(
                        children: [
                          Expanded(child: Text(a.nombre, style: tema.f(16))),
                          Insignia(a.estado, const {'P': Tono.bien, 'T': Tono.atencion, 'F': Tono.mal}[a.estado] ?? Tono.neutro),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            if (alumnos != null && alumnos.isNotEmpty)
              BotonGrande(titulo: 'Guardar asistencia', icono: Icons.save_outlined, cargando: enviando, alPulsar: () => _guardar(alumnos)),
            if (_mensaje != null)
              Text(
                _mensaje!,
                style: tema.f(15, peso: FontWeight.w600, color: colorTono(tema, Tono.bien)),
              ),
            if (error != null) MensajeError(error),
          ],
        );
      },
    );
  }
}

/// Aviso de un día sin clases (sábado, domingo, feriado o fuera del año escolar): informa y no bloquea.
class AvisoSinClases extends ConsumerWidget {
  const AvisoSinClases(this.texto, {super.key});

  final String texto;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tema = ref.watch(temaProvider);
    final color = colorTono(tema, Tono.atencion);
    return Semantics(
      container: true,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(top: 2, right: 8),
            child: Icon(Icons.event_busy_outlined, size: 20, color: color),
          ),
          Expanded(
            child: Text(
              texto,
              style: tema.f(15, peso: FontWeight.w600, color: color),
            ),
          ),
        ],
      ),
    );
  }
}

// ── Puerta (EDUN-95 / 186): llegada con el QR del carné o el DNI; sin señal se guarda la lectura con su hora.

class Puerta extends ConsumerStatefulWidget {
  const Puerta({super.key});

  @override
  ConsumerState<Puerta> createState() => _PuertaState();
}

class _PuertaState extends ConsumerState<Puerta> {
  var _dni = '';
  var _campo = 0;
  ({String texto, Tono tono})? _resultado;

  Future<void> _leer(String codigo) async {
    final leido = DateTime.now();
    final cola = ref.read(colaProvider.notifier);
    Future<void> aCola() async {
      await cola.guardarLectura({'codigo': codigo, 'leido_at': leido.toUtc().toIso8601String()});
      setState(
        () => _resultado = (texto: 'Sin conexión: lectura guardada (${horaDe(leido.toIso8601String())}); se envía al volver la señal.', tono: Tono.neutro),
      );
    }

    try {
      if (!ref.read(colaProvider).enLinea) return aCola();
      final r = await ref.read(clienteProvider).pedirMapa('/asistencia/qr', metodo: 'POST', cuerpo: {'codigo': codigo});
      final tarde = r['estado'] == 'T';
      // En un día sin clases se registra igual, pero no se califica de puntual o tardanza.
      final sinClases = r['dia_de_clases'] == false;
      setState(
        () => _resultado = (
          texto:
              '${sinClases ? 'Registrado' : (tarde ? 'Tardanza' : 'Puntual')}: ${r['alumno']} · ${r['seccion'] ?? ''} · ${r['hora']}'
              '${r['repetido'] == true ? ' (ya registrado)' : ''}${sinClases ? '. Hoy no es día de clases.' : ''}',
          tono: sinClases ? Tono.neutro : (tarde ? Tono.atencion : Tono.bien),
        ),
      );
    } on ErrorApi catch (e) {
      if (e.estado == 0) return aCola();
      setState(() => _resultado = (texto: e.mensaje, tono: Tono.mal));
    }
  }

  @override
  Widget build(BuildContext context) {
    final tema = ref.watch(temaProvider);
    return Hoja(
      children: [
        const TituloHoja(icono: Icons.qr_code_scanner, titulo: 'Puerta: QR del carné o DNI'),
        _ConEscaner(alLeer: _leer),
        Campo(
          key: ValueKey(_campo),
          etiqueta: '¿Olvidó el carné? DNI del alumno',
          valor: _dni,
          mayusculas: true,
          alCambiar: (v) => setState(() => _dni = v.replaceAll(RegExp(r'\s'), '').toUpperCase()),
        ),
        BotonBorde(
          titulo: 'Registrar con DNI',
          alPulsar: _documento(_dni)
              ? () async {
                  await _leer(_dni);
                  setState(() {
                    _dni = '';
                    _campo++;
                  });
                }
              : null,
        ),
        if (_resultado != null)
          Semantics(
            liveRegion: true,
            child: Text(
              _resultado!.texto,
              style: tema.f(16, peso: FontWeight.w600, color: colorTono(tema, _resultado!.tono)),
            ),
          ),
      ],
    );
  }
}

// ── Portería (EDUN-214 / 189): la lista del turno se descarga cifrada para verificar sin señal.

class Porteria extends ConsumerStatefulWidget {
  const Porteria({super.key});

  @override
  ConsumerState<Porteria> createState() => _PorteriaState();
}

class _PorteriaState extends ConsumerState<Porteria> with Envio {
  Json? _lista;
  var _q = '';
  Json? _alumno;
  var _documento = '';
  var _campo = 0;
  ({bool ok, String texto})? _resultado;

  @override
  void initState() {
    super.initState();
    ref.read(colaProvider.notifier).leerCifrado(claveListaPorteria).then((l) {
      if (mounted && l is Map) setState(() => _lista = mapa(l));
      // Con señal se baja la lista al entrar: así trae las salidas autorizadas después de la última descarga.
      if (mounted && ref.read(colaProvider).enLinea) _descargar();
    });
  }

  Future<void> _descargar() => ejecutar(() async {
    final l = await ref.read(clienteProvider).pedirMapa('/porteria/lista');
    await ref.read(colaProvider.notifier).guardarCifrado(claveListaPorteria, l);
    setState(() => _lista = l);
  });

  Future<void> _registrar(Json a, String doc) async {
    final persona = verificar(a, doc);
    if (persona == null) {
      setState(
        () => _resultado = (
          ok: false,
          texto: 'NO AUTORIZADO: el documento ${doc.trim()} no puede recoger a ${a['nombre']}. No permitas la salida y avisa a la coordinación.',
        ),
      );
      return;
    }
    await ejecutar(() async {
      await ref.read(colaProvider.notifier).guardarOperacion(Tipo.salida, {
        'alumno_id': a['id'],
        'numero_documento': persona['numero_documento'],
        'salio_at': _ahora(),
      });
      setState(() {
        _resultado = (
          ok: true,
          texto:
              '${a['nombre']} sale con ${persona['nombres']} (${persona['parentesco']}).${ref.read(colaProvider).enLinea ? '' : ' Sin señal: se envía al volver la conexión.'}',
        );
        _alumno = null;
        _documento = '';
        _q = '';
        _campo++;
      });
    });
  }

  @override
  Widget build(BuildContext context) {
    final tema = ref.watch(temaProvider);
    final c = tema.c;
    final enLinea = ref.watch(colaProvider.select((r) => r.enLinea));
    final lista_ = _lista;
    final alumnos = lista(lista_?['alumnos']);
    final alumno = _alumno;
    return Hoja(
      children: [
        const TituloHoja(icono: Icons.how_to_reg_outlined, titulo: 'Portería: salidas y recojo'),
        Text(
          lista_ != null
              ? 'Lista del turno descargada a las ${horaDe('${lista_['generado_at']}')} · ${alumnos.length} alumnos.'
              : 'Descarga la lista al inicio del turno para verificar sin señal.',
          style: tema.f(14, color: c.suave),
        ),
        if (lista_ != null)
          if (avisoListaVieja('${lista_['generado_at']}', DateTime.now()) case final aviso?)
            Text(
              aviso,
              style: tema.f(15, peso: FontWeight.w600, color: colorTono(tema, Tono.atencion)),
            ),
        if (lista_ == null)
          BotonGrande(titulo: 'Descargar lista del turno', icono: Icons.download, cargando: enviando, alPulsar: enLinea ? _descargar : null)
        else
          BotonBorde(titulo: 'Actualizar lista del turno', icono: Icons.refresh, alPulsar: enLinea && !enviando ? _descargar : null),
        // Arriba, para que se vea sin desplazarse (sobre todo el «NO AUTORIZADO»).
        if (_resultado != null)
          Semantics(
            liveRegion: true,
            child: Text(
              _resultado!.texto,
              style: tema.f(16, peso: FontWeight.w700, color: colorTono(tema, _resultado!.ok ? Tono.bien : Tono.mal)),
            ),
          ),
        if (lista_ != null && alumno == null) ...[
          Campo(
            key: ValueKey('q$_campo'),
            etiqueta: 'Alumno (nombre, DNI o código del carné)',
            valor: _q,
            mayusculas: true,
            alCambiar: (v) => setState(() {
              _q = v;
              _resultado = null;
            }),
          ),
          for (final a in buscarEnLista(alumnos, _q))
            InkWell(
              onTap: () => setState(() => _alumno = a),
              child: Fila(
                children: [
                  Text('${a['nombre']}', style: tema.f(16, peso: FontWeight.w600)),
                  Text('${a['seccion']}', style: tema.f(14, color: c.suave)),
                ],
              ),
            ),
        ],
        if (alumno != null) ...[
          Text('${alumno['nombre']} · ${alumno['seccion']}', style: tema.f(17, peso: FontWeight.w700)),
          if (alumno['salida_anticipada'] is Map)
            Builder(
              builder: (_) {
                final s = mapa(alumno['salida_anticipada']);
                return Text(
                  'Salida anticipada autorizada hoy a las ${s['hora']}${s['recoge'] != null ? ' con ${s['recoge']}' : ''}: ${s['motivo']}',
                  style: tema.f(15, peso: FontWeight.w600, color: c.acento),
                );
              },
            ),
          Text('Quiénes pueden recoger (pide su documento):', style: tema.f(14, color: c.suave)),
          if (lista(alumno['pueden_recoger']).isEmpty)
            Text(
              'No hay nadie registrado para recoger. No permitas la salida sin autorización de la coordinación.',
              style: tema.f(15, color: colorTono(tema, Tono.mal)),
            ),
          for (final p in lista(alumno['pueden_recoger']))
            Material(
              color: c.tarjeta,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(10),
                side: BorderSide(color: c.borde),
              ),
              child: InkWell(
                borderRadius: BorderRadius.circular(10),
                onTap: () => _registrar(alumno, '${p['numero_documento']}'),
                child: Padding(
                  padding: const EdgeInsets.all(10),
                  child: Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text('${p['nombres']} · ${p['parentesco']}', style: tema.f(15)),
                            Text('Documento ${p['numero_documento']}', style: tema.f(13, color: c.suave)),
                          ],
                        ),
                      ),
                      Text(
                        'Sale con esta persona',
                        style: tema.f(13, peso: FontWeight.w600, color: c.acento),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          Campo(
            key: ValueKey('d$_campo'),
            etiqueta: 'O escribe el documento de quien recoge',
            valor: _documento,
            mayusculas: true,
            alCambiar: (v) => setState(() => _documento = v),
          ),
          BotonGrande(titulo: 'Verificar y registrar salida', alPulsar: _documento.trim().length >= 8 ? () => _registrar(alumno, _documento) : null),
          BotonBorde(
            titulo: 'Cancelar',
            color: c.suave,
            alPulsar: () => setState(() {
              _alumno = null;
              _documento = '';
            }),
          ),
        ],
        if (error != null) MensajeError(error),
      ],
    );
  }
}

// ── Recorrido de movilidad (EDUN-199 / 163 / 165 / 213): ubicación mientras dure, marcas y QR sin señal.

class Recorrido extends ConsumerStatefulWidget {
  const Recorrido({super.key});

  @override
  ConsumerState<Recorrido> createState() => _RecorridoState();
}

const _marcas = {'subio': 'Subió', 'bajo': 'Bajó', 'no_subio': 'No subió'};

class _RecorridoState extends ConsumerState<Recorrido> {
  List<Json>? _rutas;
  final _marcados = <int, String>{};
  String? _error;
  String? _aviso;
  var _iniciando = false;
  var _escaner = false;

  @override
  void initState() {
    super.initState();
    _cargar();
  }

  Future<void> _cargar() async {
    final cola = ref.read(colaProvider.notifier);
    List<Json> rutas;
    try {
      // EDUN-213 · La ruta se guarda cifrada al iniciar el turno: sin señal, se usa la guardada.
      rutas = lista((await ref.read(clienteProvider).pedirMapa('/movilidad/mis-rutas'))['data']);
      await cola.guardarCifrado(claveRutas, rutas);
    } on ErrorApi {
      rutas = lista(await cola.leerCifrado(claveRutas));
    }
    if (!mounted) return;
    setState(() => _rutas = rutas);
    // La app se cerró con un recorrido en curso: se retoma donde quedó.
    final notificador = ref.read(recorridoProvider.notifier);
    if (ref.read(recorridoProvider) == null) {
      final guardado = await notificador.guardado();
      final sigue = guardado != null && rutas.any((r) => lista(r['recorridos']).any((x) => x['id'] == guardado.recorrido && x['estado'] == 'en_curso'));
      if (sigue) await notificador.iniciar(guardado);
    }
    await _recuperarMarcas(rutas);
  }

  /// Las marcas ya hechas en el recorrido en curso: las del servidor más las guardadas en el teléfono (sin señal).
  Future<void> _recuperarMarcas(List<Json> rutas) async {
    final activo = ref.read(recorridoProvider);
    if (activo == null) return;
    final servidor = rutas.expand((r) => lista(r['recorridos'])).where((x) => x['id'] == activo.recorrido).map((x) => x['marcas']).firstOrNull;
    final local = await ref.read(colaProvider.notifier).leerCifrado(claveMarcasRecorrido);
    if (!mounted) return;
    setState(() {
      if (servidor is Map) servidor.forEach((k, v) => _marcados[int.parse('$k')] = '$v');
      if (local is Map && local['recorrido'] == activo.recorrido && local['marcas'] is Map) {
        (local['marcas'] as Map).forEach((k, v) => _marcados[int.parse('$k')] = '$v');
      }
    });
  }

  Future<void> _guardarMarcas(int recorrido) => ref.read(colaProvider.notifier).guardarCifrado(claveMarcasRecorrido, {
    'recorrido': recorrido,
    'marcas': {for (final e in _marcados.entries) '${e.key}': e.value},
  });

  Future<void> _iniciar(Json ruta, String sentido) async {
    setState(() => _error = null);
    if (!ref.read(colaProvider).enLinea) {
      setState(() => _error = 'Para iniciar el recorrido necesitas señal. Después puedes seguir sin conexión.');
      return;
    }
    if (!await pedirPermisoUbicacion()) {
      setState(() => _error = 'Da permiso de ubicación (y enciende el GPS) para compartir el recorrido con las familias.');
      return;
    }
    // Para que se vea el aviso «Recorrido en curso» mientras se comparte la ubicación (si lo niega, sigue igual).
    await pedirPermisoNotificaciones();
    setState(() => _iniciando = true);
    try {
      final r = await ref.read(clienteProvider).pedirMapa('/movilidad/rutas/${ruta['id']}/recorridos', metodo: 'POST', cuerpo: {'sentido': sentido});
      _marcados.clear();
      await ref.read(colaProvider.notifier).guardarCifrado(claveMarcasRecorrido, null);
      await ref.read(recorridoProvider.notifier).iniciar((recorrido: entero(r['recorrido_id'])!, ruta: entero(ruta['id'])!, sentido: sentido));
    } on ErrorApi catch (e) {
      setState(() => _error = e.mensaje);
    } finally {
      if (mounted) setState(() => _iniciando = false);
    }
  }

  Future<void> _marcar(int recorrido, int asignacion, String tipo) async {
    setState(() => _marcados[asignacion] = tipo);
    try {
      await _guardarMarcas(recorrido);
      await ref.read(colaProvider.notifier).guardarOperacion(Tipo.movEvento, {
        'recorrido_id': recorrido,
        'asignacion_id': asignacion,
        'tipo': tipo,
        'ocurrido_at': _ahora(),
      });
    } on Object {
      setState(() => _error = 'No se pudo guardar la marca.');
    }
  }

  Future<void> _qr(String data, int recorrido, List<Json> alumnos, String sentido) async {
    final hash = await sha256Hex(data.trim().toUpperCase());
    final a = buscarEnRuta(alumnos, data, hash);
    if (a == null) {
      setState(() => _aviso = 'Ese carné no es de un alumno de esta ruta.');
      return;
    }
    final id = entero(a['asignacion_id'])!;
    if (_marcados.containsKey(id)) {
      setState(() => _aviso = '${a['nombres']} ya está marcado.');
      return;
    }
    setState(() => _aviso = '${a['nombres']} ${a['apellido_paterno']}: ${sentido == 'vuelta' ? 'bajó' : 'subió'}.');
    await _marcar(recorrido, id, sentido == 'vuelta' ? 'bajo' : 'subio');
  }

  @override
  Widget build(BuildContext context) {
    final tema = ref.watch(temaProvider);
    final c = tema.c;
    final activo = ref.watch(recorridoProvider);
    final enLinea = ref.watch(colaProvider.select((r) => r.enLinea));
    final rutas = _rutas;
    if (rutas == null) return const Vacio('Cargando…');
    if (rutas.isEmpty) return const Hoja(children: [Vacio('No tienes rutas de movilidad asignadas. Pide a la oficina que te asigne una.')]);
    final ruta = activo == null ? null : rutas.where((r) => r['id'] == activo.ruta).firstOrNull;
    return Hoja(
      children: [
        const TituloHoja(icono: Icons.directions_bus_outlined, titulo: 'Movilidad escolar'),
        if (activo == null || ruta == null)
          for (final r in rutas) ...[
            Text(
              '${r['nombre']}${r['placa'] != null ? ' · ${r['placa']}' : ''} · ${lista(r['alumnos']).length} alumnos',
              style: tema.f(16, peso: FontWeight.w600),
            ),
            Row(
              spacing: 8,
              children: [
                Expanded(
                  child: BotonGrande(titulo: 'Iniciar ida', cargando: _iniciando, alPulsar: () => _iniciar(r, 'ida')),
                ),
                Expanded(
                  child: BotonBorde(titulo: 'Iniciar vuelta', alPulsar: _iniciando ? null : () => _iniciar(r, 'vuelta')),
                ),
              ],
            ),
          ]
        else ...[
          Text(
            'En curso: ${ruta['nombre']}. La ubicación se comparte con las familias (también con la pantalla apagada) hasta que finalices.',
            style: tema.f(15, color: colorTono(tema, Tono.bien)),
          ),
          if (ref.watch(avisoUbicacionProvider) case final aviso?) MensajeError(aviso),
          if (!enLinea) Text('Sin señal: las marcas y la ubicación se guardan y se envían al volver la conexión.', style: tema.f(14, color: c.suave)),
          for (final a in lista(ruta['alumnos']))
            Fila(
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('${a['nombres']} ${a['apellido_paterno']}', style: tema.f(16)),
                          Text('${a['paradero']}', style: tema.f(13, color: c.suave)),
                        ],
                      ),
                    ),
                    if (_marcados[entero(a['asignacion_id'])] case final m?)
                      Text(
                        _marcas[m] ?? m,
                        style: tema.f(15, peso: FontWeight.w600, color: colorTono(tema, m == 'no_subio' ? Tono.mal : Tono.bien)),
                      )
                    else ...[
                      IconButton.filled(
                        tooltip: '${a['nombres']}: ${activo.sentido == 'vuelta' ? 'bajó' : 'subió'}',
                        style: IconButton.styleFrom(backgroundColor: c.acento, foregroundColor: c.sobreAcento),
                        onPressed: () => _marcar(activo.recorrido, entero(a['asignacion_id'])!, activo.sentido == 'vuelta' ? 'bajo' : 'subio'),
                        icon: const Icon(Icons.check),
                      ),
                      IconButton.outlined(
                        tooltip: '${a['nombres']}: no subió',
                        style: IconButton.styleFrom(foregroundColor: colorTono(tema, Tono.mal)),
                        onPressed: () => _marcar(activo.recorrido, entero(a['asignacion_id'])!, 'no_subio'),
                        icon: const Icon(Icons.close),
                      ),
                    ],
                  ],
                ),
              ],
            ),
          // EDUN-213 · Marca con el QR del carné, también sin señal: solo alumnos de esta ruta.
          if (_escaner) ...[
            Escaner(alto: 220, alLeer: (d) => _qr(d, activo.recorrido, lista(ruta['alumnos']), activo.sentido)),
            BotonBorde(titulo: 'Cerrar escáner', alPulsar: () => setState(() => _escaner = false)),
          ] else
            BotonBorde(titulo: 'Marcar con el QR del carné', icono: Icons.qr_code_scanner, alPulsar: () => setState(() => _escaner = true)),
          if (_aviso != null) Text(_aviso!, style: tema.f(15, peso: FontWeight.w600)),
          BotonBorde(
            titulo: 'Finalizar recorrido',
            color: colorTono(tema, Tono.mal),
            alPulsar: () async {
              // Deja de compartir la ubicación con las familias: se confirma para que un toque por error no lo corte.
              final sigue = await showDialog<bool>(
                context: context,
                builder: (contexto) => AlertDialog(
                  backgroundColor: c.tarjeta,
                  title: Text('¿Finalizar el recorrido?', style: tema.f(18, peso: FontWeight.w700)),
                  content: Text('Las familias dejarán de ver la ubicación de la movilidad.', style: tema.f(15)),
                  actions: [
                    TextButton(onPressed: () => Navigator.pop(contexto, false), child: const Text('Seguir en ruta')),
                    FilledButton(onPressed: () => Navigator.pop(contexto, true), child: const Text('Finalizar')),
                  ],
                ),
              );
              if (sigue != true) return;
              await ref.read(recorridoProvider.notifier).finalizar();
              _marcados.clear();
              await ref.read(colaProvider.notifier).guardarCifrado(claveMarcasRecorrido, null);
              unawaited(_cargar());
            },
          ),
        ],
        if (_error != null) MensajeError(_error),
      ],
    );
  }
}

// ── Tópico (EDUN-199 / 176 / 216): atención rápida con aviso a la familia; sin señal, solo lo básico.

class Topico extends ConsumerStatefulWidget {
  const Topico({super.key});

  @override
  ConsumerState<Topico> createState() => _TopicoState();
}

class _TopicoState extends ConsumerState<Topico> with Envio {
  var _q = '';
  var _resultados = <Json>[];
  Json? _alumno;
  var _motivo = '';
  var _accion = '';
  var _codigo = '';
  var _derivado = false;
  List<Json>? _recogen;
  String? _retira;
  String? _mensaje;
  var _form = 0;

  void _limpiar() => setState(() {
    _alumno = null;
    _motivo = '';
    _accion = '';
    _codigo = '';
    _derivado = false;
    _q = '';
    _resultados = [];
    _recogen = null;
    _retira = null;
    _form++;
  });

  @override
  Widget build(BuildContext context) {
    final tema = ref.watch(temaProvider);
    final c = tema.c;
    final enLinea = ref.watch(colaProvider.select((r) => r.enLinea));
    final api = ref.read(clienteProvider);
    final alumno = _alumno;
    return Hoja(
      key: ValueKey(_form),
      children: [
        const TituloHoja(icono: Icons.medical_services_outlined, titulo: 'Tópico: atención rápida'),
        // Arriba, para que se vea sin desplazarse al guardar.
        if (_mensaje != null)
          Text(
            _mensaje!,
            style: tema.f(15, peso: FontWeight.w600, color: colorTono(tema, Tono.bien)),
          ),
        if (!enLinea && alumno == null) ...[
          Text(
            'Sin conexión: registra lo básico. La ficha de salud solo se ve con señal; la familia recibe el aviso al sincronizar.',
            style: tema.f(14, color: c.suave),
          ),
          Campo(
            etiqueta: 'Carné o DNI del alumno',
            valor: _codigo,
            mayusculas: true,
            alCambiar: (v) => setState(() => _codigo = v.replaceAll(RegExp(r'\s'), '').toUpperCase()),
          ),
          Campo(etiqueta: 'Síntoma o motivo', valor: _motivo, alCambiar: (v) => setState(() => _motivo = v)),
          Campo(etiqueta: 'Qué se hizo', valor: _accion, lineas: 2, alCambiar: (v) => setState(() => _accion = v)),
          BotonGrande(
            titulo: 'Guardar sin conexión',
            alPulsar: _codigo.length < 8 || _motivo.trim().isEmpty || _accion.trim().isEmpty
                ? null
                : () => ejecutar(() async {
                    await ref.read(colaProvider.notifier).guardarOperacion(Tipo.atencion, {
                      'codigo': _codigo,
                      'motivo': _motivo.trim(),
                      'accion': _accion.trim(),
                      'atendido_at': _ahora(),
                    });
                    _limpiar();
                    setState(() => _mensaje = 'Atención guardada: se enviará y se avisará a la familia al volver la señal.');
                  }),
          ),
        ] else if (alumno == null) ...[
          Campo(etiqueta: 'Alumno (nombre, DNI o código del carné)', valor: _q, alCambiar: (v) => setState(() => _q = v)),
          BotonBorde(
            titulo: 'Buscar',
            icono: Icons.search,
            alPulsar: _q.trim().length < 3
                ? null
                : () => ejecutar(() async {
                    final r = await api.pedirMapa('/salud/alumnos?q=${Uri.encodeQueryComponent(_q.trim())}');
                    setState(() => _resultados = lista(r['data']));
                  }),
          ),
          for (final a in _resultados)
            InkWell(
              onTap: () => setState(() {
                _alumno = a;
                _mensaje = null;
              }),
              child: Fila(
                children: [
                  Text('${a['apellido_paterno']}, ${a['nombres']}', style: tema.f(16)),
                  if (a['seccion'] != null) Text('${a['seccion']}', style: tema.f(14, color: tema.c.suave)),
                ],
              ),
            ),
        ] else ...[
          Text('${alumno['nombres']} ${alumno['apellido_paterno']}', style: tema.f(17, peso: FontWeight.w700)),
          Campo(etiqueta: 'Motivo', valor: _motivo, alCambiar: (v) => setState(() => _motivo = v)),
          Campo(etiqueta: 'Qué se hizo', valor: _accion, lineas: 2, alCambiar: (v) => setState(() => _accion = v)),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            activeThumbColor: c.acento,
            value: _derivado,
            title: Text('Derivado: sale con un apoderado o autorizado', style: tema.f(15)),
            onChanged: (v) async {
              setState(() {
                _derivado = v;
                _retira = null;
              });
              if (v && _recogen == null) {
                await ejecutar(() async {
                  final r = await api.pedirMapa('/salud/alumnos/${alumno['id']}/pueden-recoger');
                  setState(() => _recogen = lista(r['data']));
                });
              }
            },
          ),
          if (_derivado && _recogen != null) ...[
            Text('¿Quién lo retira ahora? Verifica su documento. Si lo recogen más tarde, registra la salida en portería.', style: tema.f(14, color: c.suave)),
            if (_recogen!.isEmpty)
              Text('No hay apoderados ni autorizados para recoger: comunícate con la familia.', style: tema.f(15, color: colorTono(tema, Tono.mal))),
            Fichas(
              opciones: [for (final p in _recogen!) ('${p['numero_documento']}', '${p['nombres']} · ${p['parentesco']}')],
              valor: _retira,
              alElegir: (v) => setState(() => _retira = _retira == v ? null : v),
            ),
          ],
          BotonGrande(
            titulo: _retira != null ? 'Registrar, entregar y avisar' : 'Registrar y avisar a la familia',
            cargando: enviando,
            alPulsar: _motivo.trim().isEmpty || _accion.trim().isEmpty
                ? null
                : () => ejecutar(() async {
                    await api.pedir(
                      '/salud/atenciones',
                      metodo: 'POST',
                      cuerpo: {
                        'alumno_id': alumno['id'],
                        'motivo': _motivo.trim(),
                        'accion': _accion.trim(),
                        'derivado': _derivado,
                        'avisar_padre': true,
                        'retiro_documento': _derivado ? _retira : null,
                      },
                    );
                    final quien = _recogen?.where((p) => p['numero_documento'] == _retira).firstOrNull;
                    final texto =
                        'Atención de ${alumno['nombres']} registrada${quien != null ? '; salió con ${quien['nombres']}' : ''}. La familia fue avisada.';
                    _limpiar();
                    setState(() => _mensaje = texto);
                  }),
          ),
          BotonBorde(titulo: 'Cancelar', color: c.suave, alPulsar: _limpiar),
        ],
        if (error != null) MensajeError(error),
      ],
    );
  }
}

// ── Pase de comedor (EDUN-170 / 171): avisa si no está inscrito, si ya comió o si tiene dieta especial.

class PaseComedor extends ConsumerStatefulWidget {
  const PaseComedor({super.key});

  @override
  ConsumerState<PaseComedor> createState() => _PaseComedorState();
}

class _PaseComedorState extends ConsumerState<PaseComedor> {
  var _dni = '';
  var _campo = 0;
  Json? _resultado;
  String? _error;

  /// [origen]: 'qr' al leer el carné, 'manual' al escribir el DNI (así queda en el registro del comedor).
  Future<void> _leer(String codigo, {String origen = 'qr'}) async {
    // Se borra el resultado anterior: si esta lectura falla, no debe quedar a la vista el de otro alumno.
    setState(() {
      _error = null;
      _resultado = null;
    });
    try {
      final r = await ref.read(clienteProvider).pedirMapa('/comedor/servidos', metodo: 'POST', cuerpo: {'codigo': codigo, 'origen': origen});
      setState(() => _resultado = r);
    } on ErrorApi catch (e) {
      setState(() => _error = e.estado == 0 ? 'No se registró: el pase de comedor necesita señal. Anótalo y regístralo al volver la conexión.' : e.mensaje);
    }
  }

  @override
  Widget build(BuildContext context) {
    final tema = ref.watch(temaProvider);
    final r = _resultado;
    final tono = r == null
        ? Tono.neutro
        : r['ok'] != true
        ? Tono.mal
        : r['dieta_especial'] == true
        ? Tono.atencion
        : Tono.bien;
    return Hoja(
      children: [
        const TituloHoja(icono: Icons.restaurant_outlined, titulo: 'Pase de comedor'),
        _ConEscaner(alLeer: _leer),
        Campo(
          key: ValueKey(_campo),
          etiqueta: 'Sin carné: DNI del alumno',
          valor: _dni,
          mayusculas: true,
          alCambiar: (v) => setState(() => _dni = v.replaceAll(RegExp(r'\s'), '').toUpperCase()),
        ),
        BotonBorde(
          titulo: 'Registrar con DNI',
          alPulsar: _documento(_dni)
              ? () async {
                  await _leer(_dni, origen: 'manual');
                  setState(() {
                    _dni = '';
                    _campo++;
                  });
                }
              : null,
        ),
        if (r != null)
          Semantics(
            liveRegion: true,
            child: Text(
              '${r['alumno'] ?? ''}${r['ok'] == true ? ' · servido' : ''}${r['alerta'] != null ? '\n${r['alerta']}' : ''}',
              style: tema.f(17, peso: FontWeight.w700, color: colorTono(tema, tono)),
            ),
          ),
        if (_error != null) MensajeError(_error),
      ],
    );
  }
}
