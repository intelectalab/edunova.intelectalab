import { render, screen, within } from '@testing-library/react';
import userEvent from '@testing-library/user-event';
import { afterEach, beforeEach, describe, expect, it, vi } from 'vitest';
import App from '../App';
import { bannerVigente, cuerpoVista, mover, serviciosVisibles, type VistaApp } from './vistaAppLogica';

// Configuración → Vista de la app: el colegio decide cómo se ve la app de la familia.

const COLEGIO = {
  id: 1,
  nombre: 'IEP San Martín de Porres',
  slug: 'smp',
  roles: ['director'],
  permisos: ['adm.configuracion.ver', 'adm.configuracion.editar'],
  modulos: ['PLA', 'SEG', 'ADM', 'MOV', 'DOC'],
  aula_opcion: 'medida',
  estado: 'activo',
  marca: { color_primario: '#1d4ed8', tiene_logo: false },
};
const SESION = { usuario: { id: 9, nombres: 'Marta', apellidos: 'Directora', email: 'marta@colegio.pe' }, colegios: [COLEGIO], colegio_activo: COLEGIO, debe_elegir_colegio: false, roles_plataforma: [], dos_pasos: 'ok' };
const VISTA: VistaApp = {
  bienvenida: null,
  tarjetas: ['pension', 'asistencia', 'notas', 'tareas', 'comunicado', 'banner', 'servicios'].map((clave) => ({ clave, visible: true })) as VistaApp['tarjetas'],
  servicios_ocultos: [],
  banner: { activo: false, titulo: null, texto: null, enlace: null, texto_enlace: null, desde: null, hasta: null, tiene_imagen: false },
  version: 0,
};

function respuesta(estado: number, cuerpo: unknown) {
  return Promise.resolve(new Response(JSON.stringify(cuerpo), { status: estado, headers: { 'Content-Type': 'application/json' } }));
}
let llamadas: { url: string; init?: RequestInit }[] = [];
function simularApi(rutas: Record<string, (init?: RequestInit) => Promise<Response>>) {
  llamadas = [];
  vi.stubGlobal('fetch', (url: string, init?: RequestInit) => {
    llamadas.push({ url, init });
    const clave = `${init?.method ?? 'GET'} ${new URL(url).pathname.replace(/^\/api\/v1/, '')}`;
    return rutas[clave] ? rutas[clave](init) : respuesta(404, { message: `No existe ${clave}` });
  });
}

beforeEach(() => {
  localStorage.clear();
  window.history.replaceState(null, '', '/');
});
afterEach(() => vi.unstubAllGlobals());

describe('reglas de la vista de la app', () => {
  it('ordena, filtra servicios por módulo y decide si el anuncio se ve hoy', () => {
    expect(mover(['a', 'b', 'c'], 0, 1)).toEqual(['b', 'a', 'c']);
    expect(mover(['a', 'b'], 0, -1)).toEqual(['a', 'b']);
    expect(serviciosVisibles(['tramites'], ['MOV', 'DOC']).map((s) => s.clave)).toEqual(['movilidad', 'autorizaciones']);
    const b = { ...VISTA.banner, activo: true, titulo: 'Feria' };
    expect(bannerVigente(b, '2026-11-24')).toBe(true);
    expect(bannerVigente({ ...b, desde: '2026-11-25' }, '2026-11-24')).toBe(false);
    expect(bannerVigente({ ...b, titulo: null }, '2026-11-24')).toBe(false);
    expect(cuerpoVista({ ...VISTA, bienvenida: '  ' }).bienvenida).toBeNull();
    expect(cuerpoVista(VISTA).banner).not.toHaveProperty('tiene_imagen');
  });
});

describe('Vista de la app', () => {
  it('el director oculta notas, sube el comunicado, apaga un servicio, publica un anuncio y lo ve en la vista previa', async () => {
    simularApi({
      'POST /auth/ingresar': () => respuesta(200, { ...SESION, token: 't1' }),
      'GET /institucion': () => respuesta(200, { nombre: COLEGIO.nombre, tiene_logo: false, servicios: [], color_primario: '#1d4ed8' }),
      'GET /institucion/app': () => respuesta(200, VISTA),
      'PUT /institucion/app': (init) => respuesta(200, { ...VISTA, ...JSON.parse(String(init?.body)), version: 1, banner: { ...JSON.parse(String(init?.body)).banner, tiene_imagen: false } }),
    });
    window.location.hash = '#/configuracion';
    render(<App />);
    const u = userEvent.setup();
    await u.type(screen.getByLabelText('DNI o correo'), 'marta@colegio.pe');
    await u.type(screen.getByLabelText('Contraseña'), 'secreta');
    await u.click(screen.getByRole('button', { name: 'Ingresar' }));

    await u.click(await screen.findByRole('tab', { name: 'Vista de la app' }));
    await u.click(await screen.findByLabelText('Mostrar Notas recientes'));
    for (let i = 0; i < 4; i++) await u.click(screen.getByRole('button', { name: 'Subir Comunicado importante' }));
    await u.click(screen.getByLabelText('Mostrar Trámites'));
    await u.type(screen.getByLabelText('Mensaje de bienvenida'), '¡Bienvenidos!');
    await u.click(screen.getByLabelText('Mostrar el anuncio'));
    await u.type(screen.getByLabelText('Título'), 'Feria de ciencias');

    const previa = screen.getByRole('complementary', { name: 'Vista previa de la app' });
    expect(within(previa).getByText('Feria de ciencias')).toBeInTheDocument();
    expect(within(previa).getByText('¡Bienvenidos!')).toBeInTheDocument();
    expect(within(previa).queryByText('Notas recientes')).toBeNull();
    expect(within(previa).queryByText('Trámites')).toBeNull();
    expect(screen.getByLabelText('Mostrar Ficha de salud')).toBeDisabled(); // Módulo SAL apagado.

    await u.click(screen.getByRole('button', { name: 'Guardar vista de la app' }));
    expect(await screen.findByText(/Vista guardada/)).toBeInTheDocument();
    const put = llamadas.find((l) => l.init?.method === 'PUT');
    const cuerpo = JSON.parse(String(put?.init?.body));
    expect(cuerpo.tarjetas.map((t: { clave: string }) => t.clave).slice(0, 2)).toEqual(['comunicado', 'pension']);
    expect(cuerpo.tarjetas.find((t: { clave: string }) => t.clave === 'notas').visible).toBe(false);
    expect(cuerpo.servicios_ocultos).toEqual(['tramites']);
    expect(cuerpo.banner).toMatchObject({ activo: true, titulo: 'Feria de ciencias' });
    expect(cuerpo.bienvenida).toBe('¡Bienvenidos!');
  });
});
