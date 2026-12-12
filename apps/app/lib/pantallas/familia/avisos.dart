import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../logica/familia.dart';
import '../../logica/json.dart';
import '../../logica/oficina.dart' show plural;
import '../../logica/navegacion.dart' show Grupo, Tono, usaMensajes;
import '../../nucleo/familia.dart';
import '../../nucleo/sesion.dart';
import '../../tema/paleta.dart';
import '../../widgets/comunes.dart';
import '../mensajes.dart' show AccesoMensajes;
import 'piezas.dart';

// Avisos de la familia: comunicados del hijo con lectura y confirmación (EDUN-62) y la agenda del
// colegio (EDUN-64), con el acceso a los mensajes con el colegio (S38).

class AvisosFamilia extends ConsumerWidget {
  const AvisosFamilia({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final hijo = ref.watch(hijoProvider);
    return Pantalla(
      cabecera: const CabeceraFamilia(titulo: 'Avisos'),
      alRecargar: ref.read(sesionProvider.notifier).refrescar,
      children: [
        if (usaMensajes(Grupo.familia, ref.watch(sesionProvider).colegio?.modulos)) const AccesoMensajes(),
        const SelectorHijo(compacto: true),
        const _SinLeerDeOtros(),
        Comunicados(alumnoId: hijo?.id),
        const Agenda(),
      ],
    );
  }
}

/// La campana cuenta los comunicados sin leer de todos los hijos; aquí se ven los del hijo elegido. Si otro hijo
/// tiene sin leer, se dice y se puede pasar a él con un toque.
class _SinLeerDeOtros extends ConsumerWidget {
  const _SinLeerDeOtros();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tema = ref.watch(temaProvider);
    final hijo = ref.watch(hijoProvider);
    final otros = [
      for (final h in ref.watch(familiaProvider).value?.hijos ?? const <Hijo>[])
        if (h.id != hijo?.id && h.comunicadosSinLeer > 0) h,
    ];
    if (otros.isEmpty) return const SizedBox.shrink();
    return Hoja(
      children: [
        for (final h in otros)
          InkWell(
            onTap: () => ref.read(hijoGuardadoProvider.notifier).elegir(h.id),
            child: Row(
              spacing: 10,
              children: [
                Icon(Icons.mark_email_unread_outlined, color: tema.c.acento),
                Expanded(
                  child: Text(
                    '${h.nombres.split(' ').first}: ${plural(h.comunicadosSinLeer, 'comunicado sin leer', 'comunicados sin leer')}',
                    style: tema.f(15, peso: FontWeight.w600),
                  ),
                ),
                Text(
                  'Ver',
                  style: tema.f(15, peso: FontWeight.w700, color: tema.c.acento),
                ),
              ],
            ),
          ),
      ],
    );
  }
}

class Comunicados extends ConsumerStatefulWidget {
  const Comunicados({super.key, this.alumnoId, this.vacio = 'No hay comunicados para este hijo.'});

  final int? alumnoId;
  final String vacio;

  @override
  ConsumerState<Comunicados> createState() => _ComunicadosState();
}

class _ComunicadosState extends ConsumerState<Comunicados> with Envio {
  static const _ruta = '/familia/comunicados';
  int? _abierto;

  /// Marca leído (al abrirlo) o confirma la lectura; la respuesta trae la lista al día.
  Future<void> _marcar(Comunicado k, {required bool confirmar}) => ejecutar(() async {
    await ref.read(clienteProvider).pedir('$_ruta/${k.id}', metodo: 'POST', cuerpo: {'confirmar': confirmar});
    ref
      ..invalidate(consultaProvider(_ruta))
      ..invalidate(familiaProvider);
  });

  @override
  Widget build(BuildContext context) {
    final tema = ref.watch(temaProvider);
    final c = tema.c;
    return Consulta(
      _ruta,
      contenido: (datos) {
        final todos = lista(mapa(datos)['data']).map(Comunicado.desde);
        final comunicados = todos.where((k) => widget.alumnoId == null || k.alumnoId == widget.alumnoId).toList();
        final sinLeer = comunicados.where((k) => k.leidoAt == null).length;
        return Hoja(
          children: [
            TituloHoja(icono: Icons.campaign_outlined, titulo: 'Comunicados', derecha: sinLeer > 0 ? Insignia('$sinLeer sin leer', Tono.mal) : null),
            if (comunicados.isEmpty) Vacio(widget.vacio),
            for (final k in comunicados.take(8))
              Semantics(
                button: true,
                expanded: _abierto == k.id,
                child: InkWell(
                  onTap: () {
                    setState(() => _abierto = _abierto == k.id ? null : k.id);
                    if (k.leidoAt == null) _marcar(k, confirmar: false);
                  },
                  child: Fila(
                    children: [
                      Row(
                        spacing: 8,
                        children: [
                          if (k.leidoAt == null)
                            Container(
                              width: 8,
                              height: 8,
                              decoration: BoxDecoration(shape: BoxShape.circle, color: c.acento),
                            ),
                          Expanded(
                            child: Text(k.titulo, style: tema.f(16, peso: k.leidoAt == null ? FontWeight.w700 : FontWeight.w500)),
                          ),
                          Icon(_abierto == k.id ? Icons.expand_less : Icons.expand_more, color: c.suave),
                        ],
                      ),
                      Text('${k.alumno ?? ''} · ${fechaHora(k.enviadoAt)}', style: tema.f(13, color: c.suave)),
                      if (_abierto == k.id) ...[
                        Padding(
                          padding: const EdgeInsets.symmetric(vertical: 6),
                          child: Text(k.contenido, style: tema.f(15).copyWith(height: 1.45)),
                        ),
                        if (k.requiereConfirmacion)
                          k.confirmadoAt != null
                              ? Text(
                                  'Confirmado ✓',
                                  style: tema.f(15, peso: FontWeight.w600, color: colorTono(tema, Tono.bien)),
                                )
                              : BotonGrande(titulo: 'Confirmar lectura', icono: Icons.check, cargando: enviando, alPulsar: () => _marcar(k, confirmar: true)),
                      ],
                    ],
                  ),
                ),
              ),
            if (error != null) MensajeError(error),
          ],
        );
      },
      alFallar: (m) => Hoja(children: [MensajeError(m)]),
    );
  }
}

/// EDUN-64 · Próximos eventos del colegio para los hijos.
class Agenda extends ConsumerWidget {
  const Agenda({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tema = ref.watch(temaProvider);
    return Consulta(
      '/agenda?familia=1',
      silencioso: true,
      contenido: (datos) {
        final ayer = DateTime.now().subtract(const Duration(days: 1));
        final eventos = lista(mapa(datos)['data']).where((e) => leerFecha('${e['inicio']}').isAfter(ayer)).take(6).toList();
        if (eventos.isEmpty) return const SizedBox.shrink();
        return Hoja(
          children: [
            const TituloHoja(icono: Icons.event_outlined, titulo: 'Agenda'),
            for (final e in eventos)
              Fila(
                children: [
                  Text('${e['titulo']}', style: tema.f(15, peso: FontWeight.w600)),
                  Text(fechaHora('${e['inicio']}'), style: tema.f(14, color: tema.c.suave)),
                  if (e['descripcion'] != null) Text('${e['descripcion']}', style: tema.f(14, color: tema.c.suave)),
                ],
              ),
          ],
        );
      },
    );
  }
}
