import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../logica/familia.dart';
import '../logica/navegacion.dart';
import 'sesion.dart';

// Estado de la familia: el resumen del inicio, el hijo elegido (se recuerda en el teléfono, con la misma
// clave que la app de React Native) y las consultas de cada tarjeta, que se vuelven a pedir al refrescar.

const claveHijo = 'edunova.familia.hijo';

/// Resumen de la familia (GET /app/familia): al entrar, al cambiar de colegio y al refrescar.
final familiaProvider = FutureProvider<ResumenFamilia>((ref) async {
  ref.watch(sesionProvider.select((s) => s.colegio?.id));
  ref.watch(sesionProvider.select((s) => s.refresco));
  return ResumenFamilia.desde(await ref.read(clienteProvider).pedirMapa('/app/familia'));
});

/// Hijo guardado en el teléfono (null si nunca eligió).
final hijoGuardadoProvider = NotifierProvider<HijoGuardadoNotifier, int?>(HijoGuardadoNotifier.new);

class HijoGuardadoNotifier extends Notifier<int?> {
  var _elegido = false;

  @override
  int? build() {
    unawaited(
      ref.read(dispositivoProvider).leerPreferencia(claveHijo).then((v) {
        if (!_elegido && v != null) state = int.tryParse(v);
      }),
    );
    return null;
  }

  void elegir(int id) {
    _elegido = true;
    state = id;
    unawaited(ref.read(dispositivoProvider).guardarPreferencia(claveHijo, '$id'));
  }
}

/// El hijo que se está viendo: el guardado si sigue en la lista, si no el primero.
final hijoProvider = Provider<Hijo?>((ref) {
  final resumen = ref.watch(familiaProvider).value;
  if (resumen == null) return null;
  return hijoElegido(resumen.hijos, ref.watch(hijoGuardadoProvider), (h) => h.id);
});

/// Respuesta de una ruta de la API para una tarjeta (estado de cuenta, comunicados, trámites…).
/// Se vuelve a pedir al refrescar; tras una acción se pide de nuevo con `ref.invalidate(consultaProvider(ruta))`.
final consultaProvider = FutureProvider.autoDispose.family<Object?, String>((ref, ruta) async {
  ref.watch(sesionProvider.select((s) => s.refresco));
  return ref.read(clienteProvider).pedir(ruta);
});

// ── Pestaña abierta: el inicio lleva a Pagos, Académico (en una sección) o Avisos.

final pestanaProvider = NotifierProvider<PestanaNotifier, Pestana>(PestanaNotifier.new);

class PestanaNotifier extends Notifier<Pestana> {
  @override
  Pestana build() {
    ref.watch(grupoProvider);
    return Pestana.inicio;
  }

  void abrir(Pestana p) => state = p;
}

enum SeccionAcademico { notas, asistencia, tareas, horario }

final seccionAcademicoProvider = NotifierProvider<SeccionNotifier, SeccionAcademico>(SeccionNotifier.new);

class SeccionNotifier extends Notifier<SeccionAcademico> {
  @override
  SeccionAcademico build() => SeccionAcademico.notas;

  void elegir(SeccionAcademico s) => state = s;
}

// ── Alumno y docente: el inicio abre un curso del aula o la asistencia de una sección.

/// Valor que una pantalla pide a otra (se limpia al usarlo).
class Pedido extends Notifier<int?> {
  @override
  int? build() => null;

  void fijar(int? v) => state = v;
}

/// Curso del aula que se abre desde el inicio del alumno (tarea o cuestionario pendiente).
final cursoAulaProvider = NotifierProvider<Pedido, int?>(Pedido.new);

/// Sección cuya asistencia se toma desde el inicio del docente.
final seccionAsistenciaProvider = NotifierProvider<Pedido, int?>(Pedido.new);
