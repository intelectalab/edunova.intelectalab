import { Icono } from '@/componentes/base';
import type { SeccionCasos, SeccionPasos, SeccionRetos } from '@/lib/landing';
import { Encabezado } from './Encabezado';

/**
 * EDUN-248 · Retos de la dirección escolar como un cuadro de antes y después: cada fila es un
 * reto, con lo que pasa hoy y lo que cambia con Edunova. En el celular cada fila se apila.
 */
export function Retos({ datos }: { datos: SeccionRetos }) {
  const tarjetas = datos.tarjetas.filter((t) => t.visible);
  if (tarjetas.length === 0) return null;
  return (
    <section aria-labelledby="titulo-retos" className="w-full py-20 bg-background">
      <div className="max-w-7xl mx-auto px-margin-mobile md:px-margin">
        <Encabezado id="titulo-retos" insignia={datos.insignia} titulo={datos.titulo} descripcion={datos.descripcion} />
        <div aria-hidden="true" className="hidden md:grid grid-cols-12 gap-space-xl pb-space-sm border-b-2 border-primary font-label-lg text-label-lg">
          <span className="col-span-4" />
          <span className="col-span-4 text-secondary">{datos.etiqueta_dolor}</span>
          <span className="col-span-4 text-primary">{datos.etiqueta_solucion}</span>
        </div>
        <ul>
          {tarjetas.map((t) => (
            <li key={t.titulo} className="grid grid-cols-1 md:grid-cols-12 gap-space-sm md:gap-space-xl py-space-lg border-b border-surface-container-high">
              <div className="md:col-span-4 flex items-start gap-space-md">
                <span className="w-10 h-10 shrink-0 rounded-lg bg-surface-container text-primary flex items-center justify-center">
                  <Icono nombre={t.icono} />
                </span>
                <h3 className="font-headline-sm text-headline-sm text-primary pt-1.5">{t.titulo}</h3>
              </div>
              <p className="md:col-span-4 font-body-md text-body-md text-secondary md:pt-1.5">
                <span className="md:sr-only font-label-md text-label-md text-secondary block">{datos.etiqueta_dolor}</span>
                {t.dolor}
              </p>
              <p className="md:col-span-4 font-body-md text-body-md text-on-surface md:pt-1.5 flex gap-space-sm">
                <Icono nombre="check_circle" tamano="sm" className="text-accion mt-1 shrink-0" />
                <span>
                  <span className="md:sr-only font-label-md text-label-md text-accion block">{datos.etiqueta_solucion}</span>
                  {t.solucion}
                </span>
              </p>
            </li>
          ))}
        </ul>
      </div>
    </section>
  );
}

/**
 * EDUN-248 · Implementación en pasos (es una secuencia, por eso van numerados), unidos por un
 * hilo punteado. En celular se apilan sin la barra conectora.
 */
export function Pasos({ datos }: { datos: SeccionPasos }) {
  const pasos = datos.pasos.filter((p) => p.visible);
  if (pasos.length === 0) return null;
  return (
    <section aria-labelledby="titulo-pasos" className="w-full py-20 bg-surface-container-low">
      <div className="max-w-7xl mx-auto px-margin-mobile md:px-margin">
        <Encabezado id="titulo-pasos" insignia={datos.insignia} titulo={datos.titulo} descripcion={datos.descripcion} />
        <ol className="relative grid grid-cols-1 lg:grid-cols-4 gap-space-xl">
          <span
            data-conector
            aria-hidden="true"
            className="hidden lg:block absolute top-5 left-5 right-[12.5%] h-0.5 bg-[repeating-linear-gradient(to_right,#9fb4cc_0_6px,transparent_6px_11px)]"
          />
          {pasos.map((p, i) => {
            const extremo = i === 0 || i === pasos.length - 1;
            return (
              <li key={p.titulo} className="relative flex flex-col gap-space-sm">
                <span
                  className={`relative w-10 h-10 rounded-full flex items-center justify-center font-title-lg text-title-lg font-semibold ${
                    extremo ? 'bg-primary text-on-primary' : 'bg-surface-container-lowest text-primary border-2 border-primary'
                  }`}
                >
                  {i + 1}
                  {extremo && <span aria-hidden="true" className="absolute -right-0.5 -top-0.5 w-3 h-3 rounded-full bg-lima border-2 border-surface-container-low" />}
                </span>
                <h3 className="font-headline-sm text-headline-sm text-primary mt-space-sm">{p.titulo}</h3>
                <p className="font-body-md text-body-md text-secondary">{p.descripcion}</p>
                {p.nota && <span className="font-label-md text-label-md text-accion">{p.nota}</span>}
              </li>
            );
          })}
        </ol>
      </div>
    </section>
  );
}

/** EDUN-248 · Casos de uso por tamaño de colegio. */
export function CasosUso({ datos }: { datos: SeccionCasos }) {
  const tarjetas = datos.tarjetas.filter((t) => t.visible);
  if (tarjetas.length === 0) return null;
  return (
    <section id="para-colegios" aria-labelledby="titulo-casos" className="w-full py-20 bg-background scroll-mt-28">
      <div className="max-w-7xl mx-auto px-margin-mobile md:px-margin">
        <Encabezado id="titulo-casos" insignia={datos.insignia} titulo={datos.titulo} descripcion={datos.descripcion} />
        <ul className="grid grid-cols-1 md:grid-cols-2 gap-space-lg">
          {tarjetas.map((t) => (
            <li key={t.titulo} className="bg-surface-container-lowest rounded-2xl border border-surface-container-high p-space-xl flex flex-col gap-space-md">
              <div className="flex items-center justify-between gap-space-md">
                <span className="w-11 h-11 rounded-lg bg-surface-container text-primary flex items-center justify-center">
                  <Icono nombre={t.icono} />
                </span>
                <span className="font-label-lg text-label-lg text-secondary">{t.rango}</span>
              </div>
              <h3 className="font-headline-md text-headline-md text-primary">{t.titulo}</h3>
              <p className="font-body-md text-body-md text-secondary">{t.descripcion}</p>
              <ul className="flex flex-col gap-space-sm">
                {t.beneficios.map((b) => (
                  <li key={b} className="flex items-start gap-space-sm font-body-md text-body-md text-on-surface">
                    <Icono nombre="check" tamano="sm" className="text-accion mt-1" />
                    {b}
                  </li>
                ))}
              </ul>
              {(t.modulos || t.nota) && (
                <div className="mt-auto pt-space-md border-t border-surface-container flex flex-wrap justify-between gap-space-sm font-label-md text-label-md">
                  {t.modulos && <span className="text-secondary">{t.modulos}</span>}
                  {t.nota && <span className="text-accion">{t.nota}</span>}
                </div>
              )}
            </li>
          ))}
        </ul>
      </div>
    </section>
  );
}
