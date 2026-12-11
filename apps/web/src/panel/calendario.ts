// Calendario escolar del colegio (año y bimestres o trimestres) para la barra lateral: en qué parte del año
// estamos. Funciones puras: la fecha de hoy se recibe para poder probarlas.

export type Periodo = { numero: number; nombre: string; fecha_inicio: string; fecha_fin: string; estado: string };
export type Calendario = { anio: number; tipo_periodo: 'bimestre' | 'trimestre' | string; fecha_inicio: string; fecha_fin: string; periodos: Periodo[] };

/** Un tramo de la cinta: su ancho es proporcional a los días del periodo y `avance` va de 0 a 1. */
export type Tramo = { numero: number; nombre: string; dias: number; avance: number; actual: boolean };

export type EstadoCalendario = {
  tramos: Tramo[];
  /** Lo principal: «IV Bimestre, semana 6 de 9». */
  titulo: string;
  /** Lo siguiente que pasa: «Termina el 18 de diciembre». */
  detalle: string;
};

const MESES = ['enero', 'febrero', 'marzo', 'abril', 'mayo', 'junio', 'julio', 'agosto', 'septiembre', 'octubre', 'noviembre', 'diciembre'];
const DIA = 86_400_000;

function fecha(iso: string): number {
  const [a, m, d] = iso.slice(0, 10).split('-').map(Number);
  return Date.UTC(a, m - 1, d);
}

/** «18 de diciembre». */
export function diaYMes(iso: string): string {
  const d = new Date(fecha(iso));
  return `${d.getUTCDate()} de ${MESES[d.getUTCMonth()]}`;
}

/** Fecha local del navegador como AAAA-MM-DD. */
export function hoyIso(ahora = new Date()): string {
  const dos = (n: number) => String(n).padStart(2, '0');
  return `${ahora.getFullYear()}-${dos(ahora.getMonth() + 1)}-${dos(ahora.getDate())}`;
}

export function estadoCalendario(c: Calendario, hoy: string): EstadoCalendario {
  const h = fecha(hoy);
  const periodos = [...c.periodos].sort((a, b) => a.numero - b.numero);
  const tramos: Tramo[] = periodos.map((p) => {
    const ini = fecha(p.fecha_inicio);
    const fin = fecha(p.fecha_fin) + DIA; // el último día cuenta completo
    const avance = h < ini ? 0 : h >= fin ? 1 : (h - ini + DIA) / (fin - ini);
    return { numero: p.numero, nombre: p.nombre, dias: Math.max(1, Math.round((fin - ini) / DIA)), avance, actual: h >= ini && h < fin };
  });
  const actual = periodos.find((p) => h >= fecha(p.fecha_inicio) && h <= fecha(p.fecha_fin));
  if (actual) {
    const semana = Math.floor((h - fecha(actual.fecha_inicio)) / (7 * DIA)) + 1;
    const semanas = Math.ceil((fecha(actual.fecha_fin) - fecha(actual.fecha_inicio) + DIA) / (7 * DIA));
    return { tramos, titulo: `${actual.nombre}, semana ${semana} de ${semanas}`, detalle: `Termina el ${diaYMes(actual.fecha_fin)}` };
  }
  const siguiente = periodos.find((p) => fecha(p.fecha_inicio) > h);
  if (!periodos.length || h < fecha(periodos[0].fecha_inicio)) {
    const inicio = periodos[0]?.fecha_inicio ?? c.fecha_inicio;
    return { tramos, titulo: `Año escolar ${c.anio}`, detalle: h < fecha(inicio) ? `Empieza el ${diaYMes(inicio)}` : `Va del ${diaYMes(c.fecha_inicio)} al ${diaYMes(c.fecha_fin)}` };
  }
  if (siguiente) {
    // Entre dos periodos el colegio está de vacaciones (las de medio año o las cortas entre bimestres).
    return { tramos, titulo: 'Vacaciones', detalle: `El ${siguiente.nombre} empieza el ${diaYMes(siguiente.fecha_inicio)}` };
  }
  return { tramos, titulo: `Año escolar ${c.anio} terminado`, detalle: `Terminó el ${diaYMes(periodos[periodos.length - 1].fecha_fin)}` };
}
