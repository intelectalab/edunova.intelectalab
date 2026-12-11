import { describe, expect, it } from 'vitest';
import { diaYMes, estadoCalendario, type Calendario } from './calendario';

const anio: Calendario = {
  anio: 2027,
  tipo_periodo: 'bimestre',
  fecha_inicio: '2027-03-08',
  fecha_fin: '2027-12-17',
  periodos: [
    { numero: 2, nombre: 'II Bimestre', fecha_inicio: '2027-05-17', fecha_fin: '2027-07-16', estado: 'programado' },
    { numero: 1, nombre: 'I Bimestre', fecha_inicio: '2027-03-08', fecha_fin: '2027-05-07', estado: 'cerrado' },
    { numero: 3, nombre: 'III Bimestre', fecha_inicio: '2027-08-02', fecha_fin: '2027-10-01', estado: 'programado' },
    { numero: 4, nombre: 'IV Bimestre', fecha_inicio: '2027-10-11', fecha_fin: '2027-12-17', estado: 'programado' },
  ],
};

describe('calendario escolar de la barra lateral', () => {
  it('antes de empezar el año dice cuándo empieza y no llena nada', () => {
    const e = estadoCalendario(anio, '2026-12-11');
    expect(e.titulo).toBe('Año escolar 2027');
    expect(e.detalle).toBe('Empieza el 8 de marzo');
    expect(e.tramos.map((t) => t.avance)).toEqual([0, 0, 0, 0]);
  });

  it('en un bimestre dice la semana y cuándo termina; los tramos van en orden y llenos hasta hoy', () => {
    const e = estadoCalendario(anio, '2027-06-02');
    expect(e.titulo).toBe('II Bimestre, semana 3 de 9');
    expect(e.detalle).toBe('Termina el 16 de julio');
    expect(e.tramos.map((t) => t.numero)).toEqual([1, 2, 3, 4]);
    expect(e.tramos[0].avance).toBe(1);
    expect(e.tramos[1].actual).toBe(true);
    expect(e.tramos[1].avance).toBeGreaterThan(0.2);
    expect(e.tramos[1].avance).toBeLessThan(0.5);
    expect(e.tramos[2].avance).toBe(0);
  });

  it('entre bimestres son vacaciones y dice cuándo vuelve', () => {
    const e = estadoCalendario(anio, '2027-07-25');
    expect(e.titulo).toBe('Vacaciones');
    expect(e.detalle).toBe('El III Bimestre empieza el 2 de agosto');
  });

  it('terminado el año lo dice; el último día del bimestre todavía cuenta', () => {
    expect(estadoCalendario(anio, '2027-12-17').titulo).toBe('IV Bimestre, semana 10 de 10');
    expect(estadoCalendario(anio, '2027-12-20').titulo).toBe('Año escolar 2027 terminado');
  });

  it('escribe las fechas en castellano', () => {
    expect(diaYMes('2027-01-01')).toBe('1 de enero');
  });
});
