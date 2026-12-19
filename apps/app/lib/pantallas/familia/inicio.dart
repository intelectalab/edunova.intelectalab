import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../logica/familia.dart';
import '../../logica/json.dart';
import '../../logica/navegacion.dart';
import '../../logica/vista.dart';
import '../../nucleo/api.dart';
import '../../nucleo/familia.dart';
import '../../nucleo/sesion.dart';
import '../../tema/paleta.dart';
import '../../widgets/comunes.dart';
import 'piezas.dart';
import 'servicios.dart';

// Inicio de la familia (MOB-01): hijo, pensión, asistencia de hoy, notas recientes, tareas, comunicado
// importante y servicios. El colegio elige qué tarjetas se ven y en qué orden (Vista de la app).

class InicioFamilia extends ConsumerStatefulWidget {
  const InicioFamilia({super.key});

  @override
  ConsumerState<InicioFamilia> createState() => _InicioFamiliaState();
}

class _InicioFamiliaState extends ConsumerState<InicioFamilia> with Envio {
  void _academico(SeccionAcademico s) {
    ref.read(seccionAcademicoProvider.notifier).elegir(s);
    ref.read(pestanaProvider.notifier).abrir(Pestana.academico);
  }

  @override
  Widget build(BuildContext context) {
    final tema = ref.watch(temaProvider);
    final familia = ref.watch(familiaProvider);
    final resumen = familia.value;
    final hijo = ref.watch(hijoProvider);
    final vista = ref.watch(vistaProvider).value;
    final colegio = ref.watch(sesionProvider).colegio;
    final pestana = ref.read(pestanaProvider.notifier);
    final api = ref.read(clienteProvider);
    final servicios = serviciosFamilia(colegio?.modulos, vista?.serviciosOcultos ?? const []);

    Widget? bloque(ClaveTarjeta clave) => switch (clave) {
      ClaveTarjeta.pension => hijo?.pension == null ? null : TarjetaPension(pension: hijo!.pension!, alPagar: () => pestana.abrir(Pestana.pagos)),
      ClaveTarjeta.asistencia => hijo == null || !hijo.tieneAsistencia ? null : _asistencia(tema, hijo),
      ClaveTarjeta.notas => hijo == null || !(resumen?.modulos.contains('CAL') ?? false) ? null : _notas(tema, hijo, api),
      ClaveTarjeta.tareas => hijo == null || hijo.tareasPendientes == 0 ? null : _tareas(tema, hijo),
      ClaveTarjeta.comunicado => hijo?.comunicado == null ? null : _comunicado(tema, hijo!, api),
      ClaveTarjeta.banner => const BannerAnuncio(),
      ClaveTarjeta.servicios => hijo == null || servicios.isEmpty ? null : _servicios(tema, servicios),
    };

    return Pantalla(
      cabecera: CabeceraFamilia(subtitulo: vista?.bienvenida),
      alRecargar: ref.read(sesionProvider.notifier).refrescar,
      children: [
        if (colegio?.estado == 'suspendido') const MensajeError('El acceso del colegio está pausado. Comunícate con el colegio.'),
        if (familia.hasError && resumen == null)
          Hoja(
            children: [
              MensajeError(familia.error is ErrorApi ? (familia.error! as ErrorApi).mensaje : 'No se pudo cargar el inicio.'),
              BotonGrande(titulo: 'Reintentar', icono: Icons.refresh, alPulsar: () => ref.invalidate(familiaProvider)),
            ],
          ),
        if (resumen == null && !familia.hasError) const Vacio('Cargando…'),
        if (resumen != null && hijo == null) const Hoja(children: [Vacio('Tu cuenta aún no tiene hijos vinculados. Comunícate con secretaría del colegio.')]),
        if (hijo != null) ...[const SelectorHijo(), const Ratificacion()],
        for (final clave in ordenInicio(vista?.tarjetas)) ?bloque(clave),
        if (error != null) MensajeError(error),
      ],
    );
  }

  Widget _asistencia(TemaApp tema, Hijo hijo) {
    final c = tema.c;
    final a = estadoAsistencia(hijo.asistenciaHoy, diaDeClases: hijo.diaDeClases);
    final hoy = hijo.asistenciaHoy;
    final porcentaje = hijo.porcentajeMes;
    // Como el kit: el estado en una ficha y, si ya marcó, la hora y dónde se registró en dos recuadros.
    final grande = letraGrande(context);
    Widget recuadro(String etiqueta, Widget valor, [Widget? pie]) => (grande ? (Widget w) => w : (Widget w) => Expanded(child: w))(
      Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(color: c.acento.withAlpha(0x0F), borderRadius: BorderRadius.circular(10)),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: 4,
          children: [
            Text(etiqueta, style: tema.f(13, color: c.suave)),
            valor,
            ?pie,
          ],
        ),
      ),
    );
    return Hoja(
      children: [
        TituloHoja(icono: Icons.fingerprint, titulo: 'Asistencia de hoy', derecha: Insignia(hoy == null ? a.texto : '${hoy.estado} · ${a.texto}', a.tono)),
        if (hoy?.hora != null && (hoy!.estado == 'P' || hoy.estado == 'T'))
          IntrinsicHeight(
            // Con letra grande, un recuadro debajo del otro.
            child: Flex(
              direction: grande ? Axis.vertical : Axis.horizontal,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: 10,
              children: [
                recuadro(
                  'Hora de ingreso',
                  Text.rich(
                    TextSpan(
                      text: hoy.hora,
                      style: tema.f(26, peso: FontWeight.w700),
                      children: [
                        TextSpan(
                          text: ' h',
                          style: tema.f(14, color: c.suave),
                        ),
                      ],
                    ),
                  ),
                  Row(
                    spacing: 4,
                    children: [
                      Icon(hoy.estado == 'P' ? Icons.alarm_on : Icons.alarm, size: 16, color: colorTono(tema, a.tono)),
                      Flexible(
                        child: Text(
                          hoy.estado == 'P' ? 'A tiempo' : 'Tarde',
                          style: tema.f(13, peso: FontWeight.w600, color: colorTono(tema, a.tono)),
                        ),
                      ),
                    ],
                  ),
                ),
                recuadro('Registro', Text(lugarRegistro(hijo.origenAsistencia), style: tema.f(16, peso: FontWeight.w600))),
              ],
            ),
          )
        else
          Text(a.detalle, style: tema.f(15, color: c.suave)),
        Enlace(
          porcentaje != null ? 'Ver récord del mes (${porcentaje.round()} %)' : 'Ver récord del mes',
          alPulsar: () => _academico(SeccionAcademico.asistencia),
        ),
      ],
    );
  }

  Widget _notas(TemaApp tema, Hijo hijo, Cliente api) {
    final c = tema.c;
    final libreta = hijo.libreta;
    return Hoja(
      children: [
        TituloHoja(
          icono: Icons.chrome_reader_mode_outlined,
          titulo: 'Notas recientes',
          derecha: libreta != null ? Text(libreta.periodo, style: tema.f(13, color: c.suave)) : null,
        ),
        if (hijo.notasRecientes.isEmpty) const Vacio('Aún no hay notas registradas este periodo.'),
        for (final n in hijo.notasRecientes)
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(color: c.acento.withAlpha(0x0F), borderRadius: BorderRadius.circular(10)),
            child: Row(
              spacing: 12,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    spacing: 2,
                    children: [
                      Text(n.area, style: tema.f(17, peso: FontWeight.w700)),
                      Text(n.actividad, maxLines: 1, overflow: TextOverflow.ellipsis, style: tema.f(15)),
                      Text('Prof. ${n.docente}', style: tema.f(13, color: c.suave)),
                    ],
                  ),
                ),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  spacing: 4,
                  children: [
                    Insignia(n.valor, tonoNota(n.valor)),
                    if (nivelNota(n.valor) case final nivel?)
                      Text(
                        nivel,
                        style: tema.f(12, peso: FontWeight.w600, color: colorTono(tema, tonoNota(n.valor))),
                      ),
                  ],
                ),
              ],
            ),
          ),
        if (libreta != null)
          BotonTono(
            titulo: 'Ver libreta completa',
            icono: Icons.description_outlined,
            alPulsar: () => ejecutar(() async => abrirEnlace((await api.pedirMapa('/familia/libretas/${libreta.id}'))['url'] as String)),
          ),
        Enlace('Ver todas las notas', alPulsar: () => _academico(SeccionAcademico.notas)),
      ],
    );
  }

  Widget _tareas(TemaApp tema, Hijo hijo) {
    final c = tema.c;
    final n = hijo.tareasPendientes;
    return Semantics(
      button: true,
      child: InkWell(
        borderRadius: BorderRadius.circular(18),
        onTap: () => _academico(SeccionAcademico.tareas),
        child: Hoja(
          children: [
            Row(
              spacing: 12,
              children: [
                Icon(Icons.assignment_outlined, size: 24, color: c.acento),
                Expanded(
                  child: Text('$n ${n == 1 ? 'tarea pendiente' : 'tareas pendientes'}', style: tema.f(16, peso: FontWeight.w600)),
                ),
                Icon(Icons.chevron_right, color: c.suave),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _comunicado(TemaApp tema, Hijo hijo, Cliente api) {
    final c = tema.c;
    final k = hijo.comunicado!;
    return Hoja(
      children: [
        TituloHoja(icono: Icons.campaign_outlined, titulo: 'Comunicado importante', derecha: k.leidoAt == null ? const Insignia('Nuevo', Tono.mal) : null),
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(color: c.suaveAcento, borderRadius: BorderRadius.circular(12)),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: 6,
            children: [
              Text(fechaLarga(k.enviadoAt), style: tema.f(13, color: c.suave)),
              Text(k.titulo, style: tema.f(17, peso: FontWeight.w700)),
              Text(k.contenido, maxLines: 5, overflow: TextOverflow.ellipsis, style: tema.f(15).copyWith(height: 1.45)),
            ],
          ),
        ),
        if (k.requiereConfirmacion && k.confirmadoAt == null)
          BotonTono(
            titulo: enviando ? 'Un momento…' : 'Confirmar lectura',
            icono: Icons.check,
            alPulsar: enviando
                ? null
                : () => ejecutar(() async {
                    await api.pedir('/familia/comunicados/${k.id}', metodo: 'POST', cuerpo: {'confirmar': true});
                    ref.invalidate(familiaProvider);
                  }),
          ),
        Enlace(
          hijo.comunicadosSinLeer > 1 ? 'Ver comunicados (${hijo.comunicadosSinLeer} sin leer)' : 'Ver comunicados',
          alPulsar: () => ref.read(pestanaProvider.notifier).abrir(Pestana.avisos),
        ),
      ],
    );
  }

  Widget _servicios(TemaApp tema, List<ClaveServicio> servicios) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    spacing: 10,
    children: [
      Semantics(
        header: true,
        child: Text('Servicios del colegio', style: tema.f(18, peso: FontWeight.w700)),
      ),
      // Tres por fila; cada fila toma el alto del acceso más alto (títulos de una o dos líneas, letra grande).
      for (var i = 0; i < servicios.length; i += 3)
        IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: 10,
            children: [
              for (var j = i; j < i + 3; j++)
                Expanded(
                  child: j >= servicios.length
                      ? const SizedBox.shrink()
                      : Acceso(
                          icono: iconosServicio[servicios[j]]!,
                          titulo: servicios[j].titulo,
                          alPulsar: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => ServicioFamilia(clave: servicios[j]))),
                        ),
                ),
            ],
          ),
        ),
    ],
  );
}

class TarjetaPension extends ConsumerWidget {
  const TarjetaPension({super.key, required this.pension, required this.alPagar});

  final Pension pension;
  final VoidCallback alPagar;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tema = ref.watch(temaProvider);
    final c = tema.c;
    final p = pension.proximo;
    if (p == null) {
      return Hoja(
        children: [
          Row(
            spacing: 12,
            children: [
              Icon(Icons.check_circle, size: 26, color: colorTono(tema, Tono.bien)),
              Expanded(
                child: Text('Sin pagos pendientes', style: tema.f(16, peso: FontWeight.w600)),
              ),
            ],
          ),
        ],
      );
    }
    final estado = estadoPension(pension);
    final tono = colorTono(tema, estado.tono);
    // Con letra grande el monto baja debajo del concepto (en fila no caben y el concepto se parte).
    final grande = letraGrande(context);
    final concepto = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: 4,
      children: [
        if (estado.tono != Tono.bien)
          Row(
            spacing: 4,
            children: [
              Icon(Icons.error, size: 16, color: tono),
              Flexible(
                child: Text(
                  estado.texto.toUpperCase(),
                  style: tema.f(13, peso: FontWeight.w700, color: tono),
                ),
              ),
            ],
          ),
        Text(p.descripcion, style: tema.f(19, peso: FontWeight.w700)),
      ],
    );
    final monto = Column(
      crossAxisAlignment: grande ? CrossAxisAlignment.start : CrossAxisAlignment.end,
      children: [
        Text('Total a pagar', style: tema.f(13, color: c.suave)),
        Text(
          soles(p.saldo),
          style: tema.f(26, peso: FontWeight.w800, color: c.acento),
        ),
      ],
    );
    return Hoja(
      children: [
        if (grande)
          Column(crossAxisAlignment: CrossAxisAlignment.start, spacing: 8, children: [concepto, monto])
        else
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: 12,
            children: [
              Expanded(child: concepto),
              monto,
            ],
          ),
        Container(
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(color: c.suaveAcento, borderRadius: BorderRadius.circular(10)),
          child: Row(
            spacing: 8,
            children: [
              Icon(Icons.calendar_today_outlined, size: 18, color: c.suave),
              Expanded(
                child: Text.rich(
                  TextSpan(
                    text: 'Vence: ',
                    children: [
                      TextSpan(
                        text: fechaLarga(p.vencimiento),
                        style: const TextStyle(fontWeight: FontWeight.w700),
                      ),
                    ],
                  ),
                  style: tema.f(15),
                ),
              ),
              if (estado.tono == Tono.bien)
                Text(
                  'Al día',
                  style: tema.f(14, peso: FontWeight.w600, color: tono),
                ),
            ],
          ),
        ),
        if (pension.deudaVencida > 0)
          Text(
            'Deuda vencida: ${soles(pension.deudaVencida)}',
            style: tema.f(14, peso: FontWeight.w600, color: colorTono(tema, Tono.mal)),
          ),
        if (pension.enLinea)
          BotonGrande(titulo: 'Pagar en línea', icono: Icons.credit_card, alPulsar: alPagar)
        else
          BotonBorde(titulo: 'Ver estado de cuenta', icono: Icons.account_balance_wallet_outlined, alPulsar: alPagar),
      ],
    );
  }
}

/// EDUN-55 · Ratificar la matrícula del próximo año desde la app.
class Ratificacion extends ConsumerStatefulWidget {
  const Ratificacion({super.key});

  @override
  ConsumerState<Ratificacion> createState() => _RatificacionState();
}

class _RatificacionState extends ConsumerState<Ratificacion> with Envio {
  static const _ruta = '/familia/ratificacion';
  final _acepta = <int, bool>{};
  String? _ok;

  @override
  Widget build(BuildContext context) {
    final tema = ref.watch(temaProvider);
    return Consulta(
      _ruta,
      silencioso: true,
      contenido: (datos) {
        final pendientes = lista(mapa(datos)['hijos']).where((h) => h['matricula'] == null && h['condiciones'] != null && h['seccion'] != null).toList();
        if (pendientes.isEmpty && _ok == null) return const SizedBox.shrink();
        return Hoja(
          children: [
            const TituloHoja(icono: Icons.how_to_reg_outlined, titulo: 'Ratificar matrícula'),
            if (_ok != null) Text(_ok!, style: tema.f(15)),
            for (final h in pendientes) ..._hijo(tema, h),
            if (error != null) MensajeError(error),
          ],
        );
      },
    );
  }

  List<Widget> _hijo(TemaApp tema, Json h) {
    final id = entero(h['alumno_id']) ?? 0;
    final alumno = '${h['alumno']}';
    final anio = '${h['anio']}';
    return [
      Text('$alumno: vacante en ${mapa(h['seccion'])['nombre']} para $anio.', style: tema.f(15)),
      Text(
        '${mapa(h['condiciones'])['contenido'] ?? ''}',
        maxLines: 6,
        overflow: TextOverflow.ellipsis,
        style: tema.f(14, color: tema.c.suave),
      ),
      SwitchListTile(
        contentPadding: EdgeInsets.zero,
        value: _acepta[id] ?? false,
        title: Text('Acepto las condiciones económicas $anio', style: tema.f(15)),
        onChanged: (v) => setState(() => _acepta[id] = v),
      ),
      BotonGrande(
        titulo: 'Ratificar',
        cargando: enviando,
        alPulsar: _acepta[id] == true
            ? () => ejecutar(() async {
                final r = await ref.read(clienteProvider).pedirMapa(_ruta, metodo: 'POST', cuerpo: {'alumno_id': id, 'acepta_condiciones': true});
                setState(
                  () => _ok = r['estado'] == 'matriculado'
                      ? 'Matrícula $anio de $alumno confirmada.'
                      : 'Vacante reservada. Paga la matrícula de $alumno en Pagos para confirmarla.',
                );
                ref
                  ..invalidate(consultaProvider(_ruta))
                  ..invalidate(familiaProvider);
              })
            : null,
      ),
    ];
  }
}
