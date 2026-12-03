import { describe, expect, it } from 'vitest';
import { asistenciaPendiente, claseEnCurso, notaValida, notasDeEscala, saludo } from './aulaAppLogica';

describe('app del alumno y del docente (S37)', () => {
  it('saluda según la hora', () => {
    expect(saludo(new Date(2026, 11, 3, 8))).toBe('Buenos días');
    expect(saludo(new Date(2026, 11, 3, 15))).toBe('Buenas tardes');
    expect(saludo(new Date(2026, 11, 3, 20))).toBe('Buenas noches');
  });

  it('ofrece las notas de la escala literal y valida la vigesimal', () => {
    expect(notasDeEscala('literal')).toEqual(['AD', 'A', 'B', 'C']);
    expect(notasDeEscala('vigesimal')).toBeNull();
    expect(['ad', 'B', 'X'].map((n) => notaValida(n, 'literal'))).toEqual([true, true, false]);
    expect(['20', '08', '7', '21', 'A'].map((n) => notaValida(n, 'vigesimal'))).toEqual([true, true, true, false, false]);
  });

  it('encuentra la clase en curso', () => {
    const clases = [{ inicio: '07:30', fin: '08:15' }, { inicio: '08:15', fin: '09:00' }];
    expect(claseEnCurso(clases, new Date(2026, 11, 3, 8, 20))).toBe(1);
    expect(claseEnCurso(clases, new Date(2026, 11, 3, 7, 30))).toBe(0);
    expect(claseEnCurso(clases, new Date(2026, 11, 3, 10))).toBe(-1);
  });

  it('avisa las secciones de hoy sin asistencia tomada', () => {
    const secciones = [{ id: 1, nombre: '3.° A', asistencia_tomada: false }, { id: 2, nombre: '3.° B', asistencia_tomada: true }, { id: 3, nombre: '4.° A', asistencia_tomada: false }];
    const clases = [{ inicio: '07:30', fin: '08:15', area: 'Mat', seccion_id: 1, seccion: '3.° A', ambiente: null }];
    expect(asistenciaPendiente(secciones, clases).map((s) => s.id)).toEqual([1]);
    expect(asistenciaPendiente(secciones, []).map((s) => s.id)).toEqual([1, 3]);
  });
});
