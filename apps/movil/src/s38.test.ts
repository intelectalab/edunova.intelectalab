import { describe, expect, it } from 'vitest';
import { aPixel, reducirTrazo, senalVieja, textoLlegada, vistaMapa, zoomPara, TAMANO_MOSAICO } from './mapaLogica';
import { agruparPorDia, destinatario, errorNuevoMensaje, estadoMensaje, etiquetaContacto, horarioTexto, totalSinLeer, vistaPrevia, type Mensaje } from './mensajesLogica';
import { funcionesOperacion, rutaDeAviso, textoConexion, usaMensajes } from './navegacionLogica';

const mensaje = (m: Partial<Mensaje>): Mensaje => ({
  id: 1, contenido: 'Hola', created_at: '2027-04-07 10:00:00-05', entregar_at: '2027-04-07 10:00:00-05', autor: 'Rosa', mio: false, leido: false, programado: false,
  archivo_id: null, adjunto: null, es_imagen: false, ...m,
});

describe('mensajes (S38)', () => {
  it('solo la familia y el docente usan mensajes, y con el módulo de comunicación', () => {
    expect(usaMensajes('familia', ['COM'])).toBe(true);
    expect(usaMensajes('docente', ['COM', 'CAL'])).toBe(true);
    expect(usaMensajes('familia', ['CAL'])).toBe(false);
    expect(usaMensajes('alumno', ['COM'])).toBe(false);
    expect(usaMensajes('operacion', ['COM'])).toBe(false);
  });

  it('el aviso de un mensaje abre la conversación; el de la movilidad, el mapa', () => {
    expect(rutaDeAviso('mensajes', 12, 'familia', ['COM'])).toEqual({ tipo: 'conversacion', id: 12 });
    expect(rutaDeAviso('mensajes', undefined, 'docente', ['COM'])).toEqual({ tipo: 'mensajes' });
    expect(rutaDeAviso('mensajes', 12, 'alumno', ['COM'])).toEqual({ tipo: 'pestana', pestana: 'inicio' });
    expect(rutaDeAviso('movilidad', undefined, 'familia', ['MOV'])).toEqual({ tipo: 'servicio', clave: 'movilidad' });
    expect(rutaDeAviso('movilidad', undefined, 'docente', ['MOV'])).toEqual({ tipo: 'pestana', pestana: 'inicio' });
    expect(rutaDeAviso('pagos', undefined, 'familia', ['PAG'])).toEqual({ tipo: 'pestana', pestana: 'pagos' });
  });

  it('presenta los contactos y arma el destinatario (al docente se le nombra)', () => {
    expect(etiquetaContacto({ rol: 'docente', user_id: 5, nombre: 'Ana Ruiz', curso: 'Matemática, Ciencia' })).toEqual({ titulo: 'Ana Ruiz', detalle: 'Docente · Matemática, Ciencia' });
    expect(etiquetaContacto({ rol: 'tutor', user_id: 6, nombre: 'Luis Paz' }).detalle).toBe('Tutor(a) de la sección');
    expect(destinatario({ rol: 'docente', user_id: 5, nombre: 'Ana' })).toEqual({ rol: 'docente', con: 5 });
    expect(destinatario({ rol: 'tutor', user_id: 6, nombre: 'Luis' })).toEqual({ rol: 'tutor' });
  });

  it('suma los no leídos, describe el horario y la última línea de la bandeja', () => {
    expect(totalSinLeer([{ sin_leer: 2 }, { sin_leer: 0 }, { sin_leer: 1 }])).toBe(3);
    expect(totalSinLeer(null)).toBe(0);
    expect(horarioTexto({ desde: '07:30', hasta: '16:00', dias: [1, 2, 3, 4, 5] })).toBe('lun a vie, 7:30 a 16:00');
    expect(horarioTexto({ desde: '08:00', hasta: '13:00', dias: [1, 3, 5] })).toBe('lun, mié, vie, 8:00 a 13:00');
    expect(vistaPrevia({ ultimo: 'Gracias,\nprofe', ultimo_mio: true })).toBe('Tú: Gracias, profe');
    expect(vistaPrevia({ ultimo: null, ultimo_mio: false })).toBe('Sin mensajes');
  });

  it('agrupa por día de entrega y marca el estado de los mensajes propios', () => {
    const hoy = new Date('2027-04-08T09:00:00-05:00');
    const grupos = agruparPorDia([
      mensaje({ id: 1 }),
      mensaje({ id: 2, mio: true, created_at: '2027-04-07 21:30:00-05', entregar_at: '2027-04-08 07:30:00-05' }),
      mensaje({ id: 3, created_at: '2027-04-08 08:10:00-05', entregar_at: '2027-04-08 08:10:00-05' }),
    ], hoy);
    expect(grupos.map((g) => [g.dia, g.mensajes.map((m) => m.id)])).toEqual([['Ayer', [1, 2]], ['Hoy', [3]]]);
    expect(estadoMensaje(mensaje({ mio: false }))).toBeNull();
    expect(estadoMensaje(mensaje({ mio: true, leido: true }))).toBe('Leído');
    expect(estadoMensaje(mensaje({ mio: true }))).toBe('Enviado');
    expect(estadoMensaje(mensaje({ mio: true, programado: true }))).toMatch(/^Se entrega /);
  });

  it('valida el mensaje nuevo', () => {
    const c = { rol: 'tutor' as const, user_id: 1, nombre: 'Luis' };
    expect(errorNuevoMensaje({ contacto: null, asunto: 'x', mensaje: 'y' })).toBe('Elige con quién quieres conversar.');
    expect(errorNuevoMensaje({ contacto: c, asunto: ' ', mensaje: 'y' })).toBe('Escribe el asunto.');
    expect(errorNuevoMensaje({ contacto: c, asunto: 'x', mensaje: '' })).toBe('Escribe el mensaje.');
    expect(errorNuevoMensaje({ contacto: c, asunto: 'x', mensaje: 'y' })).toBeNull();
  });
});

describe('mapa de la movilidad (S38)', () => {
  const unidad = { latitud: -12.135, longitud: -77.03 };
  const paradero = { latitud: -12.121, longitud: -77.03 };

  it('proyecta con Mercator: el origen cae en el centro del mundo', () => {
    expect(aPixel({ latitud: 0, longitud: 0 }, 0)).toEqual({ x: 128, y: 128 });
    const p = aPixel({ latitud: 0, longitud: 180 }, 1);
    expect(p.x).toBe(512);
  });

  it('elige el mayor zoom en que la unidad y el paradero caben con margen', () => {
    const z = zoomPara([unidad, paradero], 340, 220);
    expect(z).toBeGreaterThanOrEqual(13);
    expect(z).toBeLessThanOrEqual(15);
    expect(zoomPara([paradero], 340, 220)).toBe(16);
  });

  it('cubre el recuadro con mosaicos y ubica los puntos dentro', () => {
    const v = vistaMapa([unidad, paradero], 340, 220)!;
    expect(v.mosaicos.length).toBeGreaterThanOrEqual(4);
    expect(v.mosaicos[0]!.url).toMatch(/^https:\/\/tile\.openstreetmap\.org\/\d+\/\d+\/\d+\.png$/);
    // Los mosaicos cubren todo el recuadro.
    expect(Math.min(...v.mosaicos.map((m) => m.izquierda))).toBeLessThanOrEqual(0);
    expect(Math.max(...v.mosaicos.map((m) => m.izquierda + TAMANO_MOSAICO))).toBeGreaterThanOrEqual(340);
    for (const p of [unidad, paradero]) {
      const q = v.ubicar(p);
      expect(q.izquierda).toBeGreaterThanOrEqual(40 - 1);
      expect(q.izquierda).toBeLessThanOrEqual(300 + 1);
      expect(q.arriba).toBeGreaterThanOrEqual(40 - 1);
      expect(q.arriba).toBeLessThanOrEqual(180 + 1);
    }
    // El paradero (más al norte) queda más arriba que la unidad.
    expect(v.ubicar(paradero).arriba).toBeLessThan(v.ubicar(unidad).arriba);
    expect(vistaMapa([], 340, 220)).toBeNull();
    expect(vistaMapa([unidad], 340, 220, 'https://mapas.ejemplo/{z}/{x}/{y}.png')!.mosaicos[0]!.url).toMatch(/^https:\/\/mapas\.ejemplo\/16\//);
  });

  it('reduce el camino sin perder el primer ni el último punto', () => {
    const trazo = Array.from({ length: 40 }, (_, i) => [-12.14 + i * 0.0005, -77.03] as [number, number]);
    const r = reducirTrazo(trazo, 10);
    expect(r).toHaveLength(10);
    expect(r[0]).toEqual({ latitud: -12.14, longitud: -77.03 });
    expect(r[9]!.latitud).toBeCloseTo(-12.14 + 39 * 0.0005);
    expect(reducirTrazo([[1, 2]])).toEqual([{ latitud: 1, longitud: 2 }]);
  });

  it('describe la llegada y avisa cuando la señal es vieja', () => {
    expect(textoLlegada(100, 1)).toBe('Está llegando a tu paradero');
    expect(textoLlegada(900, 1)).toBe('Llega en menos de 2 min');
    expect(textoLlegada(2000, 6)).toBe('Llega en unos 6 min');
    expect(textoLlegada(null, null)).toBe('En camino');
    const ahora = new Date('2027-04-08T07:10:00-05:00');
    expect(senalVieja('2027-04-08 12:09:00+00', ahora)).toBe(false);
    expect(senalVieja('2027-04-08 12:05:00+00', ahora)).toBe(true);
    expect(senalVieja(null, ahora)).toBe(true);
  });
});

describe('inicio de operación (S38)', () => {
  it('cada rol ve sus botones grandes según los módulos encendidos', () => {
    expect(funcionesOperacion(['porteria'], ['CAL', 'POR']).map((f) => f.clave)).toEqual(['puerta', 'porteria']);
    expect(funcionesOperacion(['porteria'], ['CAL']).map((f) => f.clave)).toEqual(['puerta']);
    expect(funcionesOperacion(['conductor'], ['MOV']).map((f) => f.clave)).toEqual(['recorrido']);
    expect(funcionesOperacion(['auxiliar'], ['CAL']).map((f) => f.clave)).toEqual(['puerta', 'asistencia']);
    expect(funcionesOperacion(['enfermeria'], []).map((f) => f.clave)).toEqual(['topico']);
    expect(funcionesOperacion(['nutricionista'], ['COD']).map((f) => f.titulo)).toEqual(['Pase de comedor']);
  });

  it('la barra de conexión dice siempre lo que falta enviar', () => {
    expect(textoConexion(true, 0, false)).toEqual({ texto: 'En línea · nada por enviar', tono: 'bien' });
    expect(textoConexion(false, 3, false)).toEqual({ texto: 'Sin conexión · 3 registros por enviar', tono: 'atencion' });
    expect(textoConexion(true, 1, true)).toEqual({ texto: 'En línea · enviando 1 registro…', tono: 'atencion' });
  });
});
