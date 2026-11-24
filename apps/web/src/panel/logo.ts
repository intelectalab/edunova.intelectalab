// Logo de Edunova: se muestra donde el colegio aún no subió el suyo (menú, ingreso, vista previa de la app).
// Es el mismo dibujo que usa la app (ícono y cabecera); ver apps/movil/assets.
import logoEdunova from '../recursos/logo-edunova.svg';

export const LOGO_EDUNOVA: string = logoEdunova;

/** Logo del colegio si lo subió; si no, el de Edunova. */
export function logoDe(logoColegio: string | null | undefined): { src: string; propio: boolean } {
  return logoColegio ? { src: logoColegio, propio: true } : { src: LOGO_EDUNOVA, propio: false };
}
