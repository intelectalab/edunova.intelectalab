import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';
import 'package:latlong2/latlong.dart';

import '../../logica/familia.dart';
import '../../logica/json.dart';
import '../../logica/navegacion.dart';
import '../../nucleo/familia.dart';
import '../../nucleo/sesion.dart';
import '../../tema/paleta.dart';
import '../../widgets/comunes.dart';
import 'academico.dart' show tomarFoto;
import 'piezas.dart';

// Servicios del colegio para la familia: se abren encima de las pestañas desde el inicio.

class ServicioFamilia extends ConsumerWidget {
  const ServicioFamilia({super.key, required this.clave});

  final ClaveServicio clave;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = ref.watch(temaProvider).c;
    return Scaffold(
      backgroundColor: c.fondo,
      body: Pantalla(
        cabecera: Cabecera(titulo: clave.titulo, alVolver: () => Navigator.of(context).pop()),
        alRecargar: ref.read(sesionProvider.notifier).refrescar,
        children: [
          switch (clave) {
            ClaveServicio.movilidad => const Movilidad(),
            ClaveServicio.comedor => const Comedor(),
            ClaveServicio.salud => const FichaSalud(),
            ClaveServicio.recojo => const Recojo(),
            ClaveServicio.autorizaciones => const Autorizaciones(),
            ClaveServicio.tramites => const Tramites(),
            ClaveServicio.biblioteca => const Biblioteca(),
          },
        ],
      ),
    );
  }
}

/// Hijos de la familia para elegir en un formulario (id y nombre).
List<(int, String)> _hijos(WidgetRef ref) => [for (final h in ref.watch(familiaProvider).value?.hijos ?? const <Hijo>[]) (h.id, h.nombres)];

// ── Movilidad (EDUN-166, S38 MOV-H06).

const _evento = {'subio': 'Subió a la movilidad', 'bajo': 'Bajó de la movilidad', 'no_subio': 'No subió'};

/// Proveedor de los mosaicos del mapa (D-14); se cambia al compilar con --dart-define=MAPA_MOSAICOS=….
const plantillaMosaicos = String.fromEnvironment('MAPA_MOSAICOS', defaultValue: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png');

/// La unidad en vivo en el mapa con el paradero, la llegada estimada, el aviso si la unidad no envía
/// señal y la bitácora del día. Se actualiza cada 20 s.
class Movilidad extends ConsumerStatefulWidget {
  const Movilidad({super.key});

  @override
  ConsumerState<Movilidad> createState() => _MovilidadState();
}

class _MovilidadState extends ConsumerState<Movilidad> {
  static const _ruta = '/familia/movilidad';
  Timer? _reloj;

  @override
  void initState() {
    super.initState();
    _reloj = Timer.periodic(const Duration(seconds: 20), (_) => ref.invalidate(consultaProvider(_ruta)));
  }

  @override
  void dispose() {
    _reloj?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Consulta(
    _ruta,
    alFallar: MensajeError.new,
    contenido: (datos) {
      final hijos = lista(mapa(datos)['data']);
      if (hijos.isEmpty) {
        return const Hoja(
          children: [
            TituloHoja(icono: Icons.directions_bus_outlined, titulo: 'Movilidad'),
            Vacio('Tus hijos no tienen una ruta de movilidad asignada.'),
          ],
        );
      }
      return Column(spacing: 14, children: [for (final h in hijos) _MovilidadHijo(h)]);
    },
  );
}

Punto? _punto(Object? v) {
  final j = mapa(v);
  if (j['latitud'] == null || j['longitud'] == null) return null;
  return (latitud: numero(j['latitud']), longitud: numero(j['longitud']));
}

class _MovilidadHijo extends ConsumerWidget {
  const _MovilidadHijo(this.h);

  final Json h;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tema = ref.watch(temaProvider);
    final c = tema.c;
    final vivo = h['en_vivo'] is Map ? mapa(h['en_vivo']) : null;
    final unidad = vivo == null ? null : _punto(vivo);
    final paradero = _punto(h['paradero_ubicacion']);
    final finalizado = mapa(h['recorrido'])['estado'] == 'finalizado';
    final distancia = vivo?['distancia_m'] == null ? null : numero(vivo!['distancia_m']);
    final estado = vivo != null
        ? (texto: textoLlegada(distancia, entero(vivo['llegada_min'])), tono: Tono.bien)
        : (texto: finalizado ? 'Recorrido terminado' : 'Aún no sale', tono: Tono.neutro);
    final trazo = [
      for (final p in vivo?['trazo'] is List ? vivo!['trazo'] as List : const [])
        if (p is List && p.length == 2) (latitud: numero(p[0]), longitud: numero(p[1])),
    ];
    final bitacora = lista(h['bitacora']);
    return Hoja(
      children: [
        TituloHoja(icono: Icons.directions_bus_outlined, titulo: '${h['alumno']}', derecha: Insignia(estado.texto, estado.tono)),
        Text('${h['ruta']}${h['placa'] != null ? ' · placa ${h['placa']}' : ''}', style: tema.f(14, color: c.suave)),
        if (unidad != null || paradero != null) MapaMovilidad(unidad: unidad, paradero: paradero, trazo: trazo),
        Text(
          // Si el colegio ya llamó «Paradero …» al paradero, no se repite la palabra.
          '${'${h['paradero']}'.toLowerCase().startsWith('paradero') ? '' : 'Paradero '}${h['paradero']}'
          '${h['hora_estimada'] != null ? ' · pasa a las ${h['hora_estimada']}' : ''}',
          style: tema.f(15, peso: FontWeight.w600),
        ),
        if (distancia != null) Text('La unidad está a ${distanciaLegible(distancia)} de tu paradero.', style: tema.f(15)),
        if (vivo != null && senalVieja(vivo['posicion_at'] as String?))
          Text(
            'La unidad no envía su ubicación hace unos minutos; el mapa puede estar atrasado.',
            style: tema.f(14, peso: FontWeight.w600, color: colorTono(tema, Tono.atencion)),
          ),
        if (vivo == null)
          Text(
            finalizado ? 'El recorrido de hoy terminó.' : 'Verás la unidad en el mapa cuando el recorrido empiece. Te avisamos cuando esté cerca.',
            style: tema.f(14, color: c.suave),
          ),
        if (bitacora.isNotEmpty)
          Fila(
            children: [
              Text(
                'HOY',
                style: tema.f(13, peso: FontWeight.w700, color: c.suave),
              ),
              for (final e in bitacora)
                Row(
                  spacing: 8,
                  children: [
                    Icon(
                      e['tipo'] == 'subio'
                          ? Icons.arrow_circle_up
                          : e['tipo'] == 'bajo'
                          ? Icons.arrow_circle_down
                          : Icons.error,
                      size: 20,
                      color: e['tipo'] == 'no_subio' ? colorTono(tema, Tono.mal) : c.acento,
                    ),
                    Expanded(child: Text('${horaDe('${e['ocurrido_at']}')} · ${_evento[e['tipo']] ?? e['tipo']}', style: tema.f(15))),
                  ],
                ),
            ],
          ),
        if (vivo?['mapa_url'] is String) Enlace('Abrir en el mapa del teléfono', alPulsar: () => abrirEnlace(vivo!['mapa_url'] as String)),
      ],
    );
  }
}

/// Mapa con la unidad en vivo, el paradero y el camino recorrido (OpenStreetMap).
class MapaMovilidad extends ConsumerWidget {
  const MapaMovilidad({super.key, this.unidad, this.paradero, this.trazo = const [], this.alto = 220});

  final Punto? unidad;
  final Punto? paradero;
  final List<Punto> trazo;
  final double alto;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = ref.watch(temaProvider).c;
    LatLng ll(Punto p) => LatLng(p.latitud, p.longitud);
    final puntos = [?unidad, ?paradero].map(ll).toList();
    final camino = reducirTrazo(trazo).map(ll).toList();
    final descripcion = unidad != null && paradero != null
        ? 'Mapa con la movilidad y tu paradero'
        : unidad != null
        ? 'Mapa con la movilidad'
        : 'Mapa con tu paradero';
    Marker marcador(Punto p, IconData icono, Color fondo, Color color, Color borde) => Marker(
      point: ll(p),
      width: 34,
      height: 34,
      child: Container(
        decoration: BoxDecoration(
          color: fondo,
          shape: BoxShape.circle,
          border: Border.all(color: borde, width: 2),
          boxShadow: const [BoxShadow(color: Color(0x40000000), blurRadius: 3, offset: Offset(0, 1))],
        ),
        child: Icon(icono, size: 18, color: color),
      ),
    );
    return Semantics(
      label: descripcion,
      image: true,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(14),
        child: SizedBox(
          height: alto,
          child: FlutterMap(
            // Al moverse la unidad se vuelve a encuadrar con el paradero.
            key: ValueKey(puntos.map((p) => '${p.latitude.toStringAsFixed(4)},${p.longitude.toStringAsFixed(4)}').join('|')),
            options: MapOptions(
              initialCameraFit: CameraFit.coordinates(coordinates: puntos, padding: const EdgeInsets.all(40), maxZoom: 16),
              interactionOptions: const InteractionOptions(flags: InteractiveFlag.drag | InteractiveFlag.pinchZoom | InteractiveFlag.doubleTapZoom),
            ),
            children: [
              TileLayer(urlTemplate: plantillaMosaicos, userAgentPackageName: 'pe.edunova.app'),
              if (camino.length > 1)
                PolylineLayer(
                  polylines: [Polyline(points: camino, color: c.acento.withAlpha(0x99), strokeWidth: 4)],
                ),
              MarkerLayer(
                markers: [
                  if (paradero != null) marcador(paradero!, Icons.home, Colors.white, c.acento, c.acento),
                  if (unidad != null) marcador(unidad!, Icons.directions_bus, c.acento, c.sobreAcento, Colors.white),
                ],
              ),
              const Align(
                alignment: Alignment.bottomRight,
                child: ColoredBox(
                  color: Color(0xD9FFFFFF),
                  child: Padding(
                    padding: EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                    child: Text('© colaboradores de OpenStreetMap', style: TextStyle(fontSize: 10, color: Color(0xFF374151))),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ── Comedor (EDUN-172).

class Comedor extends ConsumerWidget {
  const Comedor({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tema = ref.watch(temaProvider);
    final c = tema.c;
    return Consulta(
      '/familia/comedor',
      alFallar: MensajeError.new,
      contenido: (datos) {
        final menu = lista(mapa(datos)['menu']);
        if (menu.isEmpty) {
          return const Hoja(
            children: [
              TituloHoja(icono: Icons.restaurant_outlined, titulo: 'Menú del comedor'),
              Vacio('El colegio aún no publicó el menú de esta semana.'),
            ],
          );
        }
        return Hoja(
          children: [
            const TituloHoja(icono: Icons.restaurant_outlined, titulo: 'Menú del comedor'),
            for (final m in menu)
              Fila(
                children: [
                  Text(
                    fechaLarga('${m['fecha']}'),
                    style: tema.f(14, peso: FontWeight.w700, color: c.suave),
                  ),
                  Text([m['entrada'], m['fondo'], m['postre'], m['bebida']].whereType<String>().join(', '), style: tema.f(15)),
                  if (m['kcal'] != null || m['alergenos'] != null)
                    Text(
                      [if (m['kcal'] != null) '${m['kcal']} kcal', if (m['alergenos'] != null) 'alérgenos: ${m['alergenos']}'].join(' · '),
                      style: tema.f(13, color: c.suave),
                    ),
                ],
              ),
          ],
        );
      },
    );
  }
}

// ── Ficha de salud (EDUN-177): solo la ve enfermería.

const _camposFicha = [
  ('alergias', 'Alergias'),
  ('condiciones', 'Condiciones (asma, diabetes…)'),
  ('medicacion', 'Medicación'),
  ('contacto_emergencia', 'Contacto de emergencia'),
  ('telefono_emergencia', 'Teléfono de emergencia'),
  ('seguro', 'Seguro'),
  ('grupo_sanguineo', 'Grupo sanguíneo'),
];

class FichaSalud extends ConsumerStatefulWidget {
  const FichaSalud({super.key});

  @override
  ConsumerState<FichaSalud> createState() => _FichaSaludState();
}

class _FichaSaludState extends ConsumerState<FichaSalud> with Envio {
  int? _hijo;
  var _abierta = false;
  Map<String, String>? _ficha;
  String? _mensaje;

  Future<void> _abrir(int id) => ejecutar(() async {
    final r = mapa((await ref.read(clienteProvider).pedirMapa('/familia/salud/$id'))['ficha']);
    setState(() {
      _abierta = true;
      _ficha = {for (final (k, _) in _camposFicha) k: '${r[k] ?? ''}'};
    });
  });

  @override
  Widget build(BuildContext context) {
    final tema = ref.watch(temaProvider);
    final hijos = _hijos(ref);
    if (hijos.isEmpty) return const SizedBox.shrink();
    final id = _hijo ?? ref.watch(hijoProvider)?.id ?? hijos.first.$1;
    return Hoja(
      children: [
        const TituloHoja(icono: Icons.medical_services_outlined, titulo: 'Ficha de salud'),
        if (hijos.length > 1)
          Fichas(
            opciones: hijos,
            valor: id,
            alElegir: (v) {
              setState(() {
                _hijo = v;
                _ficha = null;
              });
              if (_abierta) _abrir(v);
            },
          ),
        if (!_abierta)
          BotonBorde(
            titulo: 'Ver y actualizar',
            alPulsar: enviando
                ? null
                : () {
                    _mensaje = null;
                    _abrir(id);
                  },
          )
        else if (_ficha != null) ...[
          for (final (k, etiqueta) in _camposFicha)
            Campo(
              key: ValueKey('$id-$k'),
              etiqueta: etiqueta,
              valor: _ficha![k]!,
              lineas: ['alergias', 'condiciones', 'medicacion'].contains(k) ? 2 : 1,
              teclado: k == 'telefono_emergencia' ? TextInputType.phone : null,
              alCambiar: (v) => _ficha![k] = v,
            ),
          BotonGrande(
            titulo: 'Guardar',
            cargando: enviando,
            alPulsar: () => ejecutar(() async {
              await ref
                  .read(clienteProvider)
                  .pedir('/familia/salud/$id', metodo: 'PUT', cuerpo: {for (final e in _ficha!.entries) e.key: e.value.trim().isEmpty ? null : e.value.trim()});
              setState(() {
                _mensaje = 'Ficha actualizada. Solo la ve enfermería.';
                _abierta = false;
              });
            }),
          ),
        ],
        if (_mensaje != null) Text(_mensaje!, style: tema.f(14, color: tema.c.suave)),
        if (error != null) MensajeError(error),
      ],
    );
  }
}

// ── Recojo y salidas (EDUN-187, EDUN-189).

const _estadoSalida = {
  'solicitada': 'Por confirmar',
  'autorizada': 'Autorizada',
  'salio': 'Salió',
  'rechazada': 'No autorizada',
  'anulada': 'Anulada',
  'vencida': 'Vencida',
};

class Recojo extends ConsumerStatefulWidget {
  const Recojo({super.key});

  @override
  ConsumerState<Recojo> createState() => _RecojoState();
}

enum _ModoRecojo { nada, autorizado, salida }

class _RecojoState extends ConsumerState<Recojo> with Envio {
  static const _autorizados = '/familia/autorizados';
  static const _salidas = '/familia/salidas';
  var _modo = _ModoRecojo.nada;
  int? _hijo;
  var _a = (nombres: '', documento: '', parentesco: '', vigente: '');
  var _s = (fecha: hoyIso(), hora: '12:00', motivo: '', autorizado: 0);
  String? _mensaje;

  void _recargar() => ref
    ..invalidate(consultaProvider(_autorizados))
    ..invalidate(consultaProvider(_salidas));

  @override
  Widget build(BuildContext context) {
    final tema = ref.watch(temaProvider);
    final c = tema.c;
    final hijos = _hijos(ref);
    if (hijos.isEmpty) return const SizedBox.shrink();
    final hijo = _hijo ?? ref.watch(hijoProvider)?.id ?? hijos.first.$1;
    final api = ref.read(clienteProvider);
    final autorizados = lista(mapa(ref.watch(consultaProvider(_autorizados)).value)['data']).where((x) => entero(x['alumno_id']) == hijo).toList();
    final salidas = lista(mapa(ref.watch(consultaProvider(_salidas)).value)['data']);
    return Hoja(
      children: [
        const TituloHoja(icono: Icons.directions_walk, titulo: 'Recojo y salidas'),
        if (hijos.length > 1) Fichas(opciones: hijos, valor: hijo, alElegir: (v) => setState(() => _hijo = v)),
        if (autorizados.isNotEmpty)
          Text('Quiénes pueden recoger', style: tema.f(15, peso: FontWeight.w700))
        else
          Text(
            'Solo los apoderados pueden recoger a ${hijos.where((h) => h.$1 == hijo).firstOrNull?.$2 ?? 'tu hijo'}. Para que otra persona pueda hacerlo, autorízala aquí.',
            style: tema.f(14, color: c.suave),
          ),
        for (final x in autorizados)
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            value: x['activo'] == true,
            title: Text('${x['nombres']} (${x['parentesco']})', style: tema.f(15, color: x['vigente'] == true ? c.texto : c.suave)),
            subtitle: Text(
              'Documento ${x['numero_documento']}${x['vigente_hasta'] != null ? ' · hasta ${fechaCorta('${x['vigente_hasta']}')}' : ''}',
              style: tema.f(13, color: c.suave),
            ),
            onChanged: (activo) => ejecutar(() async {
              await api.pedir(
                '$_autorizados/${x['id']}',
                metodo: 'PUT',
                cuerpo: {
                  'alumno_id': x['alumno_id'],
                  'nombres': x['nombres'],
                  'numero_documento': x['numero_documento'],
                  'parentesco': x['parentesco'],
                  'vigente_hasta': x['vigente_hasta'],
                  'activo': activo,
                },
              );
              _recargar();
            }),
          ),
        ...switch (_modo) {
          _ModoRecojo.autorizado => [
            Campo(
              etiqueta: 'Nombre completo',
              valor: _a.nombres,
              alCambiar: (v) => setState(() => _a = (nombres: v, documento: _a.documento, parentesco: _a.parentesco, vigente: _a.vigente)),
            ),
            Campo(
              etiqueta: 'DNI o carné de extranjería',
              valor: _a.documento,
              mayusculas: true,
              alCambiar: (v) => setState(() => _a = (nombres: _a.nombres, documento: v, parentesco: _a.parentesco, vigente: _a.vigente)),
            ),
            Campo(
              etiqueta: 'Parentesco',
              valor: _a.parentesco,
              pista: 'Tía, abuelo, vecina…',
              alCambiar: (v) => setState(() => _a = (nombres: _a.nombres, documento: _a.documento, parentesco: v, vigente: _a.vigente)),
            ),
            Campo(
              etiqueta: 'Vigente hasta (AAAA-MM-DD, opcional)',
              valor: _a.vigente,
              teclado: TextInputType.datetime,
              alCambiar: (v) => _a = (nombres: _a.nombres, documento: _a.documento, parentesco: _a.parentesco, vigente: v.trim()),
            ),
            BotonGrande(
              titulo: 'Guardar',
              cargando: enviando,
              alPulsar: _a.nombres.trim().length < 3 || !documentoValido(_a.documento) || _a.parentesco.trim().length < 2
                  ? null
                  : () => ejecutar(() async {
                      await api.pedir(
                        _autorizados,
                        metodo: 'POST',
                        cuerpo: {
                          'alumno_id': hijo,
                          'nombres': _a.nombres.trim(),
                          'numero_documento': _a.documento.replaceAll(RegExp(r'\s+'), '').toUpperCase(),
                          'parentesco': _a.parentesco.trim(),
                          'vigente_hasta': _a.vigente.isEmpty ? null : _a.vigente,
                        },
                      );
                      setState(() {
                        _a = (nombres: '', documento: '', parentesco: '', vigente: '');
                        _modo = _ModoRecojo.nada;
                        _mensaje = 'Persona autorizada. Portería la verificará con su DNI.';
                      });
                      _recargar();
                    }),
            ),
            BotonBorde(titulo: 'Cancelar', color: c.suave, alPulsar: () => setState(() => _modo = _ModoRecojo.nada)),
          ],
          _ModoRecojo.salida => [
            Row(
              spacing: 8,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Campo(
                    etiqueta: 'Día (AAAA-MM-DD)',
                    valor: _s.fecha,
                    teclado: TextInputType.datetime,
                    alCambiar: (v) => _s = (fecha: v.trim(), hora: _s.hora, motivo: _s.motivo, autorizado: _s.autorizado),
                  ),
                ),
                Expanded(
                  child: Campo(
                    etiqueta: 'Hora (HH:MM)',
                    valor: _s.hora,
                    teclado: TextInputType.datetime,
                    alCambiar: (v) => setState(() => _s = (fecha: _s.fecha, hora: v.trim(), motivo: _s.motivo, autorizado: _s.autorizado)),
                  ),
                ),
              ],
            ),
            Campo(
              etiqueta: 'Motivo',
              valor: _s.motivo,
              pista: 'Ej.: cita médica',
              alCambiar: (v) => setState(() => _s = (fecha: _s.fecha, hora: _s.hora, motivo: v, autorizado: _s.autorizado)),
            ),
            Text('¿Quién lo recoge?', style: tema.f(14, color: c.suave)),
            Fichas(
              opciones: [(0, 'Yo'), for (final x in autorizados.where((x) => x['vigente'] == true)) (entero(x['id'])!, '${x['nombres']}')],
              valor: _s.autorizado,
              alElegir: (v) => setState(() => _s = (fecha: _s.fecha, hora: _s.hora, motivo: _s.motivo, autorizado: v)),
            ),
            BotonGrande(
              titulo: 'Pedir salida',
              cargando: enviando,
              alPulsar: !horaValida(_s.hora) || _s.motivo.trim().length < 3
                  ? null
                  : () => ejecutar(() async {
                      await api.pedir(
                        _salidas,
                        metodo: 'POST',
                        cuerpo: {
                          'alumno_id': hijo,
                          'fecha': _s.fecha,
                          'hora': _s.hora,
                          'motivo': _s.motivo.trim(),
                          'por_autorizado_id': _s.autorizado == 0 ? null : _s.autorizado,
                        },
                      );
                      setState(() {
                        _s = (fecha: _s.fecha, hora: _s.hora, motivo: '', autorizado: 0);
                        _modo = _ModoRecojo.nada;
                        _mensaje = 'Salida pedida. Te avisaremos cuando el colegio la confirme.';
                      });
                      _recargar();
                    }),
            ),
            BotonBorde(titulo: 'Cancelar', color: c.suave, alPulsar: () => setState(() => _modo = _ModoRecojo.nada)),
          ],
          _ModoRecojo.nada => [
            Row(
              spacing: 8,
              children: [
                Expanded(
                  child: BotonBorde(
                    titulo: 'Autorizar a alguien',
                    alPulsar: () => setState(() {
                      _modo = _ModoRecojo.autorizado;
                      _mensaje = null;
                    }),
                  ),
                ),
                Expanded(
                  child: BotonGrande(
                    titulo: 'Salida anticipada',
                    alPulsar: () => setState(() {
                      _modo = _ModoRecojo.salida;
                      _mensaje = null;
                    }),
                  ),
                ),
              ],
            ),
          ],
        },
        for (final x in salidas.take(3))
          Text(
            '${fechaCorta('${x['fecha']}')} ${'${x['hora']}'.substring(0, 5)} · ${x['alumno']} con ${x['recoge']}: ${_estadoSalida[x['estado']] ?? x['estado']}${x['respuesta'] != null ? ' (${x['respuesta']})' : ''}',
            style: tema.f(14, color: c.suave),
          ),
        if (_mensaje != null) Text(_mensaje!, style: tema.f(14, color: c.suave)),
        if (error != null) MensajeError(error),
      ],
    );
  }
}

// ── Autorizaciones por firmar y documentos del colegio (EDUN-122, EDUN-121).

class Autorizaciones extends ConsumerStatefulWidget {
  const Autorizaciones({super.key});

  @override
  ConsumerState<Autorizaciones> createState() => _AutorizacionesState();
}

class _AutorizacionesState extends ConsumerState<Autorizaciones> with Envio {
  static const _autorizaciones = '/familia/autorizaciones';
  static const _documentos = '/familia/documentos';

  void _recargar() => ref
    ..invalidate(consultaProvider(_autorizaciones))
    ..invalidate(consultaProvider(_documentos));

  @override
  Widget build(BuildContext context) {
    final tema = ref.watch(temaProvider);
    final c = tema.c;
    final api = ref.read(clienteProvider);
    final consultaAuts = ref.watch(consultaProvider(_autorizaciones));
    final consultaDocs = ref.watch(consultaProvider(_documentos));
    final auts = lista(mapa(consultaAuts.value)['data']);
    final docs = lista(mapa(consultaDocs.value)['data']);
    if (auts.isEmpty && docs.isEmpty) {
      return Hoja(
        children: [
          const TituloHoja(icono: Icons.assignment_turned_in_outlined, titulo: 'Autorizaciones y documentos'),
          Vacio(consultaAuts.isLoading || consultaDocs.isLoading ? 'Cargando…' : 'No tienes autorizaciones ni documentos por firmar.'),
        ],
      );
    }
    final (:pendientes, :resueltas) = separarPendientes(auts, (a) => '${a['estado']}');
    Future<void> firmar(Json a, {required bool acepta}) => ejecutar(() async {
      await api.pedir('$_autorizaciones/${a['id']}/firma', metodo: 'POST', cuerpo: {'alumno_id': a['alumno_id'], 'acepta': acepta});
      _recargar();
    });
    return Hoja(
      children: [
        const TituloHoja(icono: Icons.assignment_turned_in_outlined, titulo: 'Autorizaciones y documentos'),
        for (final a in pendientes)
          Fila(
            children: [
              Text('${a['titulo']} · ${a['alumno']}', style: tema.f(16, peso: FontWeight.w700)),
              Text('${a['contenido']}', style: tema.f(15).copyWith(height: 1.4)),
              Text('Firma hasta el ${fechaCorta('${a['vence']}')}.', style: tema.f(14, color: c.suave)),
              Row(
                spacing: 8,
                children: [
                  Expanded(
                    child: BotonGrande(titulo: 'Autorizo', cargando: enviando, alPulsar: () => firmar(a, acepta: true)),
                  ),
                  Expanded(
                    child: BotonBorde(titulo: 'No autorizo', alPulsar: enviando ? null : () => firmar(a, acepta: false)),
                  ),
                ],
              ),
            ],
          ),
        for (final a in resueltas.take(3))
          Text(
            '${a['titulo']} · ${a['alumno']}: ${a['estado'] == 'acepta'
                ? 'autorizaste'
                : a['estado'] == 'vencida'
                ? 'venció sin firmar'
                : 'no autorizaste'}',
            style: tema.f(14, color: c.suave),
          ),
        for (final d in docs)
          Fila(
            children: [
              Text('${d['nombre']} · ${d['tipo_nombre']} (versión ${d['version']})', style: tema.f(15)),
              Row(
                spacing: 8,
                children: [
                  Expanded(
                    child: BotonBorde(
                      titulo: 'Leer',
                      icono: Icons.open_in_new,
                      alPulsar: () => ejecutar(() async => abrirEnlace((await api.pedirMapa('$_documentos/${d['id']}/archivo'))['url'] as String)),
                    ),
                  ),
                  if (d['requiere_lectura'] == true)
                    Expanded(
                      child: d['leido_at'] != null
                          ? Text(
                              'Lectura confirmada',
                              textAlign: TextAlign.center,
                              style: tema.f(15, color: colorTono(tema, Tono.bien)),
                            )
                          : BotonGrande(
                              titulo: 'Leí y acepto',
                              cargando: enviando,
                              alPulsar: () => ejecutar(() async {
                                await api.pedir('$_documentos/${d['id']}/lectura', metodo: 'POST');
                                _recargar();
                              }),
                            ),
                    ),
                ],
              ),
            ],
          ),
        if (error != null) MensajeError(error),
      ],
    );
  }
}

// ── Trámites (EDUN-114).

const _estadoTramite = {
  'solicitado': ('Enviado al colegio', Tono.atencion),
  'observado': ('Observado: revisa y responde', Tono.mal),
  'en_revision': ('En revisión', Tono.atencion),
  'por_firmar': ('Por firmar', Tono.atencion),
  'entregado': ('Listo para descargar', Tono.bien),
  'rechazado': ('Rechazado', Tono.mal),
};

class Tramites extends ConsumerStatefulWidget {
  const Tramites({super.key});

  @override
  ConsumerState<Tramites> createState() => _TramitesState();
}

class _TramitesState extends ConsumerState<Tramites> with Envio {
  static const _ruta = '/familia/tramites';
  var _abierto = false;
  Json? _tipo;
  int? _alumno;
  final _fotos = <int, XFile>{};
  var _comentario = '';
  ({int id, String texto, XFile? foto})? _respuesta;
  String? _mensaje;

  Future<XFile?> _foto({required bool camara}) async {
    try {
      return await tomarFoto(camara: camara);
    } on Exception {
      setState(() => error = 'Da permiso para adjuntar la foto del requisito.');
      return null;
    }
  }

  @override
  Widget build(BuildContext context) {
    final tema = ref.watch(temaProvider);
    final c = tema.c;
    final api = ref.read(clienteProvider);
    final hijos = _hijos(ref);
    final consultaTipos = ref.watch(consultaProvider('$_ruta/tipos'));
    final consultaTramites = ref.watch(consultaProvider(_ruta));
    final tipos = lista(mapa(consultaTipos.value)['data']);
    final tramites = lista(mapa(consultaTramites.value)['data']);
    if (hijos.isEmpty) return const SizedBox.shrink();
    if (tipos.isEmpty && tramites.isEmpty) {
      return Hoja(
        children: [
          const TituloHoja(icono: Icons.description_outlined, titulo: 'Trámites'),
          Vacio(consultaTipos.isLoading || consultaTramites.isLoading ? 'Cargando…' : 'El colegio aún no habilitó trámites en línea.'),
        ],
      );
    }
    final alumno = _alumno ?? ref.watch(hijoProvider)?.id ?? hijos.first.$1;
    final requisitos = [
      for (final r in lista(_tipo?['requisitos'])) (id: entero(r['id'])!, descripcion: '${r['descripcion']}', obligatorio: r['obligatorio'] == true),
    ];
    final faltan = requisitosFaltantes(requisitos, _fotos.keys.toSet());

    Future<void> enviar() => ejecutar(() async {
      final datos = FormData.fromMap({
        'tramite_tipo_id': '${_tipo!['id']}',
        'alumno_id': '$alumno',
        if (_comentario.trim().isNotEmpty) 'comentario': _comentario.trim(),
        for (final e in _fotos.entries) 'adjuntos[${e.key}]': await MultipartFile.fromFile(e.value.path, filename: e.value.name),
      });
      final r = await api.pedirMapa(_ruta, metodo: 'POST', cuerpo: datos);
      final monto = r['cargo_monto'] == null ? 0 : numero(r['cargo_monto']);
      setState(() {
        _mensaje = 'Trámite ${r['numero']} enviado.${monto > 0 ? ' Paga ${soles(monto)} en Pagos para que se atienda.' : ''}';
        _abierto = false;
        _tipo = null;
        _fotos.clear();
        _comentario = '';
      });
      ref.invalidate(consultaProvider(_ruta));
    });

    return Hoja(
      children: [
        const TituloHoja(icono: Icons.description_outlined, titulo: 'Trámites'),
        if (!_abierto && tipos.isNotEmpty)
          BotonGrande(
            titulo: 'Pedir un trámite',
            icono: Icons.add,
            alPulsar: () => setState(() {
              _abierto = true;
              _mensaje = null;
            }),
          ),
        if (_abierto) ...[
          Text('¿Qué necesitas?', style: tema.f(14, color: c.suave)),
          Fichas(
            opciones: [for (final t in tipos) (entero(t['id'])!, '${t['nombre']} · ${numero(t['costo']) > 0 ? soles(numero(t['costo'])) : 'gratis'}')],
            valor: entero(_tipo?['id']),
            alElegir: (v) => setState(() {
              _tipo = tipos.firstWhere((t) => entero(t['id']) == v);
              _fotos.clear();
            }),
          ),
          if (hijos.length > 1) Fichas(opciones: hijos, valor: alumno, alElegir: (v) => setState(() => _alumno = v)),
          if (_tipo != null) ...[
            Text(
              '${_tipo!['descripcion'] != null ? '${_tipo!['descripcion']} ' : ''}Plazo: ${_tipo!['plazo_dias']} día(s) hábil(es).${_tipo!['requiere_sin_deuda'] == true ? ' Exige estar al día en los pagos.' : ''}',
              style: tema.f(14, color: c.suave),
            ),
            for (final r in requisitos)
              Fila(
                children: [
                  Text('${r.descripcion}${r.obligatorio ? '' : ' (opcional)'}${_fotos.containsKey(r.id) ? ' ✓' : ''}', style: tema.f(15)),
                  Row(
                    spacing: 8,
                    children: [
                      Expanded(
                        child: BotonBorde(
                          titulo: 'Tomar foto',
                          icono: Icons.photo_camera_outlined,
                          alPulsar: () async {
                            final f = await _foto(camara: true);
                            if (f != null) setState(() => _fotos[r.id] = f);
                          },
                        ),
                      ),
                      Expanded(
                        child: BotonBorde(
                          titulo: 'Galería',
                          icono: Icons.photo_library_outlined,
                          alPulsar: () async {
                            final f = await _foto(camara: false);
                            if (f != null) setState(() => _fotos[r.id] = f);
                          },
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            Campo(etiqueta: 'Comentario (opcional)', valor: _comentario, lineas: 2, alCambiar: (v) => _comentario = v),
            if (faltan.isNotEmpty) Text('Falta: ${faltan.join(', ')}.', style: tema.f(14, color: c.suave)),
            BotonGrande(titulo: 'Enviar trámite', cargando: enviando, alPulsar: faltan.isEmpty ? enviar : null),
          ],
          BotonBorde(titulo: 'Cancelar', color: c.suave, alPulsar: () => setState(() => _abierto = false)),
        ],
        if (_mensaje != null) Text(_mensaje!, style: tema.f(14, color: c.suave)),
        if (error != null) MensajeError(error),
        for (final t in tramites.take(6)) _tramite(tema, t),
      ],
    );
  }

  Widget _tramite(TemaApp tema, Json t) {
    final c = tema.c;
    final api = ref.read(clienteProvider);
    final (texto, tono) = _estadoTramite[t['estado']] ?? ('${t['estado']}', Tono.neutro);
    final id = entero(t['id'])!;
    final respuesta = _respuesta?.id == id ? _respuesta : null;
    return Fila(
      children: [
        Text('${t['tipo']} · ${t['alumno']}', style: tema.f(15, peso: FontWeight.w600)),
        Text('${t['numero']} · ${t['anulado'] == true ? 'Documento anulado' : texto}', style: tema.f(14, color: colorTono(tema, tono))),
        if (t['cargo_monto'] != null && t['pagado'] != true && t['estado'] != 'rechazado')
          Text('Pendiente de pago: ${soles(numero(t['cargo_monto']))} (en Pagos).', style: tema.f(14, color: c.suave)),
        if (t['estado'] == 'entregado' && t['anulado'] != true)
          BotonGrande(
            titulo: 'Descargar documento',
            icono: Icons.download_outlined,
            alPulsar: () => ejecutar(() async => abrirEnlace((await api.pedirMapa('$_ruta/$id/documento'))['url'] as String)),
          ),
        if (t['estado'] == 'observado')
          if (respuesta == null)
            BotonBorde(titulo: 'Responder la observación', alPulsar: () => setState(() => _respuesta = (id: id, texto: '', foto: null)))
          else ...[
            Campo(
              etiqueta: 'Tu respuesta',
              valor: respuesta.texto,
              lineas: 2,
              alCambiar: (v) => setState(() => _respuesta = (id: id, texto: v, foto: respuesta.foto)),
            ),
            BotonBorde(
              titulo: respuesta.foto != null ? 'Foto adjunta ✓' : 'Adjuntar foto corregida',
              icono: Icons.photo_camera_outlined,
              alPulsar: () async {
                final f = await _foto(camara: true);
                if (f != null) setState(() => _respuesta = (id: id, texto: _respuesta?.texto ?? '', foto: f));
              },
            ),
            BotonGrande(
              titulo: 'Enviar respuesta',
              cargando: enviando,
              alPulsar: respuesta.texto.trim().isEmpty && respuesta.foto == null
                  ? null
                  : () => ejecutar(() async {
                      final datos = FormData.fromMap({
                        if (respuesta.texto.trim().isNotEmpty) 'comentario': respuesta.texto.trim(),
                        if (respuesta.foto != null) 'adjuntos[0]': await MultipartFile.fromFile(respuesta.foto!.path, filename: respuesta.foto!.name),
                      });
                      await api.pedir('$_ruta/$id/respuesta', metodo: 'POST', cuerpo: datos);
                      setState(() {
                        _respuesta = null;
                        _mensaje = 'Respuesta enviada: el colegio vuelve a revisar tu trámite.';
                      });
                      ref.invalidate(consultaProvider(_ruta));
                    }),
            ),
          ],
      ],
    );
  }
}

// ── Biblioteca (EDUN-154, EDUN-157).

class Biblioteca extends ConsumerStatefulWidget {
  const Biblioteca({super.key});

  @override
  ConsumerState<Biblioteca> createState() => _BibliotecaState();
}

class _BibliotecaState extends ConsumerState<Biblioteca> with Envio {
  static const _ruta = '/biblioteca/mia';
  var _buscar = '';
  var _libros = <Json>[];

  /// Lo último que se buscó (para decir «no encontramos…» si no hubo resultados).
  String? _buscado;
  String? _mensaje;

  @override
  Widget build(BuildContext context) {
    final tema = ref.watch(temaProvider);
    final c = tema.c;
    final api = ref.read(clienteProvider);
    Future<void> leer(Object? id) => ejecutar(() async {
      await abrirEnlace((await api.pedirMapa('/biblioteca/digitales/$id/lectura', metodo: 'POST'))['url'] as String);
      ref.invalidate(consultaProvider(_ruta));
    });
    Future<void> buscar() => ejecutar(() async {
      FocusScope.of(context).unfocus();
      final texto = _buscar.trim();
      final r = await api.pedirMapa('/biblioteca/catalogo?buscar=${Uri.encodeQueryComponent(texto)}');
      setState(() {
        _libros = lista(r['data']).take(8).toList();
        _buscado = texto;
      });
    });
    return Consulta(
      _ruta,
      silencioso: true,
      contenido: (datos) {
        final mia = mapa(datos);
        return Hoja(
          children: [
            const TituloHoja(icono: Icons.local_library_outlined, titulo: 'Biblioteca'),
            for (final p in lista(mia['prestamos']))
              Text(
                '${p['titulo']} · ${p['alumno']} · devolver el ${diaMes('${p['vence']}')}${p['vencido'] == true ? ' (vencido)' : ''}',
                style: tema.f(14, color: p['vencido'] == true ? colorTono(tema, Tono.mal) : c.suave),
              ),
            for (final r in lista(mia['reservas']))
              Text('Reserva: ${r['titulo']} · ${r['estado'] == 'disponible' ? 'lista para recoger' : 'en espera'}', style: tema.f(14, color: c.suave)),
            for (final d in lista(mia['digitales'])) BotonBorde(titulo: 'Seguir leyendo: ${d['titulo']}', alPulsar: () => leer(d['id'])),
            Row(
              spacing: 8,
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Expanded(
                  child: Campo(etiqueta: 'Buscar un libro', valor: _buscar, alCambiar: (v) => setState(() => _buscar = v)),
                ),
                IconButton.filled(
                  tooltip: 'Buscar',
                  style: IconButton.styleFrom(backgroundColor: c.acento, foregroundColor: c.sobreAcento, minimumSize: const Size(50, 50)),
                  onPressed: _buscar.trim().length < 2 ? null : buscar,
                  icon: const Icon(Icons.search),
                ),
              ],
            ),
            if (_buscado != null && _libros.isEmpty && !enviando) Vacio('No encontramos libros con «$_buscado».'),
            for (final l in _libros)
              Fila(
                children: [
                  Text('${l['titulo']}${l['autor'] != null ? ' · ${l['autor']}' : ''}', style: tema.f(15, peso: FontWeight.w600)),
                  if (l['tipo'] == 'ebook')
                    BotonGrande(titulo: 'Leer', alPulsar: () => leer(l['id']))
                  else
                    BotonBorde(
                      titulo: (entero(l['disponibles']) ?? 0) > 0 ? 'Reservar (hay disponibles)' : 'Reservar y avisarme',
                      alPulsar: () => ejecutar(() async {
                        final r = await api.pedirMapa('/biblioteca/reservas', metodo: 'POST', cuerpo: {'bib_libro_id': l['id']});
                        setState(
                          () => _mensaje = r['estado'] == 'disponible' ? 'Reservado: recógelo en la biblioteca.' : 'Reservado: te avisaremos cuando vuelva.',
                        );
                        ref.invalidate(consultaProvider(_ruta));
                      }),
                    ),
                ],
              ),
            if (_mensaje != null) Text(_mensaje!, style: tema.f(14, color: c.suave)),
            if (error != null) MensajeError(error),
          ],
        );
      },
    );
  }
}
