/// <reference types="node" />
import { readFileSync } from 'node:fs';
import { describe, expect, it } from 'vitest';
import { familia, FUENTES, TOKENS } from './tokens';
import { colorDeMarca, COLOR_PLATAFORMA } from './marca';

describe('colores y tipografías de la plataforma', () => {
  it('son los mismos de packages/tokens (la web)', () => {
    const plataforma = JSON.parse(readFileSync(new URL('../../../packages/tokens/tokens.json', import.meta.url), 'utf8')) as { color: Record<string, string>; fuente: Record<string, string> };
    for (const [clave, valor] of Object.entries(TOKENS)) expect(plataforma.color[clave], clave).toBe(valor);
    expect(plataforma.fuente.titulos).toContain('Lexend');
    expect(plataforma.fuente.texto).toContain('Source Sans 3');
    expect(colorDeMarca(null)).toBe(TOKENS.primario);
    expect(COLOR_PLATAFORMA).toBe(TOKENS.primario);
  });

  it('elige Lexend para títulos y Source Sans 3 para textos según peso y tamaño', () => {
    expect(familia(20, '700')).toBe(FUENTES.tituloNegrita);
    expect(familia(14, '700')).toBe(FUENTES.textoNegrita);
    expect(familia(18, '600')).toBe(FUENTES.titulo);
    expect(familia(15, '600')).toBe(FUENTES.textoMedio);
    expect(familia(15)).toBe(FUENTES.texto);
  });
});
