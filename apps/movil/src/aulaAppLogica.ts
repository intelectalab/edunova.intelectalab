// S37 · App del alumno y del docente: tipos de GET /app/alumno, /app/docente y /aula/por-revisar, y reglas
// sin interfaz (saludo, escala de notas, clase en curso). Probado con Vitest.

export type ResumenAlumno = {
  alumno: { id: number; nombres: string; apellidos: string; seccion: string | null; tiene_foto: boolean } | null;
  pendientes: {
    tareas: { id: number; titulo: string; vence_at: string; curso_id: number; curso: string; atrasada: boolean }[];
    cuestionarios: { id: number; titulo: string; cierra_at: string | null; minutos: number | null; curso_id: number; curso: string; intentos_restantes: number }[];
  };
  prestamos: { id: number; titulo: string; autor: string | null; vence: string; vencido: boolean }[];
  notas_recientes: { id: number; area: string; actividad: string; valor: string; fecha: string | null; docente: string }[];
  modulos: string[];
};

export type ClaseHoy = { inicio: string; fin: string; area: string; seccion_id: number; seccion: string; ambiente: string | null };

export type ResumenDocente = {
  docente: { id: number; nombres: string; apellidos: string } | null;
  clases_hoy: ClaseHoy[];
  secciones: { id: number; nombre: string; asistencia_tomada: boolean }[];
  tutor_de: string[];
  por_revisar: number;
  modulos: string[];
};

export type EntregaPorRevisar = {
  id: number;
  curso_id: number;
  tarea_id: number;
  tarea: string;
  curso: string;
  alumno_id: number;
  alumno: string;
  entregado_at: string;
  tardia: boolean;
  texto: string | null;
  tiene_archivo: boolean;
  escala: string;
};

/** «Buenos días» hasta las 12, «Buenas tardes» hasta las 19 y luego «Buenas noches». */
export function saludo(ahora = new Date()): string {
  const h = ahora.getHours();
  return h < 12 ? 'Buenos días' : h < 19 ? 'Buenas tardes' : 'Buenas noches';
}

/** Notas que se eligen con un toque (escala literal); la vigesimal se escribe (00 a 20). */
export function notasDeEscala(escala: string): string[] | null {
  return escala === 'vigesimal' ? null : ['AD', 'A', 'B', 'C'];
}

export function notaValida(nota: string, escala: string): boolean {
  const n = nota.trim().toUpperCase();
  return escala === 'vigesimal' ? /^(0?\d|1\d|20)$/.test(n) : ['AD', 'A', 'B', 'C'].includes(n);
}

const minutos = (hhmm: string) => {
  const [h, m] = hhmm.split(':').map(Number);
  return h! * 60 + m!;
};

/** Índice de la clase que está en curso ahora (o -1). */
export function claseEnCurso(clases: { inicio: string; fin: string }[], ahora = new Date()): number {
  const actual = ahora.getHours() * 60 + ahora.getMinutes();
  return clases.findIndex((c) => actual >= minutos(c.inicio) && actual < minutos(c.fin));
}

/** Secciones de hoy sin asistencia tomada (para el aviso del inicio del docente). */
export function asistenciaPendiente(secciones: ResumenDocente['secciones'], clases: ClaseHoy[]): { id: number; nombre: string }[] {
  const conClaseHoy = new Set(clases.map((c) => c.seccion_id));
  return secciones.filter((s) => !s.asistencia_tomada && (conClaseHoy.size === 0 || conClaseHoy.has(s.id)));
}
