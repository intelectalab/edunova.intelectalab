// S38 · Mapa de la movilidad (MOV-H06) sin librería nativa: mosaicos de OpenStreetMap (D-14, servidor de
// pruebas) y los puntos se ubican con la proyección de Mercator. Sin React Native para probarlo con Vitest.
import { leerFecha } from './fechas';

export type Punto = { latitud: number; longitud: number };
export type Mosaico = { x: number; y: number; z: number; izquierda: number; arriba: number; url: string };

export const TAMANO_MOSAICO = 256;
const ZOOM_MAX = 17;
const ZOOM_MIN = 11;

/** Plantilla de los mosaicos; en producción se cambia por la del proveedor que se elija (D-14). */
export const PLANTILLA_MOSAICOS = 'https://tile.openstreetmap.org/{z}/{x}/{y}.png';
export const ATRIBUCION = '© colaboradores de OpenStreetMap';

/** Posición en píxeles del mundo para un zoom (Web Mercator). */
export function aPixel(p: Punto, z: number): { x: number; y: number } {
  const escala = TAMANO_MOSAICO * 2 ** z;
  const lat = Math.max(-85.05112878, Math.min(85.05112878, p.latitud));
  const seno = Math.sin((lat * Math.PI) / 180);
  return {
    x: ((p.longitud + 180) / 360) * escala,
    y: (0.5 - Math.log((1 + seno) / (1 - seno)) / (4 * Math.PI)) * escala,
  };
}

/** El mayor zoom en que todos los puntos caben en el recuadro (con margen), entre 11 y 17. */
export function zoomPara(puntos: Punto[], ancho: number, alto: number, margen = 40): number {
  if (puntos.length < 2) return 16;
  for (let z = ZOOM_MAX; z > ZOOM_MIN; z--) {
    const px = puntos.map((p) => aPixel(p, z));
    const w = Math.max(...px.map((p) => p.x)) - Math.min(...px.map((p) => p.x));
    const h = Math.max(...px.map((p) => p.y)) - Math.min(...px.map((p) => p.y));
    if (w <= ancho - 2 * margen && h <= alto - 2 * margen) return z;
  }
  return ZOOM_MIN;
}

export type VistaMapa = {
  zoom: number;
  mosaicos: Mosaico[];
  /** Convierte un punto a coordenadas dentro del recuadro. */
  ubicar: (p: Punto) => { izquierda: number; arriba: number };
};

/** Mosaicos que cubren el recuadro centrado en los puntos, y cómo ubicar cada punto en él. */
export function vistaMapa(puntos: Punto[], ancho: number, alto: number, plantilla: string = PLANTILLA_MOSAICOS): VistaMapa | null {
  const validos = puntos.filter((p) => Number.isFinite(p.latitud) && Number.isFinite(p.longitud));
  if (!validos.length || ancho <= 0 || alto <= 0) return null;
  const zoom = zoomPara(validos, ancho, alto);
  const px = validos.map((p) => aPixel(p, zoom));
  const centro = {
    x: (Math.min(...px.map((p) => p.x)) + Math.max(...px.map((p) => p.x))) / 2,
    y: (Math.min(...px.map((p) => p.y)) + Math.max(...px.map((p) => p.y))) / 2,
  };
  const origen = { x: centro.x - ancho / 2, y: centro.y - alto / 2 };
  const n = 2 ** zoom;
  const mosaicos: Mosaico[] = [];
  for (let ty = Math.floor(origen.y / TAMANO_MOSAICO); ty <= Math.floor((origen.y + alto) / TAMANO_MOSAICO); ty++) {
    if (ty < 0 || ty >= n) continue;
    for (let tx = Math.floor(origen.x / TAMANO_MOSAICO); tx <= Math.floor((origen.x + ancho) / TAMANO_MOSAICO); tx++) {
      const x = ((tx % n) + n) % n;
      mosaicos.push({
        x, y: ty, z: zoom,
        izquierda: Math.round(tx * TAMANO_MOSAICO - origen.x),
        arriba: Math.round(ty * TAMANO_MOSAICO - origen.y),
        url: plantilla.replace('{z}', String(zoom)).replace('{x}', String(x)).replace('{y}', String(ty)),
      });
    }
  }
  return {
    zoom,
    mosaicos,
    ubicar: (p) => {
      const q = aPixel(p, zoom);
      return { izquierda: q.x - origen.x, arriba: q.y - origen.y };
    },
  };
}

/** Puntos del camino reducidos para dibujarlos (como mucho `max`, siempre con el primero y el último). */
export function reducirTrazo(trazo: [number, number][], max = 20): Punto[] {
  const puntos = trazo.map(([latitud, longitud]) => ({ latitud, longitud }));
  if (puntos.length <= max) return puntos;
  const paso = (puntos.length - 1) / (max - 1);
  return Array.from({ length: max }, (_, i) => puntos[Math.round(i * paso)]!);
}

/** Texto de la llegada estimada para la familia. */
export function textoLlegada(distanciaM: number | null, minutos: number | null): string {
  if (distanciaM !== null && distanciaM <= 150) return 'Está llegando a tu paradero';
  if (minutos === null) return 'En camino';
  if (minutos <= 1) return 'Llega en menos de 2 min';
  return `Llega en unos ${minutos} min`;
}

/** Hace cuánto se recibió la última posición: más de 3 min sin señal se avisa. */
export function senalVieja(posicionAt: string | null, ahora: Date = new Date()): boolean {
  if (!posicionAt) return true;
  return ahora.getTime() - leerFecha(posicionAt).getTime() > 3 * 60 * 1000;
}
