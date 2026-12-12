import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../logica/familia.dart' show entero, fechaDeHoy, fechaLarga, numero, soles;
import '../logica/json.dart';
import '../logica/navegacion.dart' show Tono;
import '../logica/oficina.dart';
import '../nucleo/familia.dart' show consultaProvider;
import '../nucleo/sesion.dart';
import '../tema/paleta.dart';
import '../widgets/comunes.dart';
import 'familia/piezas.dart';

// Dirección y oficina (S39): los indicadores del día y lo que espera una decisión, con aprobaciones rápidas de
// justificaciones y salidas anticipadas. Cada persona ve solo lo de sus permisos; el resto del trabajo está en la web.

const rutaOficina = '/app/oficina';

class InicioOficina extends ConsumerWidget {
  const InicioOficina({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tema = ref.watch(temaProvider);
    final estado = ref.watch(sesionProvider);
    return Pantalla(
      cabecera: CabeceraRol(subtitulo: ref.watch(vistaProvider).value?.bienvenida, conAvisos: false),
      alRecargar: () async {
        ref.invalidate(consultaProvider(rutaOficina));
        await ref.read(sesionProvider.notifier).refrescar();
      },
      children: [
        Hoja(
          children: [
            Text('Hola, ${estado.sesion?.usuario.nombres ?? ''}', style: tema.f(21, peso: FontWeight.w700)),
            Text(fechaDeHoy(), style: tema.f(14, color: tema.c.suave)),
          ],
        ),
        Consulta(
          rutaOficina,
          alFallar: (m) => Hoja(
            children: [
              MensajeError(m),
              BotonGrande(titulo: 'Reintentar', icono: Icons.refresh, alPulsar: () => ref.invalidate(consultaProvider(rutaOficina))),
            ],
          ),
          contenido: (datos) {
            final j = mapa(datos);
            final puede = mapa(j['puede']);
            final bloques = <Widget>[
              if (j['asistencia'] is Map) _Asistencia(mapa(j['asistencia'])),
              if (j['justificaciones'] is Map) _Justificaciones(mapa(j['justificaciones']), puedeResolver: puede['resolver_justificaciones'] == true),
              if (j['salidas'] is Map) _Salidas(mapa(j['salidas']), puedeAutorizar: puede['autorizar_salidas'] == true),
              if (j['pagos'] is Map) _Pagos(mapa(j['pagos'])),
              if (j['tramites'] is Map || j['conducta'] is Map || j['admision'] is Map) _Pendientes(j),
            ];
            if (bloques.isEmpty) {
              return const Hoja(children: [Vacio('Tu rol no tiene indicadores en la app con los módulos que usa el colegio. Tu trabajo está en la web.')]);
            }
            return Column(crossAxisAlignment: CrossAxisAlignment.stretch, spacing: 14, children: bloques);
          },
        ),
        const BannerAnuncio(),
      ],
    );
  }
}

/// Un número grande con su etiqueta (asistencia, recaudación).
class _Cifra extends ConsumerWidget {
  const _Cifra(this.valor, this.etiqueta, {this.tono = Tono.neutro});

  final String valor;
  final String etiqueta;
  final Tono tono;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tema = ref.watch(temaProvider);
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 6),
      decoration: BoxDecoration(
        color: tema.acc.contraste ? tema.c.tarjeta : tonos[tono]!.fondo,
        borderRadius: BorderRadius.circular(12),
        border: tema.acc.contraste ? Border.all(color: tema.c.borde) : null,
      ),
      child: Column(
        children: [
          Text(
            valor,
            style: tema.f(22, peso: FontWeight.w800, color: colorTono(tema, tono)),
          ),
          Text(
            etiqueta,
            textAlign: TextAlign.center,
            style: tema.f(12, color: colorTono(tema, tono)),
          ),
        ],
      ),
    );
  }
}

class _Asistencia extends ConsumerWidget {
  const _Asistencia(this.a);

  final Json a;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tema = ref.watch(temaProvider);
    final porcentaje = a['porcentaje'];
    final sinRegistro = entero(a['sin_registro']) ?? 0;
    return Hoja(
      children: [
        TituloHoja(
          icono: Icons.fingerprint,
          titulo: 'Asistencia de hoy',
          derecha: porcentaje != null ? Insignia('${numero(porcentaje).round()} %', tonoAsistencia(porcentaje)) : null,
        ),
        Row(
          spacing: 8,
          children: [
            Expanded(child: _Cifra('${entero(a['presentes']) ?? 0}', 'Presentes', tono: Tono.bien)),
            Expanded(child: _Cifra('${entero(a['tardanzas']) ?? 0}', 'Tardanzas', tono: Tono.atencion)),
            Expanded(child: _Cifra('${entero(a['faltas']) ?? 0}', 'Faltas', tono: Tono.mal)),
          ],
        ),
        Text(
          // Sin clases hoy (sábado, feriado o vacaciones) no hay nada «sin registrar».
          '${entero(a['matriculados']) ?? 0} matriculados'
          '${a['dia_de_clases'] == false
              ? ' · hoy no hay clases'
              : sinRegistro > 0
              ? ' · ${plural(sinRegistro, 'sin registrar aún', 'sin registrar aún')}'
              : ''}'
          '${(entero(a['justificadas']) ?? 0) > 0 ? ' · ${plural(entero(a['justificadas'])!, 'justificada', 'justificadas')}' : ''}',
          style: tema.f(14, color: tema.c.suave),
        ),
      ],
    );
  }
}

class _Pagos extends ConsumerWidget {
  const _Pagos(this.p);

  final Json p;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tema = ref.watch(temaProvider);
    final v = variacion(p['recaudado_mes'], p['recaudado_mes_anterior']);
    final mora = p['morosidad'] is Map ? mapa(p['morosidad']) : null;
    return Hoja(
      children: [
        const TituloHoja(icono: Icons.account_balance_wallet_outlined, titulo: 'Recaudación del mes'),
        Text(
          soles(numero(p['recaudado_mes'])),
          style: tema.f(28, peso: FontWeight.w800, color: tema.c.acento),
        ),
        if (v != null)
          Text(
            v.texto,
            style: tema.f(14, peso: FontWeight.w600, color: colorTono(tema, v.tono)),
          ),
        if (mora != null) ...[
          Fila(
            children: [
              Text('Deuda vencida', style: tema.f(15, peso: FontWeight.w700)),
              Text(
                '${soles(numero(mora['deuda']))} · ${plural(entero(mora['familias']) ?? 0, 'familia', 'familias')}',
                style: tema.f(15, color: colorTono(tema, numero(mora['deuda']) > 0 ? Tono.mal : Tono.bien)),
              ),
              // Tramos de la API: «1-30», «31-60» y «60+» días de atraso.
              for (final MapEntry(key: tramo, value: t) in mapa(mora['tramos']).entries)
                if (numero(mapa(t)['deuda']) > 0)
                  Text(
                    '${tramo == '60+' ? 'Más de 60' : tramo.replaceFirst('-', ' a ')} días: ${soles(numero(mapa(t)['deuda']))} · ${plural(entero(mapa(t)['familias']) ?? 0, 'familia', 'familias')}',
                    style: tema.f(13, color: tema.c.suave),
                  ),
            ],
          ),
        ],
      ],
    );
  }
}

/// Aceptar o rechazar con un motivo opcional (justificaciones y salidas anticipadas).
Future<String?> _pedirMotivo(BuildContext context, WidgetRef ref, String titulo) {
  final tema = ref.read(temaProvider);
  var texto = '';
  return showDialog<String>(
    context: context,
    builder: (contexto) => AlertDialog(
      backgroundColor: tema.c.tarjeta,
      title: Text(titulo, style: tema.f(18, peso: FontWeight.w700)),
      content: Campo(etiqueta: 'Motivo para la familia (opcional)', valor: '', lineas: 2, alCambiar: (v) => texto = v),
      actions: [
        TextButton(onPressed: () => Navigator.pop(contexto), child: const Text('Cancelar')),
        FilledButton(onPressed: () => Navigator.pop(contexto, texto.trim()), child: const Text('Rechazar')),
      ],
    ),
  );
}

class _Justificaciones extends ConsumerStatefulWidget {
  const _Justificaciones(this.j, {required this.puedeResolver});

  final Json j;
  final bool puedeResolver;

  @override
  ConsumerState<_Justificaciones> createState() => _JustificacionesState();
}

class _JustificacionesState extends ConsumerState<_Justificaciones> with Envio {
  String? _hecho;

  Future<void> _resolver(Json x, {required bool aceptar}) async {
    String? respuesta;
    if (!aceptar) {
      respuesta = await _pedirMotivo(context, ref, 'Rechazar la justificación');
      if (respuesta == null) return;
    }
    await ejecutar(() async {
      await ref
          .read(clienteProvider)
          .pedir(
            '/asistencia/justificaciones/${x['id']}',
            metodo: 'POST',
            cuerpo: {'decision': aceptar ? 'aceptar' : 'rechazar', 'respuesta': (respuesta?.isEmpty ?? true) ? null : respuesta},
          );
      setState(() => _hecho = '${aceptar ? 'Aceptaste' : 'Rechazaste'} la justificación de ${x['alumno']}. La familia recibe el aviso.');
      ref.invalidate(consultaProvider(rutaOficina));
    });
  }

  @override
  Widget build(BuildContext context) {
    final tema = ref.watch(temaProvider);
    final c = tema.c;
    final n = entero(widget.j['pendientes']) ?? 0;
    final listaJ = lista(widget.j['lista']);
    return Hoja(
      children: [
        TituloHoja(icono: Icons.edit_note, titulo: 'Justificaciones', derecha: n > 0 ? Insignia('$n', Tono.atencion) : null),
        if (n == 0) const Vacio('No hay justificaciones por resolver.'),
        for (final x in listaJ)
          Fila(
            children: [
              Text('${x['alumno']} · ${x['seccion'] ?? ''}', style: tema.f(16, peso: FontWeight.w700)),
              Text(
                '${rangoDias('${x['desde']}', '${x['hasta']}', fechaLarga)}${(entero(x['faltas']) ?? 0) > 0 ? ' · ${plural(entero(x['faltas'])!, 'falta', 'faltas')}' : ''}',
                style: tema.f(14, color: c.suave),
              ),
              Text('${x['motivo']}', style: tema.f(15)),
              if (x['tiene_sustento'] == true)
                Enlace(
                  'Ver sustento',
                  alPulsar: () =>
                      ejecutar(() async => abrirEnlace((await ref.read(clienteProvider).pedirMapa('/justificaciones/${x['id']}/sustento'))['url'] as String)),
                ),
              if (widget.puedeResolver)
                Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: Row(
                    spacing: 8,
                    children: [
                      Expanded(
                        child: BotonGrande(titulo: 'Aceptar', icono: Icons.check, cargando: enviando, alPulsar: () => _resolver(x, aceptar: true)),
                      ),
                      Expanded(
                        child: BotonBorde(titulo: 'Rechazar', color: colorTono(tema, Tono.mal), alPulsar: enviando ? null : () => _resolver(x, aceptar: false)),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        if (n > listaJ.length) Text('Y ${n - listaJ.length} más en la web.', style: tema.f(14, color: c.suave)),
        if (_hecho != null)
          Text(
            _hecho!,
            style: tema.f(14, peso: FontWeight.w600, color: colorTono(tema, Tono.bien)),
          ),
        if (error != null) MensajeError(error),
      ],
    );
  }
}

class _Salidas extends ConsumerStatefulWidget {
  const _Salidas(this.s, {required this.puedeAutorizar});

  final Json s;
  final bool puedeAutorizar;

  @override
  ConsumerState<_Salidas> createState() => _SalidasState();
}

class _SalidasState extends ConsumerState<_Salidas> with Envio {
  String? _hecho;

  Future<void> _resolver(Json x, {required bool autorizar}) async {
    String? respuesta;
    if (!autorizar) {
      respuesta = await _pedirMotivo(context, ref, 'No autorizar la salida');
      if (respuesta == null) return;
    }
    await ejecutar(() async {
      await ref
          .read(clienteProvider)
          .pedir(
            '/porteria/anticipadas/${x['id']}/decision',
            metodo: 'POST',
            cuerpo: {'decision': autorizar ? 'autorizar' : 'rechazar', 'respuesta': (respuesta?.isEmpty ?? true) ? null : respuesta},
          );
      setState(() => _hecho = '${autorizar ? 'Autorizaste' : 'No autorizaste'} la salida de ${x['alumno']}. La familia y portería reciben el aviso.');
      ref.invalidate(consultaProvider(rutaOficina));
    });
  }

  @override
  Widget build(BuildContext context) {
    final tema = ref.watch(temaProvider);
    final c = tema.c;
    final n = entero(widget.s['pendientes']) ?? 0;
    final listaS = lista(widget.s['lista']);
    return Hoja(
      children: [
        TituloHoja(icono: Icons.directions_walk, titulo: 'Salidas anticipadas', derecha: n > 0 ? Insignia('$n', Tono.atencion) : null),
        if (n == 0) const Vacio('No hay salidas anticipadas por autorizar.'),
        for (final x in listaS)
          Fila(
            children: [
              Text('${x['alumno']} · ${x['seccion'] ?? ''}', style: tema.f(16, peso: FontWeight.w700)),
              Text(
                '${fechaLarga('${x['fecha']}')}${x['hora'] != null ? ' a las ${x['hora']}' : ''} · con ${x['recoge'] ?? 'su apoderado'}',
                style: tema.f(14, color: c.suave),
              ),
              Text('${x['motivo']}', style: tema.f(15)),
              if (widget.puedeAutorizar)
                Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: Row(
                    spacing: 8,
                    children: [
                      Expanded(
                        child: BotonGrande(titulo: 'Autorizar', icono: Icons.check, cargando: enviando, alPulsar: () => _resolver(x, autorizar: true)),
                      ),
                      Expanded(
                        child: BotonBorde(
                          titulo: 'No autorizar',
                          color: colorTono(tema, Tono.mal),
                          alPulsar: enviando ? null : () => _resolver(x, autorizar: false),
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        if (n > listaS.length) Text('Y ${n - listaS.length} más en la web.', style: tema.f(14, color: c.suave)),
        if (_hecho != null)
          Text(
            _hecho!,
            style: tema.f(14, peso: FontWeight.w600, color: colorTono(tema, Tono.bien)),
          ),
        if (error != null) MensajeError(error),
      ],
    );
  }
}

/// Trámites, conducta de la semana y admisión: lo que espera al colegio, en una sola hoja.
class _Pendientes extends ConsumerWidget {
  const _Pendientes(this.j);

  final Json j;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tema = ref.watch(temaProvider);
    final tramites = j['tramites'] is Map ? mapa(j['tramites']) : null;
    final conducta = j['conducta'] is Map ? mapa(j['conducta']) : null;
    final admision = j['admision'] is Map ? mapa(j['admision']) : null;
    Widget linea(IconData icono, String titulo, String detalle, {Tono tono = Tono.neutro}) => Row(
      spacing: 12,
      children: [
        Icon(icono, color: tema.c.acento),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(titulo, style: tema.f(16, peso: FontWeight.w700)),
              Text(detalle, style: tema.f(14, color: tono == Tono.neutro ? tema.c.suave : colorTono(tema, tono))),
            ],
          ),
        ),
      ],
    );
    return Hoja(
      children: [
        const TituloHoja(icono: Icons.inbox_outlined, titulo: 'Para revisar en la web'),
        if (tramites != null)
          linea(
            Icons.description_outlined,
            plural(entero(tramites['pendientes']) ?? 0, 'trámite pendiente', 'trámites pendientes'),
            '${entero(tramites['nuevos']) ?? 0} nuevos · ${entero(tramites['por_firmar']) ?? 0} por firmar',
          ),
        if (conducta != null)
          linea(
            Icons.workspace_premium_outlined,
            '${plural(entero(conducta['semana']) ?? 0, 'incidencia', 'incidencias')} esta semana',
            (entero(conducta['graves']) ?? 0) > 0 ? plural(entero(conducta['graves'])!, 'grave', 'graves') : 'Ninguna grave',
            tono: (entero(conducta['graves']) ?? 0) > 0 ? Tono.mal : Tono.neutro,
          ),
        if (admision != null)
          linea(
            Icons.person_add_alt,
            '${plural(entero(admision['nuevas_semana']) ?? 0, 'postulante nuevo', 'postulantes nuevos')} esta semana',
            '${entero(admision['en_proceso']) ?? 0} en proceso de admisión',
          ),
      ],
    );
  }
}
