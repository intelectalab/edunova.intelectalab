// Vista de la app: tipos y reglas del editor (Configuración → Vista de la app). Sin React, con pruebas.

export type Tarjeta = { clave: ClaveTarjeta; visible: boolean };
export type ClaveTarjeta = 'pension' | 'asistencia' | 'notas' | 'tareas' | 'comunicado' | 'banner' | 'servicios';
export type ClaveServicio = 'movilidad' | 'comedor' | 'recojo' | 'autorizaciones' | 'tramites' | 'salud' | 'biblioteca';

export type Banner = {
  activo: boolean;
  titulo: string | null;
  texto: string | null;
  enlace: string | null;
  texto_enlace: string | null;
  desde: string | null;
  hasta: string | null;
  tiene_imagen: boolean;
};

export type VistaApp = {
  bienvenida: string | null;
  tarjetas: Tarjeta[];
  servicios_ocultos: ClaveServicio[];
  banner: Banner;
  version: number;
};

export const NOMBRE_TARJETA: Record<ClaveTarjeta, { titulo: string; detalle: string }> = {
  pension: { titulo: 'Pensión por vencer', detalle: 'Monto, vencimiento y botón para pagar en línea.' },
  asistencia: { titulo: 'Asistencia de hoy', detalle: 'Hora de ingreso y porcentaje del mes.' },
  notas: { titulo: 'Notas recientes', detalle: 'Últimas notas de actividades y la libreta.' },
  tareas: { titulo: 'Tareas pendientes', detalle: 'Cuántas tareas del aula faltan entregar.' },
  comunicado: { titulo: 'Comunicado importante', detalle: 'El que pide confirmación o aún no se lee.' },
  banner: { titulo: 'Banner de anuncios', detalle: 'El anuncio que configuras abajo, solo en sus fechas.' },
  servicios: { titulo: 'Servicios del colegio', detalle: 'Accesos a movilidad, comedor, trámites y más.' },
};

export const SERVICIOS: { clave: ClaveServicio; nombre: string; modulo: string }[] = [
  { clave: 'movilidad', nombre: 'Movilidad', modulo: 'MOV' },
  { clave: 'comedor', nombre: 'Menú del comedor', modulo: 'COD' },
  { clave: 'recojo', nombre: 'Recojo y salidas', modulo: 'POR' },
  { clave: 'autorizaciones', nombre: 'Autorizaciones', modulo: 'DOC' },
  { clave: 'tramites', nombre: 'Trámites', modulo: 'DOC' },
  { clave: 'salud', nombre: 'Ficha de salud', modulo: 'SAL' },
  { clave: 'biblioteca', nombre: 'Biblioteca', modulo: 'BIB' },
];

/** Sube o baja una tarjeta una posición (sin salirse de la lista). */
export function mover<T>(lista: T[], indice: number, delta: -1 | 1): T[] {
  const destino = indice + delta;
  if (destino < 0 || destino >= lista.length) return lista;
  const copia = [...lista];
  [copia[indice], copia[destino]] = [copia[destino]!, copia[indice]!];
  return copia;
}

/** Servicios que verá la familia: módulo encendido y no ocultado por el colegio. */
export function serviciosVisibles(ocultos: ClaveServicio[], modulos: string[] | undefined) {
  return SERVICIOS.filter((s) => (!modulos || modulos.includes(s.modulo)) && !ocultos.includes(s.clave));
}

/** El banner se muestra en la app si está activo, tiene título o imagen y hoy está dentro de sus fechas. */
export function bannerVigente(b: Banner, hoy: string): boolean {
  return b.activo && !!(b.titulo || b.tiene_imagen) && (!b.desde || b.desde <= hoy) && (!b.hasta || b.hasta >= hoy);
}

/** Lo que se envía a PUT /institucion/app (los textos vacíos van como null). */
export function cuerpoVista(v: VistaApp) {
  const t = (s: string | null) => (s && s.trim() ? s.trim() : null);
  const { tiene_imagen: _, ...banner } = v.banner;
  return {
    bienvenida: t(v.bienvenida),
    tarjetas: v.tarjetas,
    servicios_ocultos: v.servicios_ocultos,
    banner: { ...banner, titulo: t(banner.titulo), texto: t(banner.texto), enlace: t(banner.enlace), texto_enlace: t(banner.texto_enlace), desde: banner.desde || null, hasta: banner.hasta || null },
  };
}
