import type { NextRequest } from 'next/server';

/**
 * Origen público de la petición. Detrás de un proxy (nginx), request.url trae la dirección
 * interna del servidor (127.0.0.1:puerto); el dominio real llega en Host y X-Forwarded-Proto.
 */
export function origenPublico(request: NextRequest): string {
  const host = request.headers.get('x-forwarded-host') ?? request.headers.get('host');
  const proto = request.headers.get('x-forwarded-proto') ?? request.nextUrl.protocol.replace(':', '');
  return host ? `${proto}://${host}` : request.nextUrl.origin;
}
