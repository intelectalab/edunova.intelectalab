import { createContext, useContext, useEffect, useMemo, useState, type ReactNode } from 'react';
import AsyncStorage from '@react-native-async-storage/async-storage';
import { ACCESIBILIDAD_INICIAL, leerAccesibilidad, type Accesibilidad } from './aulaLogica';
import type { Tono } from './inicioFamiliaLogica';
import { familia, TOKENS, type Peso } from './tokens';

// S36 · Tamaño de letra y alto contraste para toda la app (antes solo el aula). Misma clave que el aula
// para que la preferencia que ya eligió el alumno se conserve. Los colores y las tipografías son los de
// la plataforma (tokens.ts); el acento es el color del colegio.
export const CLAVE_ACCESIBILIDAD = 'edunova.aula.accesibilidad';

export type Paleta = { fondo: string; tarjeta: string; texto: string; suave: string; borde: string; acento: string; sobreAcento: string; suaveAcento: string };

type Tema = {
  acc: Accesibilidad;
  cambiar: (a: Accesibilidad) => void;
  /** Tamaño de letra escalado según la preferencia. */
  t: (base: number) => number;
  /** Tamaño escalado y la tipografía de la plataforma para ese peso. */
  f: (base: number, peso?: Peso) => { fontSize: number; fontFamily: string };
  c: Paleta;
};

const escalar = (acc: Accesibilidad) => (b: number) => Math.round(b * acc.escala);
const fuente = (acc: Accesibilidad) => (b: number, peso: Peso = '400') => ({ fontSize: Math.round(b * acc.escala), fontFamily: familia(b, peso) });

const Contexto = createContext<Tema>({
  acc: ACCESIBILIDAD_INICIAL,
  cambiar: () => undefined,
  t: escalar(ACCESIBILIDAD_INICIAL),
  f: fuente(ACCESIBILIDAD_INICIAL),
  c: paleta(ACCESIBILIDAD_INICIAL, TOKENS.primario, '#ffffff'),
});

export function paleta(a: Accesibilidad, color: string, sobre: string): Paleta {
  return a.contraste
    ? { fondo: '#000000', tarjeta: '#111111', texto: '#ffffff', suave: '#e5e7eb', borde: '#ffffff', acento: '#ffd400', sobreAcento: '#000000', suaveAcento: '#262626' }
    : { fondo: TOKENS.fondo, tarjeta: TOKENS.tarjeta, texto: TOKENS.texto, suave: TOKENS.texto2, borde: TOKENS.linea, acento: color, sobreAcento: sobre, suaveAcento: `${color}14` };
}

export const TONOS: Record<Tono, { texto: string; fondo: string }> = {
  bien: { texto: TOKENS.limaTinta, fondo: TOKENS.limaSuave },
  atencion: { texto: TOKENS.ambar, fondo: TOKENS.ambarSuave },
  mal: { texto: TOKENS.rojo, fondo: TOKENS.rojoSuave },
  neutro: { texto: TOKENS.texto2, fondo: TOKENS.suave },
};

export function TemaProvider({ color, sobre, children }: { color: string; sobre: string; children: ReactNode }) {
  const [acc, setAcc] = useState<Accesibilidad>(ACCESIBILIDAD_INICIAL);
  useEffect(() => {
    AsyncStorage.getItem(CLAVE_ACCESIBILIDAD).then((t) => setAcc(leerAccesibilidad(t))).catch(() => undefined);
  }, []);
  const valor = useMemo<Tema>(() => ({
    acc,
    cambiar: (a) => {
      setAcc(a);
      void AsyncStorage.setItem(CLAVE_ACCESIBILIDAD, JSON.stringify(a)).catch(() => undefined);
    },
    t: escalar(acc),
    f: fuente(acc),
    c: paleta(acc, color, sobre),
  }), [acc, color, sobre]);
  return <Contexto.Provider value={valor}>{children}</Contexto.Provider>;
}

export const useTema = () => useContext(Contexto);
