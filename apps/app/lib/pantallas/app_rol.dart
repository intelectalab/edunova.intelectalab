import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../logica/navegacion.dart';
import '../nucleo/cola.dart';
import '../nucleo/familia.dart';
import '../nucleo/sesion.dart';
import '../tema/paleta.dart';
import '../widgets/comunes.dart';
import 'alumno.dart';
import 'docente.dart';
import 'familia/academico.dart';
import 'familia/avisos.dart';
import 'familia/inicio.dart';
import 'familia/pagos.dart';
import 'operacion.dart';
import 'perfil.dart';

// Navegación según el rol: pestañas inferiores por grupo. Quien tiene varios roles elige el modo en Perfil.
// Las pantallas de cada pestaña llegan por etapas (F2 familia, F3 alumno y docente, F5 operación, F6 oficina).

const _iconos = <Pestana, (IconData, IconData)>{
  Pestana.inicio: (Icons.dashboard, Icons.dashboard_outlined),
  Pestana.pagos: (Icons.account_balance_wallet, Icons.account_balance_wallet_outlined),
  Pestana.academico: (Icons.menu_book, Icons.menu_book_outlined),
  Pestana.avisos: (Icons.campaign, Icons.campaign_outlined),
  Pestana.perfil: (Icons.account_circle, Icons.account_circle_outlined),
  Pestana.aula: (Icons.school, Icons.school_outlined),
  Pestana.notas: (Icons.article, Icons.article_outlined),
  Pestana.asistencia: (Icons.check_box, Icons.check_box_outlined),
  Pestana.revisar: (Icons.description, Icons.description_outlined),
  Pestana.conducta: (Icons.workspace_premium, Icons.workspace_premium_outlined),
};

class AppRol extends ConsumerWidget {
  const AppRol({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // La cola sin conexión sigue la red y envía lo pendiente mientras hay sesión.
    ref.listen(colaProvider, (_, _) {});
    final grupo = ref.watch(grupoProvider);
    final modulos = ref.watch(sesionProvider.select((s) => s.colegio?.modulos));
    if (grupo == null) return const Scaffold(body: Center(child: CircularProgressIndicator()));
    // Al cambiar de modo se vuelve a la primera pestaña.
    return _Pestanas(key: ValueKey(grupo), grupo: grupo, pestanas: pestanasDe(grupo, modulos));
  }
}

class _Pestanas extends ConsumerStatefulWidget {
  const _Pestanas({super.key, required this.grupo, required this.pestanas});

  final Grupo grupo;
  final List<Pestana> pestanas;

  @override
  ConsumerState<_Pestanas> createState() => _PestanasState();
}

class _PestanasState extends ConsumerState<_Pestanas> {
  /// Cada pestaña se arma la primera vez que se abre (y luego conserva su estado).
  final _abiertas = <Pestana>{};

  Widget _pantalla(Pestana p) => switch ((widget.grupo, p)) {
    (_, Pestana.perfil) => const PerfilPantalla(),
    (Grupo.familia, Pestana.inicio) => const InicioFamilia(),
    (Grupo.familia, Pestana.pagos) => const PagosFamilia(),
    (Grupo.familia, Pestana.academico) => const AcademicoFamilia(),
    (Grupo.familia, Pestana.avisos) => const AvisosFamilia(),
    (Grupo.alumno, Pestana.inicio) => const InicioAlumno(),
    (Grupo.alumno, Pestana.aula) => const AulaAlumno(),
    (Grupo.alumno, Pestana.notas) => const NotasAlumno(),
    (Grupo.alumno, Pestana.avisos) => const AvisosAlumno(),
    (Grupo.docente, Pestana.inicio) => const InicioDocente(),
    (Grupo.docente, Pestana.asistencia) => const AsistenciaDocente(),
    (Grupo.docente, Pestana.revisar) => const RevisarDocente(),
    (Grupo.docente, Pestana.conducta) => const ConductaDocente(),
    (Grupo.operacion, Pestana.inicio) => const InicioOperacion(),
    (_, Pestana.inicio) => InicioProvisional(grupo: widget.grupo),
    _ => Proximamente(pestana: p),
  };

  @override
  Widget build(BuildContext context) {
    final c = ref.watch(temaProvider).c;
    final pestanas = widget.pestanas;
    final actual = ref.watch(pestanaProvider);
    final indice = pestanas.contains(actual) ? pestanas.indexOf(actual) : 0;
    _abiertas.add(pestanas[indice]);
    return Scaffold(
      backgroundColor: c.fondo,
      body: IndexedStack(index: indice, children: [for (final p in pestanas) _abiertas.contains(p) ? _pantalla(p) : const SizedBox.shrink()]),
      // Las etiquetas de las pestañas no crecen con la letra grande: no caben y se cortan.
      bottomNavigationBar: MediaQuery.withNoTextScaling(
        child: NavigationBar(
          selectedIndex: indice,
          backgroundColor: c.tarjeta,
          indicatorColor: c.suaveAcento,
          onDestinationSelected: (i) => ref.read(pestanaProvider.notifier).abrir(pestanas[i]),
          destinations: [
            for (final p in pestanas)
              NavigationDestination(
                icon: Icon(_iconos[p]!.$2, color: c.suave),
                selectedIcon: Icon(_iconos[p]!.$1, color: c.acento),
                label: p.titulo,
              ),
          ],
        ),
      ),
    );
  }
}

/// Inicio mientras llegan las pantallas de cada rol: saludo y mensaje del colegio, y el anuncio.
class InicioProvisional extends ConsumerWidget {
  const InicioProvisional({super.key, required this.grupo});

  final Grupo grupo;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tema = ref.watch(temaProvider);
    final sesion = ref.watch(sesionProvider).sesion!;
    final bienvenida = ref.watch(vistaProvider).value?.bienvenida;
    return Pantalla(
      cabecera: const Cabecera(),
      alRecargar: ref.read(sesionProvider.notifier).refrescar,
      children: [
        Hoja(
          children: [
            Text('Hola, ${sesion.usuario.nombres}', style: tema.f(22, peso: FontWeight.w700)),
            if (bienvenida != null && bienvenida.isNotEmpty) Text(bienvenida, style: tema.f(16).copyWith(height: 1.4)),
          ],
        ),
        const BannerAnuncio(),
        Hoja(
          children: [
            TituloHoja(icono: Icons.construction_outlined, titulo: 'App nueva · ${grupo.nombre}'),
            const Vacio(
              'Esta es la versión nueva de la app, todavía en preparación. Ya puedes ingresar y ajustar tu perfil; '
              'las demás secciones llegan en las próximas versiones. Mientras tanto, sigue usando la app Edunova actual.',
            ),
          ],
        ),
      ],
    );
  }
}

class Proximamente extends StatelessWidget {
  const Proximamente({super.key, required this.pestana});

  final Pestana pestana;

  @override
  Widget build(BuildContext context) => Pantalla(
    cabecera: Cabecera(titulo: pestana.titulo),
    children: [
      Hoja(
        children: [
          TituloHoja(icono: _iconos[pestana]!.$2, titulo: pestana.titulo),
          const Vacio('Esta sección llega en una próxima versión de la app nueva. Mientras tanto, úsala en la app Edunova actual.'),
        ],
      ),
    ],
  );
}
