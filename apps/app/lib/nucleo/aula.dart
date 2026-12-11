import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../logica/aula.dart';
import '../logica/familia.dart';
import 'sesion.dart';

// Resúmenes del inicio del alumno y del docente: al entrar, al cambiar de colegio y al refrescar.

final alumnoProvider = FutureProvider<ResumenAlumno>((ref) async {
  ref.watch(sesionProvider.select((s) => s.colegio?.id));
  ref.watch(sesionProvider.select((s) => s.refresco));
  return ResumenAlumno.desde(await ref.read(clienteProvider).pedirMapa('/app/alumno'));
});

/// Horario propio (alumno o docente); null si el colegio aún no lo publica.
final miHorarioProvider = FutureProvider<Horario?>((ref) async {
  ref.watch(sesionProvider.select((s) => s.colegio?.id));
  ref.watch(sesionProvider.select((s) => s.refresco));
  final h = (await ref.read(clienteProvider).pedirMapa('/mi/horario'))['horario'];
  return h is Map ? Horario.desde(h.cast<String, dynamic>()) : null;
});

final docenteProvider = FutureProvider<ResumenDocente>((ref) async {
  ref.watch(sesionProvider.select((s) => s.colegio?.id));
  ref.watch(sesionProvider.select((s) => s.refresco));
  return ResumenDocente.desde(await ref.read(clienteProvider).pedirMapa('/app/docente'));
});
