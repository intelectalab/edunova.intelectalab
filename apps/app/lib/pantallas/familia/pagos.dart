import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../logica/familia.dart';
import '../../logica/json.dart';
import '../../logica/navegacion.dart' show Tono;
import '../../nucleo/familia.dart';
import '../../nucleo/sesion.dart';
import '../../tema/paleta.dart';
import '../../widgets/comunes.dart';
import 'piezas.dart';

// Pagos de la familia: estado de cuenta del hijo con pago en línea (EDUN-82, EDUN-73), comprobantes,
// convenios con sus cuotas (EDUN-87) y la tienda del colegio (EDUN-181).

class PagosFamilia extends ConsumerWidget {
  const PagosFamilia({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final hijo = ref.watch(hijoProvider);
    final modulos = ref.watch(sesionProvider).colegio?.modulos;
    return Pantalla(
      cabecera: const CabeceraFamilia(titulo: 'Pagos'),
      alRecargar: ref.read(sesionProvider.notifier).refrescar,
      children: [
        const SelectorHijo(compacto: true),
        Hoja(
          children: [
            const TituloHoja(icono: Icons.account_balance_wallet_outlined, titulo: 'Estado de cuenta'),
            EstadoCuenta(key: ValueKey(hijo?.id), alumnoId: hijo?.id),
          ],
        ),
        const Convenios(),
        if (modulos == null || modulos.contains('TIE')) const Tienda(),
      ],
    );
  }
}

class EstadoCuenta extends ConsumerStatefulWidget {
  const EstadoCuenta({super.key, this.alumnoId});

  final int? alumnoId;

  @override
  ConsumerState<EstadoCuenta> createState() => _EstadoCuentaState();
}

class _EstadoCuentaState extends ConsumerState<EstadoCuenta> with Envio {
  final _elegidos = <int>{};

  bool _pagable(Json c) => ['pendiente', 'parcial'].contains(c['estado']) && '${c['emision']}'.compareTo(hoyIso()) <= 0;

  @override
  Widget build(BuildContext context) {
    final tema = ref.watch(temaProvider);
    final c = tema.c;
    return Consulta(
      '/familia/estado-cuenta',
      alFallar: (_) => const Vacio('No hay cargos registrados.'),
      contenido: (datos) {
        final j = mapa(datos);
        final hijos = lista(j['hijos']).where((h) => widget.alumnoId == null || entero(h['alumno_id']) == widget.alumnoId).toList();
        if (hijos.isEmpty) return const Vacio('No hay cargos registrados.');
        final cargos = [for (final h in hijos) ...lista(h['cargos'])];
        final total = cargos.where((k) => _elegidos.contains(entero(k['id']))).fold<double>(0, (s, k) => s + numero(k['saldo']));
        final comprobantes = lista(j['comprobantes']);
        // Sin pasarela en el colegio, los cargos se ven pero no se marcan: se paga en el colegio.
        final enLinea = j['en_linea'] != false;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 8,
          children: [
            Text(
              enLinea
                  ? 'Marca los cargos que quieres pagar. El pago en línea se confirma al instante y la boleta llega aquí.'
                  : 'Paga como te indica el colegio. Cuando registren tu pago, aparecerá aquí.',
              style: tema.f(14, color: c.suave),
            ),
            for (final h in hijos) ...[
              Text('${h['alumno']}', style: tema.f(17, peso: FontWeight.w700)),
              Text(
                '${numero(h['deuda_vencida']) > 0 ? 'Vencido: ${soles(numero(h['deuda_vencida']))} · ' : ''}Por vencer: ${soles(numero(h['por_vencer']))}',
                style: tema.f(15, color: numero(h['deuda_vencida']) > 0 ? colorTono(tema, Tono.mal) : c.suave),
              ),
              if (h['proximo'] is Map)
                Text(
                  'Próximo: ${mapa(h['proximo'])['descripcion']}, vence ${fechaLarga('${mapa(h['proximo'])['vencimiento']}')} (${soles(numero(mapa(h['proximo'])['saldo']))})',
                  style: tema.f(14, color: c.suave),
                ),
              // Cada cargo en un recuadro: se marca con un toque y el monto va a la derecha.
              for (final k in lista(h['cargos']).where(_pagable))
                Builder(
                  builder: (_) {
                    final id = entero(k['id'])!;
                    final marcado = _elegidos.contains(id);
                    final vencido = k['vencido'] == true;
                    return Semantics(
                      checked: enLinea ? marcado : null,
                      label:
                          '${enLinea ? 'Pagar ' : ''}${k['descripcion']}, ${vencido ? 'venció' : 'vence'} ${fechaLarga('${k['vencimiento']}')}, ${soles(numero(k['saldo']))}',
                      excludeSemantics: true,
                      child: Material(
                        color: marcado ? c.acento.withAlpha(0x1A) : c.acento.withAlpha(0x0A),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(10),
                          side: BorderSide(color: marcado ? c.acento : Colors.transparent, width: 1.5),
                        ),
                        child: InkWell(
                          borderRadius: BorderRadius.circular(10),
                          onTap: enLinea ? () => setState(() => marcado ? _elegidos.remove(id) : _elegidos.add(id)) : null,
                          child: Padding(
                            padding: const EdgeInsets.all(12),
                            child: Row(
                              spacing: 10,
                              children: [
                                if (enLinea) Icon(marcado ? Icons.check_box : Icons.check_box_outline_blank, color: marcado ? c.acento : c.suave),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Text('${k['descripcion']}', style: tema.f(15, peso: FontWeight.w600)),
                                      Text(
                                        '${vencido ? 'Venció' : 'Vence'} ${fechaLarga('${k['vencimiento']}')}',
                                        style: tema.f(13, color: vencido ? colorTono(tema, Tono.mal) : c.suave),
                                      ),
                                    ],
                                  ),
                                ),
                                Text(
                                  soles(numero(k['saldo'])),
                                  style: tema.f(18, peso: FontWeight.w700, color: vencido ? colorTono(tema, Tono.mal) : c.texto),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    );
                  },
                ),
              for (final k in lista(h['cargos']).where((k) => k['estado'] == 'pagado').toList().reversed.take(3).toList().reversed)
                Text('✓ ${k['descripcion']} pagado', style: tema.f(14, color: c.suave)),
            ],
            if (enLinea && _elegidos.isNotEmpty)
              BotonGrande(
                titulo: 'Pagar ${soles(total)} en línea',
                icono: Icons.credit_card,
                cargando: enviando,
                alPulsar: () => ejecutar(() async {
                  final r = await ref.read(clienteProvider).pedirMapa('/familia/pagos/ordenes', metodo: 'POST', cuerpo: {'cargos': _elegidos.toList()});
                  await abrirEnlace(r['url'] as String);
                }),
              ),
            if (comprobantes.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Text('Comprobantes', style: tema.f(15, peso: FontWeight.w700)),
              ),
            for (final k in comprobantes.take(6))
              Row(
                spacing: 8,
                children: [
                  Expanded(child: Text('${k['serie']}-${k['numero']} · ${soles(numero(k['total']))}', style: tema.f(15))),
                  if (k['pdf_archivo_id'] != null)
                    BotonBorde(
                      titulo: 'PDF',
                      icono: Icons.download_outlined,
                      alPulsar: () =>
                          ejecutar(() async => abrirEnlace((await ref.read(clienteProvider).pedirMapa('/familia/comprobantes/${k['id']}'))['url'] as String)),
                    ),
                ],
              ),
            if (error != null) MensajeError(error),
          ],
        );
      },
    );
  }
}

/// EDUN-87 · Convenios: cuotas, pagado y saldo; firmar y pagar la cuota.
class Convenios extends ConsumerStatefulWidget {
  const Convenios({super.key});

  @override
  ConsumerState<Convenios> createState() => _ConveniosState();
}

class _ConveniosState extends ConsumerState<Convenios> with Envio {
  static const _ruta = '/familia/convenios';

  @override
  Widget build(BuildContext context) {
    final tema = ref.watch(temaProvider);
    final api = ref.read(clienteProvider);
    return Consulta(
      _ruta,
      silencioso: true,
      contenido: (datos) {
        final convenios = lista(mapa(datos)['data']);
        if (convenios.isEmpty) return const SizedBox.shrink();
        return Hoja(
          children: [
            const TituloHoja(icono: Icons.handshake_outlined, titulo: 'Mis convenios'),
            for (final k in convenios) ...[
              Text('${k['numero']} · ${k['estado']}', style: tema.f(16, peso: FontWeight.w600)),
              Text('Pagado ${soles(numero(k['pagado']))} · saldo ${soles(numero(k['saldo']))}', style: tema.f(14, color: tema.c.suave)),
              for (final q in lista(k['cuotas']))
                Text(
                  'Cuota ${q['numero']}: ${fechaCorta('${q['vencimiento']}')} · ${soles(numero(q['monto']))} · ${q['estado']}',
                  style: tema.f(14, color: q['estado'] == 'vencida' ? colorTono(tema, Tono.mal) : tema.c.texto),
                ),
              if (k['estado'] == 'borrador' && k['firmado_at'] == null)
                BotonGrande(
                  titulo: 'Firmar convenio',
                  cargando: enviando,
                  alPulsar: () => ejecutar(() async {
                    await api.pedir('/familia/convenios/${k['id']}/firma', metodo: 'POST', cuerpo: {'acepto': true});
                    ref.invalidate(consultaProvider(_ruta));
                  }),
                ),
              if (k['estado'] == 'vigente' && mapa(datos)['en_linea'] != false)
                if (lista(k['cuotas']).where((q) => q['estado'] != 'pagada').firstOrNull case final q?)
                  BotonGrande(
                    titulo: 'Pagar cuota ${q['numero']} (${soles(numero(q['monto']) - numero(q['pagado']))})',
                    icono: Icons.credit_card,
                    cargando: enviando,
                    alPulsar: () => ejecutar(
                      () async =>
                          abrirEnlace((await api.pedirMapa('/familia/convenios/${k['id']}/cuotas/${q['numero']}/pago', metodo: 'POST'))['url'] as String),
                    ),
                  ),
            ],
            if (error != null) MensajeError(error),
          ],
        );
      },
    );
  }
}

/// EDUN-181 · La familia compra (opcional) desde la app: paga en línea o con la pensión y recoge en secretaría.
class Tienda extends ConsumerStatefulWidget {
  const Tienda({super.key});

  @override
  ConsumerState<Tienda> createState() => _TiendaState();
}

class _TiendaState extends ConsumerState<Tienda> with Envio {
  static const _ruta = '/tienda/familia';
  final _carrito = <int, int>{};
  var _abierta = false;
  String? _mensaje;

  @override
  Widget build(BuildContext context) {
    final tema = ref.watch(temaProvider);
    final c = tema.c;
    final hijo = ref.watch(hijoProvider);
    return Consulta(
      _ruta,
      silencioso: true,
      contenido: (datos) {
        final productos = lista(mapa(datos)['productos']);
        final enLinea = mapa(datos)['en_linea'] != false;
        if (productos.isEmpty) return const SizedBox.shrink();
        final total = totalCarrito({for (final p in productos) entero(p['id'])!: numero(p['precio'])}, _carrito);
        Future<void> comprar(String forma) => ejecutar(() async {
          if (hijo == null) return;
          final api = ref.read(clienteProvider);
          final items = [
            for (final e in _carrito.entries)
              if (e.value > 0) {'producto_id': e.key, 'cantidad': e.value},
          ];
          final r = await api.pedirMapa('/tienda/familia/pedidos', metodo: 'POST', cuerpo: {'alumno_id': hijo.id, 'forma_pago': forma, 'items': items});
          setState(() {
            _carrito.clear();
            _abierta = false;
            _mensaje = forma == 'inmediato'
                ? 'Pedido ${r['numero']}: completa el pago; lo recoges en secretaría.'
                : 'Pedido ${r['numero']}: el cargo aparece en Pagos. Lo recoges en secretaría.';
          });
          if (forma == 'inmediato') await abrirEnlace((await api.pedirMapa('/tienda/familia/pedidos/${r['id']}/pago', metodo: 'POST'))['url'] as String);
          ref.invalidate(consultaProvider(_ruta));
        });
        return Hoja(
          children: [
            const TituloHoja(icono: Icons.storefront_outlined, titulo: 'Tienda del colegio'),
            Text('Comprar aquí es opcional.', style: tema.f(14, color: c.suave)),
            if (!_abierta)
              BotonBorde(titulo: 'Ver productos', alPulsar: () => setState(() => _abierta = true))
            else ...[
              for (final p in productos) _producto(tema, p),
              Text('Total ${soles(total)}', style: tema.f(16, peso: FontWeight.w700)),
              if (enLinea) BotonGrande(titulo: 'Pagar ahora (Yape o tarjeta)', cargando: enviando, alPulsar: total > 0 ? () => comprar('inmediato') : null),
              BotonBorde(titulo: 'Con la pensión (cargo aparte)', alPulsar: total > 0 && !enviando ? () => comprar('con_pension') : null),
            ],
            if (_mensaje != null) Text(_mensaje!, style: tema.f(14, color: c.suave)),
            if (error != null) MensajeError(error),
          ],
        );
      },
    );
  }

  Widget _producto(TemaApp tema, Json p) {
    final id = entero(p['id'])!;
    final hay = entero(p['categoria'] == 'pack' ? p['disponible'] : p['stock']) ?? 0;
    final n = _carrito[id] ?? 0;
    return Row(
      children: [
        Expanded(child: Text('${p['nombre']} · ${soles(numero(p['precio']))}${hay > 0 ? '' : ' (agotado)'}', style: tema.f(15))),
        IconButton(
          tooltip: 'Quitar ${p['nombre']}',
          onPressed: n > 0 ? () => setState(() => _carrito[id] = n - 1) : null,
          icon: Icon(Icons.remove_circle_outline, color: tema.c.acento),
        ),
        SizedBox(
          width: 24,
          child: Text(
            '$n',
            textAlign: TextAlign.center,
            style: tema.f(16, peso: FontWeight.w700),
          ),
        ),
        IconButton(
          tooltip: 'Agregar ${p['nombre']}',
          onPressed: n < hay ? () => setState(() => _carrito[id] = n + 1) : null,
          icon: Icon(Icons.add_circle_outline, color: tema.c.acento),
        ),
      ],
    );
  }
}
