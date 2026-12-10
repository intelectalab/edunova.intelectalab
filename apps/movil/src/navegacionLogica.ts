// S36 · Navegación según el rol (MOB-H06): cada grupo de roles tiene sus propias pestañas.
// Sin React Native para poder probarlo con Vitest.

export type Grupo = 'familia' | 'alumno' | 'docente' | 'operacion' | 'oficina';
export type Pestana = 'inicio' | 'pagos' | 'academico' | 'avisos' | 'perfil' | 'aula' | 'notas' | 'asistencia' | 'revisar' | 'conducta';

const DOCENTE = ['docente', 'tutor', 'coordinador'];
const OPERACION = ['auxiliar', 'porteria', 'conductor', 'movilidad', 'enfermeria', 'comedor', 'nutricionista'];

export const NOMBRE_GRUPO: Record<Grupo, string> = {
  familia: 'Familia',
  alumno: 'Alumno',
  docente: 'Docente',
  operacion: 'Operación',
  oficina: 'Oficina',
};

/** Grupos que puede usar quien tiene estos roles, en orden de preferencia. */
export function gruposDe(roles: string[]): Grupo[] {
  const g: Grupo[] = [];
  if (roles.includes('apoderado')) g.push('familia');
  if (roles.includes('alumno')) g.push('alumno');
  if (roles.some((r) => DOCENTE.includes(r))) g.push('docente');
  if (roles.some((r) => OPERACION.includes(r))) g.push('operacion');
  if (roles.some((r) => !['apoderado', 'alumno', ...DOCENTE, ...OPERACION].includes(r))) g.push('oficina');
  return g.length ? g : ['oficina'];
}

/** El grupo guardado en el teléfono si todavía le corresponde; si no, el primero. */
export function grupoInicial(roles: string[], guardado: string | null): Grupo {
  const grupos = gruposDe(roles);
  return grupos.find((g) => g === guardado) ?? grupos[0]!;
}

const con = (modulos: string[] | undefined, ...codigos: string[]) => !modulos || codigos.some((c) => modulos.includes(c));

/** Pestañas del grupo. Familia, alumno, docente y operación tienen su app; oficina se rehace en S39. */
export function pestanasDe(grupo: Grupo, modulos: string[] | undefined): Pestana[] {
  switch (grupo) {
    case 'familia':
      return con(modulos, 'PAG', 'TIE') ? ['inicio', 'pagos', 'academico', 'avisos', 'perfil'] : ['inicio', 'academico', 'avisos', 'perfil'];
    case 'alumno':
      return ['inicio', ...(con(modulos, 'AUL') ? ['aula' as const] : []), 'notas', 'avisos', 'perfil'];
    case 'docente':
      return ['inicio', ...(con(modulos, 'CAL') ? ['asistencia' as const] : []), ...(con(modulos, 'AUL') ? ['revisar' as const] : []), ...(con(modulos, 'CAL') ? ['conducta' as const] : []), 'perfil'];
    default:
      return ['inicio', 'perfil'];
  }
}

// Pestañas que puede abrir cada aviso, en orden de preferencia (la primera que tenga el grupo).
const AVISO_A_PESTANA: Record<string, Pestana[]> = {
  pagos: ['pagos'],
  convenios: ['pagos'],
  tienda: ['pagos'],
  notas: ['notas', 'academico'],
  aula: ['aula', 'revisar', 'academico'],
  agenda: ['avisos'],
  comunicados: ['avisos'],
  citas: ['avisos'],
  notificaciones: ['avisos'],
  preferencias: ['perfil'],
};

/** Pestaña que abre un aviso push según su `pantalla`; lo desconocido abre el inicio. */
export function pestanaDeAviso(pantalla: string | undefined, pestanas: Pestana[]): Pestana {
  const opciones = pantalla ? AVISO_A_PESTANA[pantalla] ?? [] : [];
  return opciones.find((p) => pestanas.includes(p)) ?? 'inicio';
}

export type SeccionAcademico = 'notas' | 'asistencia' | 'tareas' | 'horario';
export type ClaveServicio = 'movilidad' | 'comedor' | 'salud' | 'recojo' | 'autorizaciones' | 'tramites' | 'biblioteca';

/** Rutas de la app: las pestañas y, encima, un servicio, los mensajes, una conversación o una función de operación. */
export type RaizParams = {
  pestanas: { screen?: Pestana } | undefined;
  servicio: { clave: ClaveServicio };
  mensajes: undefined;
  conversacion: { id: number };
  operacion: { clave: ClaveOperacion };
};

// ── S38 · Mensajes: la familia conversa con el tutor, los docentes de sus hijos y dirección; el docente responde.

/** Quién usa los mensajes en la app (necesita el módulo de comunicación). */
export function usaMensajes(grupo: Grupo, modulos: string[] | undefined): boolean {
  return (grupo === 'familia' || grupo === 'docente') && con(modulos, 'COM');
}

/** Adónde lleva un aviso push: una conversación, la bandeja, la movilidad o una pestaña. */
export type RutaAviso =
  | { tipo: 'conversacion'; id: number }
  | { tipo: 'mensajes' }
  | { tipo: 'servicio'; clave: ClaveServicio }
  | { tipo: 'pestana'; pestana: Pestana };

export function rutaDeAviso(pantalla: string | undefined, id: number | undefined, grupo: Grupo, modulos: string[] | undefined): RutaAviso {
  if (pantalla === 'mensajes' && usaMensajes(grupo, modulos)) return id ? { tipo: 'conversacion', id } : { tipo: 'mensajes' };
  if (pantalla === 'movilidad' && grupo === 'familia' && con(modulos, 'MOV')) return { tipo: 'servicio', clave: 'movilidad' };
  return { tipo: 'pestana', pestana: pestanaDeAviso(pantalla, pestanasDe(grupo, modulos)) };
}

// ── S38 · Inicio de operación: un botón grande por cada función del rol.

export type ClaveOperacion = 'asistencia' | 'puerta' | 'porteria' | 'recorrido' | 'topico' | 'comedor';
export type FuncionOperacion = { clave: ClaveOperacion; titulo: string; detalle: string; icono: string };

const FUNCIONES: (FuncionOperacion & { roles: string[]; modulo?: string })[] = [
  { clave: 'puerta', titulo: 'Escanear carné', detalle: 'Llegada en la puerta con el QR', icono: 'qr-code-outline', roles: ['auxiliar', 'porteria'], modulo: 'CAL' },
  { clave: 'porteria', titulo: 'Recojo y salidas', detalle: 'Quién recoge y salidas anticipadas', icono: 'people-outline', roles: ['porteria'], modulo: 'POR' },
  { clave: 'recorrido', titulo: 'Iniciar recorrido', detalle: 'Ruta, subidas y bajadas', icono: 'bus-outline', roles: ['conductor', 'movilidad'], modulo: 'MOV' },
  { clave: 'asistencia', titulo: 'Tomar asistencia', detalle: 'Asistencia de la sección', icono: 'checkbox-outline', roles: ['docente', 'tutor', 'auxiliar', 'coordinador'], modulo: 'CAL' },
  { clave: 'topico', titulo: 'Atención en tópico', detalle: 'Registrar una atención', icono: 'medkit-outline', roles: ['enfermeria'] },
  { clave: 'comedor', titulo: 'Pase de comedor', detalle: 'Marcar a quién se sirvió', icono: 'restaurant-outline', roles: ['comedor', 'nutricionista'], modulo: 'COD' },
];

/** Funciones del inicio de operación según los roles y los módulos encendidos del colegio. */
export function funcionesOperacion(roles: string[], modulos: string[] | undefined): FuncionOperacion[] {
  return FUNCIONES.filter((f) => f.roles.some((r) => roles.includes(r)) && (!f.modulo || con(modulos, f.modulo)))
    .map(({ clave, titulo, detalle, icono }) => ({ clave, titulo, detalle, icono }));
}

export function funcionOperacion(clave: ClaveOperacion): FuncionOperacion {
  const { titulo, detalle, icono } = FUNCIONES.find((f) => f.clave === clave)!;
  return { clave, titulo, detalle, icono };
}

/** La barra de conexión de operación: siempre visible, con lo que falta enviar. */
export function textoConexion(enLinea: boolean, pendientes: number, sincronizando: boolean): { texto: string; tono: 'bien' | 'atencion' } {
  const falta = pendientes === 1 ? '1 registro por enviar' : pendientes > 1 ? `${pendientes} registros por enviar` : 'nada por enviar';
  if (!enLinea) return { texto: `Sin conexión · ${falta}`, tono: 'atencion' };
  return { texto: sincronizando ? `En línea · enviando ${falta.replace(' por enviar', '')}…` : `En línea · ${falta}`, tono: pendientes ? 'atencion' : 'bien' };
}
export type PestanasParams = {
  inicio: undefined;
  pagos: undefined;
  academico: { seccion?: SeccionAcademico } | undefined;
  avisos: undefined;
  perfil: undefined;
  aula: { curso?: number; vez?: number } | undefined;
  notas: { seccion?: SeccionAcademico } | undefined;
  asistencia: { seccion?: number; vez?: number } | undefined;
  revisar: undefined;
  conducta: undefined;
};

const SERVICIOS: { clave: ClaveServicio; titulo: string; icono: string; modulo: string }[] = [
  { clave: 'movilidad', titulo: 'Movilidad', icono: 'bus-outline', modulo: 'MOV' },
  { clave: 'comedor', titulo: 'Menú del comedor', icono: 'restaurant-outline', modulo: 'COD' },
  { clave: 'recojo', titulo: 'Recojo y salidas', icono: 'people-outline', modulo: 'POR' },
  { clave: 'autorizaciones', titulo: 'Autorizaciones', icono: 'create-outline', modulo: 'DOC' },
  { clave: 'tramites', titulo: 'Trámites', icono: 'document-text-outline', modulo: 'DOC' },
  { clave: 'salud', titulo: 'Ficha de salud', icono: 'medkit-outline', modulo: 'SAL' },
  { clave: 'biblioteca', titulo: 'Biblioteca', icono: 'library-outline', modulo: 'BIB' },
];

/** Servicios del colegio que se muestran a la familia: módulos encendidos y no ocultados en «Vista de la app». */
export function serviciosFamilia(modulos: string[] | undefined, ocultos: string[] = []): { clave: ClaveServicio; titulo: string; icono: string }[] {
  return SERVICIOS.filter((s) => (!modulos || modulos.includes(s.modulo)) && !ocultos.includes(s.clave)).map(({ clave, titulo, icono }) => ({ clave, titulo, icono }));
}

export function tituloServicio(clave: ClaveServicio): string {
  return SERVICIOS.find((s) => s.clave === clave)?.titulo ?? 'Servicio';
}
