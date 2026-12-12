import { NextResponse, type NextRequest } from 'next/server';
import { COOKIE_CMS, llamarApi } from '@/lib/sesionCms';
import { origenPublico } from '@/lib/origen';

/**
 * Ingreso único al Panel CMS: la consola de Edunova (web de gestión) abre /cms/entrar?pase=…
 * con un pase de un solo uso que dura un minuto. Aquí se canjea por una sesión del CMS (la
 * misma cookie httpOnly del ingreso con contraseña) y se entra al panel. Si el pase no sirve,
 * se muestra el ingreso del CMS con el aviso.
 */
export async function GET(request: NextRequest) {
  const pase = request.nextUrl.searchParams.get('pase') ?? '';
  const destino = (ruta: string) => NextResponse.redirect(new URL(ruta, origenPublico(request)), 303);

  if (!/^[A-Za-z0-9]{48}$/.test(pase)) return destino('/cms/ingresar?pase=vencido');
  let token: string | undefined;
  try {
    const r = await llamarApi('/auth/pase-cms/canjear', { metodo: 'POST', cuerpo: { pase } });
    if (r.ok) token = ((await r.json()) as { token?: string }).token;
  } catch {
    token = undefined;
  }
  if (!token) return destino('/cms/ingresar?pase=vencido');

  const respuesta = destino('/cms');
  respuesta.cookies.set(COOKIE_CMS, token, {
    httpOnly: true,
    sameSite: 'lax',
    secure: process.env.NODE_ENV === 'production',
    path: '/cms',
    maxAge: 60 * 60 * 12,
  });
  // El pase viaja en la dirección: que no se filtre a otros sitios por el Referer.
  respuesta.headers.set('Referrer-Policy', 'no-referrer');
  return respuesta;
}
