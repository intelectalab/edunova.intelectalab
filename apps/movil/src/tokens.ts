// Colores y tipografías de la plataforma (packages/tokens/tokens.json, los mismos de la web), para que
// la app se vea como la plataforma. La app está fuera del workspace de pnpm: una prueba compara estos
// valores con el archivo de la plataforma para que no se desalineen.

export const TOKENS = {
  fondo: '#f8f9ff',
  tarjeta: '#ffffff',
  navy: '#1f3d5e',
  texto: '#1f3d5e',
  texto2: '#64748b',
  placeholder: '#94a3b8',
  primario: '#3a6f9f',
  suave: '#f1f5f9',
  suave2: '#eef4fa',
  linea: '#e4e9ef',
  linea2: '#d8e0e8',
  limaTinta: '#2e7d32',
  limaSuave: '#eaf6ed',
  ambar: '#b78103',
  ambarSuave: '#fef7e0',
  rojo: '#c5221f',
  rojoSuave: '#fde8e8',
  azulSuave: '#e8f0fe',
} as const;

/** Familias cargadas en App.tsx: Lexend para títulos y Source Sans 3 para textos (como la web). */
export const FUENTES = {
  titulo: 'Lexend_600SemiBold',
  tituloNegrita: 'Lexend_700Bold',
  texto: 'SourceSans3_400Regular',
  textoMedio: 'SourceSans3_600SemiBold',
  textoNegrita: 'SourceSans3_700Bold',
} as const;

export type Peso = '400' | '500' | '600' | '700' | '800';

/**
 * Familia según el peso y el tamaño: los títulos (negrita desde 17 px) van en Lexend; el resto en
 * Source Sans 3. En Android una fuente propia no se engruesa con fontWeight: cada peso es su familia.
 */
export function familia(base: number, peso: Peso = '400'): string {
  if ((peso === '700' || peso === '800') && base >= 17) return FUENTES.tituloNegrita;
  if (peso === '600' && base >= 18) return FUENTES.titulo;
  if (peso === '700' || peso === '800') return FUENTES.textoNegrita;
  if (peso === '600' || peso === '500') return FUENTES.textoMedio;
  return FUENTES.texto;
}
