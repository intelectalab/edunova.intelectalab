// S38 · Mensajes en la app: lo que no depende de React Native, para probarlo con Vitest.
import { leerFecha } from './fechas';

export type Contacto = { rol: 'tutor' | 'docente' | 'direccion'; user_id: number; nombre: string; curso?: string };
export type ConversacionResumen = {
  id: number;
  asunto: string;
  cerrada: boolean;
  updated_at: string;
  alumno_id: number | null;
  alumno: string | null;
  con: string | null;
  sin_leer: number;
  ultimo: string | null;
  ultimo_mio: boolean;
};
export type Mensaje = {
  id: number;
  contenido: string;
  created_at: string;
  entregar_at: string;
  autor: string;
  mio: boolean;
  leido: boolean;
  programado: boolean;
  archivo_id: number | null;
  adjunto: string | null;
  es_imagen: boolean;
};
export type Horario = { desde: string; hasta: string; dias: number[] };

/** Cómo se presenta cada persona con la que la familia puede conversar. */
export function etiquetaContacto(c: Contacto): { titulo: string; detalle: string } {
  if (c.rol === 'tutor') return { titulo: c.nombre, detalle: 'Tutor(a) de la sección' };
  if (c.rol === 'direccion') return { titulo: c.nombre, detalle: 'Dirección' };
  return { titulo: c.nombre, detalle: c.curso ? `Docente · ${c.curso}` : 'Docente' };
}

/** Lo que la API pide para iniciar una conversación con ese contacto. */
export function destinatario(c: Contacto): { rol: Contacto['rol']; con?: number } {
  return c.rol === 'docente' ? { rol: 'docente', con: c.user_id } : { rol: c.rol };
}

export function totalSinLeer(conversaciones: Pick<ConversacionResumen, 'sin_leer'>[] | null | undefined): number {
  return (conversaciones ?? []).reduce((n, c) => n + (Number(c.sin_leer) || 0), 0);
}

const DIAS = ['dom', 'lun', 'mar', 'mié', 'jue', 'vie', 'sáb'];

/** «lun a vie, 7:30 a 16:00» (los días que el colegio atiende mensajes). */
export function horarioTexto(h: Horario | null | undefined): string {
  if (!h) return '';
  const dias = [...h.dias].sort((a, b) => a - b);
  const seguidos = dias.length > 1 && dias.every((d, i) => i === 0 || d === dias[i - 1]! + 1);
  const nombre = (d: number) => DIAS[d % 7]!;
  const texto = seguidos ? `${nombre(dias[0]!)} a ${nombre(dias[dias.length - 1]!)}` : dias.map(nombre).join(', ');
  return `${texto}, ${h.desde.replace(/^0/, '')} a ${h.hasta.replace(/^0/, '')}`;
}

const diaIso = (d: Date) => `${d.getFullYear()}-${String(d.getMonth() + 1).padStart(2, '0')}-${String(d.getDate()).padStart(2, '0')}`;

/** «Hoy», «Ayer» o la fecha, para separar los mensajes por día. */
export function nombreDia(fecha: Date, hoy: Date): string {
  const ayer = new Date(hoy);
  ayer.setDate(hoy.getDate() - 1);
  if (diaIso(fecha) === diaIso(hoy)) return 'Hoy';
  if (diaIso(fecha) === diaIso(ayer)) return 'Ayer';
  return fecha.toLocaleDateString('es-PE', { weekday: 'long', day: 'numeric', month: 'long' });
}

/** Los mensajes agrupados por día de entrega, en orden. */
export function agruparPorDia(mensajes: Mensaje[], hoy: Date = new Date()): { dia: string; mensajes: Mensaje[] }[] {
  const grupos: { clave: string; dia: string; mensajes: Mensaje[] }[] = [];
  for (const m of mensajes) {
    const f = leerFecha(m.mio ? m.created_at : m.entregar_at);
    const clave = diaIso(f);
    const ultimo = grupos[grupos.length - 1];
    if (ultimo?.clave === clave) ultimo.mensajes.push(m);
    else grupos.push({ clave, dia: nombreDia(f, hoy), mensajes: [m] });
  }
  return grupos.map(({ dia, mensajes: lista }) => ({ dia, mensajes: lista }));
}

/** Estado de un mensaje propio: programado (fuera del horario), leído o enviado. */
export function estadoMensaje(m: Pick<Mensaje, 'mio' | 'leido' | 'programado' | 'entregar_at'>): string | null {
  if (!m.mio) return null;
  if (m.programado) {
    const f = leerFecha(m.entregar_at);
    return `Se entrega ${f.toLocaleDateString('es-PE', { weekday: 'short' })} ${f.toLocaleTimeString('es-PE', { hour: '2-digit', minute: '2-digit' })}`;
  }
  return m.leido ? 'Leído' : 'Enviado';
}

/** Línea de la bandeja: el último mensaje, con «Tú:» si es propio. */
export function vistaPrevia(c: Pick<ConversacionResumen, 'ultimo' | 'ultimo_mio'>): string {
  if (!c.ultimo) return 'Sin mensajes';
  return `${c.ultimo_mio ? 'Tú: ' : ''}${c.ultimo.replace(/\s+/g, ' ').trim()}`;
}

/** Validación del formulario de un mensaje nuevo. */
export function errorNuevoMensaje(d: { contacto: Contacto | null; asunto: string; mensaje: string }): string | null {
  if (!d.contacto) return 'Elige con quién quieres conversar.';
  if (!d.asunto.trim()) return 'Escribe el asunto.';
  if (!d.mensaje.trim()) return 'Escribe el mensaje.';
  return null;
}
