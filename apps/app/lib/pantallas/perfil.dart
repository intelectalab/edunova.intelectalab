import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../logica/json.dart';
import '../logica/navegacion.dart';
import '../nucleo/sesion.dart';
import '../tema/paleta.dart';
import '../widgets/comunes.dart';

/// Perfil (todas las personas): modo de la app si tiene varios roles, tamaño de letra y alto contraste,
/// avisos por tipo, entrar con huella o rostro, cambiar de colegio y cerrar sesión.
class PerfilPantalla extends ConsumerWidget {
  const PerfilPantalla({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tema = ref.watch(temaProvider);
    final c = tema.c;
    final estado = ref.watch(sesionProvider);
    final sesion = estado.sesion!;
    final colegio = estado.colegio!;
    final grupo = ref.watch(grupoProvider);
    final grupos = gruposDe(colegio.roles);
    final acc = tema.acc;
    final u = sesion.usuario;

    Widget fila(String texto, Widget control) => Row(
      children: [
        Expanded(child: Text(texto, style: tema.f(16))),
        control,
      ],
    );

    return Pantalla(
      cabecera: const Cabecera(titulo: 'Mi perfil'),
      children: [
        Hoja(
          children: [
            Row(
              spacing: 14,
              children: [
                CircleAvatar(
                  radius: 28,
                  backgroundColor: c.acento,
                  child: Icon(Icons.person, size: 28, color: c.sobreAcento),
                ),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(u.nombreCompleto, style: tema.f(18, peso: FontWeight.w700)),
                      // Un espacio invisible tras la @: si el correo no cabe, se parte ahí y no a mitad del dominio.
                      if (u.email != null) Text(u.email!.replaceFirst('@', '@\u200B'), style: tema.f(14, color: c.suave)),
                      Text(colegio.nombre, style: tema.f(14, color: c.suave)),
                    ],
                  ),
                ),
              ],
            ),
          ],
        ),
        if (grupos.length > 1 && grupo != null)
          Hoja(
            children: [
              const TituloHoja(icono: Icons.swap_horiz, titulo: 'Usar la app como'),
              Segmentos<Grupo>(opciones: [for (final g in grupos) (g, g.nombre)], valor: grupo, alCambiar: ref.read(grupoGuardadoProvider.notifier).elegir),
            ],
          ),
        Hoja(
          children: [
            const TituloHoja(icono: Icons.text_fields, titulo: 'Lectura'),
            Text('Tamaño de letra', style: tema.f(14, color: c.suave)),
            Segmentos<double>(
              opciones: const [(1.0, 'Normal'), (1.25, 'Grande'), (1.5, 'Muy grande')],
              valor: acc.escala,
              alCambiar: (v) => ref.read(accesibilidadProvider.notifier).cambiar(acc.copiar(escala: v)),
            ),
            fila(
              'Alto contraste',
              Switch(
                value: acc.contraste,
                onChanged: (v) => ref.read(accesibilidadProvider.notifier).cambiar(acc.copiar(contraste: v)),
              ),
            ),
          ],
        ),
        const Hoja(
          children: [
            TituloHoja(icono: Icons.notifications_outlined, titulo: 'Notificaciones'),
            _Preferencias(),
          ],
        ),
        Hoja(
          children: [
            const TituloHoja(icono: Icons.lock_outline, titulo: 'Seguridad'),
            if (estado.biometriaDisponible)
              fila('Entrar con huella o rostro', Switch(value: estado.biometriaActiva, onChanged: (v) => ref.read(sesionProvider.notifier).cambiarBiometria(v)))
            else
              Text('Este teléfono no tiene huella ni reconocimiento facial configurado.', style: tema.f(14, color: c.suave)),
          ],
        ),
        if (sesion.colegios.length > 1)
          Material(
            color: c.tarjeta,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(18),
              side: BorderSide(color: c.borde),
            ),
            child: ListTile(
              leading: Icon(Icons.school_outlined, color: c.acento),
              title: Text('Cambiar de colegio', style: tema.f(16, peso: FontWeight.w600)),
              trailing: Icon(Icons.chevron_right, color: c.suave),
              onTap: ref.read(sesionProvider.notifier).cambiarColegio,
            ),
          ),
        // Acción que no se deshace sola, pero sin gritar: borde rojo.
        BotonBorde(
          titulo: 'Cerrar sesión',
          icono: Icons.logout,
          color: colorTono(ref.watch(temaProvider), Tono.mal),
          alPulsar: ref.read(sesionProvider.notifier).salir,
        ),
      ],
    );
  }
}

/// Avisos push por tipo (comunicados, pagos, notas…), guardados en la cuenta.
class _Preferencias extends ConsumerStatefulWidget {
  const _Preferencias();

  @override
  ConsumerState<_Preferencias> createState() => _PreferenciasState();
}

class _PreferenciasState extends ConsumerState<_Preferencias> with Envio {
  List<Json>? _lista;

  @override
  void initState() {
    super.initState();
    ref
        .read(clienteProvider)
        .pedirMapa('/auth/notificaciones/preferencias')
        .then((r) => lista(r['data']), onError: (Object _) => <Json>[])
        .then((l) => mounted ? setState(() => _lista = l) : null);
  }

  Future<void> _cambiar(String tipo, bool push) => ejecutar(() async {
    final r = await ref
        .read(clienteProvider)
        .pedirMapa(
          '/auth/notificaciones/preferencias',
          metodo: 'PUT',
          cuerpo: {
            'preferencias': {tipo: push},
          },
        );
    if (mounted) setState(() => _lista = lista(r['data']));
  });

  @override
  Widget build(BuildContext context) {
    final tema = ref.watch(temaProvider);
    final l = _lista;
    if (l == null) return Text('Cargando…', style: tema.f(15, color: tema.c.suave));
    if (l.isEmpty) return const Vacio('No se pudieron leer tus preferencias de avisos.');
    final tipos = tiposDeAviso(gruposDe(ref.watch(sesionProvider).colegio?.roles ?? const []));
    return Column(
      children: [
        for (final p in l.where((p) => tipos == null || tipos.contains(p['tipo'])))
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: Text(p['nombre'] as String? ?? '', style: tema.f(16)),
            value: p['push'] == true,
            onChanged: enviando ? null : (v) => _cambiar(p['tipo'] as String, v),
          ),
        MensajeError(error),
      ],
    );
  }
}

/// Avisos que le llegan a cada quien: la familia y el alumno, todos; el docente, comunicados, tareas y soporte; el
/// personal de operación y de oficina, comunicados y soporte. null = todos.
Set<String>? tiposDeAviso(List<Grupo> grupos) {
  if (grupos.contains(Grupo.familia) || grupos.contains(Grupo.alumno)) return null;
  return {'comunicados', 'soporte', if (grupos.contains(Grupo.docente)) 'tareas'};
}
