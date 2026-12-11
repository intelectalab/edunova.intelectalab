import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'config.dart';
import 'nucleo/sesion.dart';
import 'pantallas/acceso.dart';
import 'pantallas/app_rol.dart';
import 'tema/paleta.dart';
import 'tema/tema.dart';

// App de Edunova en Flutter: una sola app para todos los colegios, con el logo y el color del colegio activo.

void main() => runApp(const ProviderScope(child: EdunovaApp()));

class EdunovaApp extends ConsumerStatefulWidget {
  const EdunovaApp({super.key});

  @override
  ConsumerState<EdunovaApp> createState() => _EdunovaAppState();
}

class _EdunovaAppState extends ConsumerState<EdunovaApp> {
  AppLifecycleListener? _ciclo;

  @override
  void initState() {
    super.initState();
    // Lo que el colegio cambie en la web (color, logo, módulos, roles, vista de la app) llega al volver al frente.
    _ciclo = AppLifecycleListener(onResume: () => ref.read(sesionProvider.notifier).refrescar());
  }

  @override
  void dispose() {
    _ciclo?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final tema = ref.watch(temaProvider);
    final c = tema.c;
    final fase = ref.watch(sesionProvider.select((s) => s.fase));
    return MaterialApp(
      title: 'Edunova',
      debugShowCheckedModeBanner: false,
      theme: temaEdunova(
        acento: c.acento,
        sobreAcento: c.sobreAcento,
        fondo: c.fondo,
        tarjeta: c.tarjeta,
        texto: c.texto,
        borde: c.borde,
        oscuro: tema.acc.contraste,
      ),
      // Letra grande: se suma a la que la persona ya eligió en el teléfono.
      builder: (context, hijo) {
        final mq = MediaQuery.of(context);
        return AnnotatedRegion<SystemUiOverlayStyle>(
          // Íconos de la barra de estado claros sobre el fondo negro del alto contraste.
          value: tema.acc.contraste ? SystemUiOverlayStyle.light : SystemUiOverlayStyle.dark,
          child: MediaQuery(
            data: mq.copyWith(textScaler: TextScaler.linear(mq.textScaler.scale(100) / 100 * tema.acc.escala)),
            child: hijo!,
          ),
        );
      },
      home: !apiSegura(apiUrl, versionFinal: kReleaseMode)
          ? const AvisoSesion(
              titulo: 'Versión sin servidor seguro',
              texto: 'Esta versión de la app no tiene configurada una dirección https. Instala la versión oficial.',
            )
          : switch (fase) {
              Fase.cargando => const Scaffold(body: Center(child: CircularProgressIndicator())),
              Fase.ingreso => const Ingreso(),
              Fase.dosPasos => const DosPasos(),
              Fase.configurarDosPasos => const AvisoSesion(
                titulo: 'Activa la verificación en dos pasos',
                texto: 'Tu rol la exige. Actívala primero en la web del colegio (Mi perfil y seguridad) y luego vuelve a ingresar aquí.',
              ),
              Fase.sinColegio => const AvisoSesion(
                titulo: 'Sin colegio asignado',
                texto: 'Tu cuenta aún no está vinculada a un colegio. Comunícate con el colegio.',
              ),
              Fase.elegirColegio => const ElegirColegio(),
              Fase.inicio => const AppRol(),
            },
    );
  }
}
