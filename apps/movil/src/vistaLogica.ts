// Vista de la app elegida por el colegio en la web (GET /app/vista). Sin React Native, con pruebas.

export type ClaveTarjeta = 'pension' | 'asistencia' | 'notas' | 'tareas' | 'comunicado' | 'banner' | 'servicios';

export type BannerApp = { activo: boolean; titulo: string | null; texto: string | null; enlace: string | null; texto_enlace: string | null; desde: string | null; hasta: string | null; tiene_imagen: boolean };

export type VistaAppDatos = {
  marca: { nombre: string; color_primario: string | null; tiene_logo: boolean };
  bienvenida: string | null;
  tarjetas: string[];
  servicios_ocultos: string[];
  banner: BannerApp | null;
  version: number;
};

export const TARJETAS_DEFECTO: ClaveTarjeta[] = ['pension', 'asistencia', 'notas', 'tareas', 'comunicado', 'banner', 'servicios'];

/** Tarjetas del inicio en el orden del colegio; sin vista (o si no se pudo leer), las de siempre. */
export function ordenInicio(vista: Pick<VistaAppDatos, 'tarjetas'> | null): ClaveTarjeta[] {
  if (!vista) return TARJETAS_DEFECTO;
  return vista.tarjetas.filter((t, i, todas): t is ClaveTarjeta => (TARJETAS_DEFECTO as string[]).includes(t) && todas.indexOf(t) === i);
}

/** Enlace del anuncio que se puede abrir: solo http(s), para no abrir esquemas raros en el teléfono. */
export function enlaceSeguro(enlace: string | null | undefined): string | null {
  return enlace && /^https?:\/\//i.test(enlace.trim()) ? enlace.trim() : null;
}
