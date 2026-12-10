// Navegación según el rol: cada grupo de roles tiene sus propias pestañas.
// Portado de la app de React Native (navegacionLogica.ts) con las mismas reglas y pruebas.

enum Grupo {
  familia('Familia'),
  alumno('Alumno'),
  docente('Docente'),
  operacion('Operación'),
  oficina('Oficina');

  const Grupo(this.nombre);
  final String nombre;

  static Grupo? deNombre(String? clave) => Grupo.values.where((g) => g.name == clave).firstOrNull;
}

enum Pestana {
  inicio('Inicio'),
  pagos('Pagos'),
  academico('Académico'),
  avisos('Avisos'),
  perfil('Perfil'),
  aula('Aula'),
  notas('Notas'),
  asistencia('Asistencia'),
  revisar('Revisar'),
  conducta('Conducta');

  const Pestana(this.titulo);
  final String titulo;
}

const _docente = ['docente', 'tutor', 'coordinador'];
const _operacion = ['auxiliar', 'porteria', 'conductor', 'movilidad', 'enfermeria', 'comedor', 'nutricionista'];

/// Grupos que puede usar quien tiene estos roles, en orden de preferencia.
List<Grupo> gruposDe(List<String> roles) {
  final g = <Grupo>[
    if (roles.contains('apoderado')) Grupo.familia,
    if (roles.contains('alumno')) Grupo.alumno,
    if (roles.any(_docente.contains)) Grupo.docente,
    if (roles.any(_operacion.contains)) Grupo.operacion,
    if (roles.any((r) => !['apoderado', 'alumno', ..._docente, ..._operacion].contains(r))) Grupo.oficina,
  ];
  return g.isEmpty ? [Grupo.oficina] : g;
}

/// El grupo guardado en el teléfono si todavía le corresponde; si no, el primero.
Grupo grupoInicial(List<String> roles, String? guardado) {
  final grupos = gruposDe(roles);
  return grupos.where((g) => g.name == guardado).firstOrNull ?? grupos.first;
}

/// Sin la lista de módulos (sesión antigua) se asume que el colegio los tiene todos.
bool con(List<String>? modulos, List<String> codigos) => modulos == null || codigos.any(modulos.contains);

/// Pestañas del grupo según los módulos encendidos del colegio.
List<Pestana> pestanasDe(Grupo grupo, List<String>? modulos) => switch (grupo) {
  Grupo.familia =>
    con(modulos, ['PAG', 'TIE'])
        ? [Pestana.inicio, Pestana.pagos, Pestana.academico, Pestana.avisos, Pestana.perfil]
        : [Pestana.inicio, Pestana.academico, Pestana.avisos, Pestana.perfil],
  Grupo.alumno => [
    Pestana.inicio,
    if (con(modulos, ['AUL'])) Pestana.aula,
    Pestana.notas,
    Pestana.avisos,
    Pestana.perfil,
  ],
  Grupo.docente => [
    Pestana.inicio,
    if (con(modulos, ['CAL'])) Pestana.asistencia,
    if (con(modulos, ['AUL'])) Pestana.revisar,
    if (con(modulos, ['CAL'])) Pestana.conducta,
    Pestana.perfil,
  ],
  _ => [Pestana.inicio, Pestana.perfil],
};

// Pestañas que puede abrir cada aviso, en orden de preferencia (la primera que tenga el grupo).
const _avisoAPestana = <String, List<Pestana>>{
  'pagos': [Pestana.pagos],
  'convenios': [Pestana.pagos],
  'tienda': [Pestana.pagos],
  'notas': [Pestana.notas, Pestana.academico],
  'aula': [Pestana.aula, Pestana.revisar, Pestana.academico],
  'agenda': [Pestana.avisos],
  'comunicados': [Pestana.avisos],
  'citas': [Pestana.avisos],
  'notificaciones': [Pestana.avisos],
  'preferencias': [Pestana.perfil],
};

/// Pestaña que abre un aviso push según su `pantalla`; lo desconocido abre el inicio.
Pestana pestanaDeAviso(String? pantalla, List<Pestana> pestanas) =>
    (_avisoAPestana[pantalla] ?? const <Pestana>[]).where(pestanas.contains).firstOrNull ?? Pestana.inicio;

enum ClaveServicio {
  movilidad('Movilidad', 'MOV'),
  comedor('Menú del comedor', 'COD'),
  recojo('Recojo y salidas', 'POR'),
  autorizaciones('Autorizaciones', 'DOC'),
  tramites('Trámites', 'DOC'),
  salud('Ficha de salud', 'SAL'),
  biblioteca('Biblioteca', 'BIB');

  const ClaveServicio(this.titulo, this.modulo);
  final String titulo;
  final String modulo;
}

/// Servicios del colegio que se muestran a la familia: módulos encendidos y no ocultados en «Vista de la app».
List<ClaveServicio> serviciosFamilia(List<String>? modulos, [List<String> ocultos = const []]) =>
    ClaveServicio.values.where((s) => (modulos == null || modulos.contains(s.modulo)) && !ocultos.contains(s.name)).toList();

/// Quién usa los mensajes en la app (necesita el módulo de comunicación).
bool usaMensajes(Grupo grupo, List<String>? modulos) => (grupo == Grupo.familia || grupo == Grupo.docente) && con(modulos, ['COM']);

/// Adónde lleva un aviso push: una conversación, la bandeja, un servicio o una pestaña.
sealed class RutaAviso {
  const RutaAviso();
}

final class AConversacion extends RutaAviso {
  const AConversacion(this.id);
  final int id;
  @override
  bool operator ==(Object other) => other is AConversacion && other.id == id;
  @override
  int get hashCode => id.hashCode;
}

final class AMensajes extends RutaAviso {
  const AMensajes();
  @override
  bool operator ==(Object other) => other is AMensajes;
  @override
  int get hashCode => 1;
}

final class AServicio extends RutaAviso {
  const AServicio(this.clave);
  final ClaveServicio clave;
  @override
  bool operator ==(Object other) => other is AServicio && other.clave == clave;
  @override
  int get hashCode => clave.hashCode;
}

final class APestana extends RutaAviso {
  const APestana(this.pestana);
  final Pestana pestana;
  @override
  bool operator ==(Object other) => other is APestana && other.pestana == pestana;
  @override
  int get hashCode => pestana.hashCode;
}

RutaAviso rutaDeAviso(String? pantalla, int? id, Grupo grupo, List<String>? modulos) {
  if (pantalla == 'mensajes' && usaMensajes(grupo, modulos)) return id != null ? AConversacion(id) : const AMensajes();
  if (pantalla == 'movilidad' && grupo == Grupo.familia && con(modulos, ['MOV'])) return const AServicio(ClaveServicio.movilidad);
  return APestana(pestanaDeAviso(pantalla, pestanasDe(grupo, modulos)));
}

// ── Inicio de operación: un botón grande por cada función del rol.

enum ClaveOperacion {
  puerta('Escanear carné', 'Llegada en la puerta con el QR', ['auxiliar', 'porteria'], 'CAL'),
  porteria('Recojo y salidas', 'Quién recoge y salidas anticipadas', ['porteria'], 'POR'),
  recorrido('Iniciar recorrido', 'Ruta, subidas y bajadas', ['conductor', 'movilidad'], 'MOV'),
  asistencia('Tomar asistencia', 'Asistencia de la sección', ['docente', 'tutor', 'auxiliar', 'coordinador'], 'CAL'),
  topico('Atención en tópico', 'Registrar una atención', ['enfermeria'], null),
  comedor('Pase de comedor', 'Marcar a quién se sirvió', ['comedor', 'nutricionista'], 'COD');

  const ClaveOperacion(this.titulo, this.detalle, this.roles, this.modulo);
  final String titulo;
  final String detalle;
  final List<String> roles;
  final String? modulo;
}

/// Funciones del inicio de operación según los roles y los módulos encendidos del colegio.
List<ClaveOperacion> funcionesOperacion(List<String> roles, List<String>? modulos) =>
    ClaveOperacion.values.where((f) => f.roles.any(roles.contains) && (f.modulo == null || con(modulos, [f.modulo!]))).toList();

enum Tono { bien, atencion, mal, neutro }

/// La barra de conexión de operación: siempre visible, con lo que falta enviar.
({String texto, Tono tono}) textoConexion(bool enLinea, int pendientes, bool sincronizando) {
  final falta = pendientes == 1
      ? '1 registro por enviar'
      : pendientes > 1
      ? '$pendientes registros por enviar'
      : 'nada por enviar';
  if (!enLinea) return (texto: 'Sin conexión · $falta', tono: Tono.atencion);
  return (
    texto: sincronizando ? 'En línea · enviando ${falta.replaceAll(' por enviar', '')}…' : 'En línea · $falta',
    tono: pendientes > 0 ? Tono.atencion : Tono.bien,
  );
}
