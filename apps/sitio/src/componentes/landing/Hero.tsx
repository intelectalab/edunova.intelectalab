import { Icono } from '@/componentes/base';
import { landing } from '@/contenido/provisional';
import type { Hero as DatosHero } from '@/lib/landing';

/**
 * Agenda de un día en un colegio de ejemplo: de la puerta a la casa, cada momento queda
 * registrado y la familia lo ve en la noche. Es decorativa (el texto para lectores de
 * pantalla va aparte, en landing.mockupDescripcion).
 */
function AgendaDia() {
  const a = landing.agenda;
  return (
    <div aria-hidden="true" className="relative">
      <div className="relative rounded-2xl bg-surface-container-lowest border border-surface-container-high shadow-[0_24px_48px_-24px_rgba(10,50,87,0.35)] overflow-hidden">
        <div className="flex items-baseline justify-between gap-space-md px-space-lg pt-space-lg pb-space-md border-b border-surface-container">
          <span className="font-headline-sm text-headline-sm text-primary">{a.dia}</span>
          <span className="font-label-md text-label-md text-secondary truncate">{a.colegio}</span>
        </div>
        <ol className="relative px-space-lg py-space-md">
          <span className="absolute left-[calc(7.25rem-2px)] top-8 bottom-8 w-0.5 bg-[repeating-linear-gradient(to_bottom,#c4d3e6_0_5px,transparent_5px_9px)]" />
          {a.momentos.map((m, i) => {
            const extremo = i === 0 || i === a.momentos.length - 1;
            const actual = i === a.actual;
            return (
              <li key={m.hora} className={`relative grid grid-cols-[4.25rem_1fr] items-start gap-x-space-lg py-2.5 ${actual ? '-mx-space-sm px-space-sm rounded-lg bg-surface-container-low' : ''}`}>
                <span className="font-title-lg text-title-lg text-primary tabular-nums text-right pt-0.5">{m.hora}</span>
                <span className="relative pl-space-md">
                  <span
                    className={`absolute -left-[7px] top-[0.55rem] w-3 h-3 rounded-full border-2 ${
                      extremo ? 'bg-lima border-lima' : actual ? 'bg-primary border-primary' : 'bg-surface-container-lowest border-[#9fb4cc]'
                    }`}
                  />
                  <span className="flex items-center gap-space-sm">
                    <span className="font-label-md text-label-md text-secondary">{m.area}</span>
                    {actual && <span className="px-2 py-0.5 rounded-full bg-primary text-on-primary font-label-sm text-label-sm">{a.ahora}</span>}
                  </span>
                  <span className="block font-body-md text-body-md text-on-surface leading-snug">{m.texto}</span>
                </span>
              </li>
            );
          })}
        </ol>
      </div>
    </div>
  );
}

/** EDUN-242 · Hero de la landing: mensaje y conversión a la izquierda, el día del colegio a la derecha. */
export function Hero({ datos }: { datos: DatosHero }) {
  return (
    <section aria-labelledby="titulo-hero" className="relative w-full bg-background overflow-hidden pt-space-2xl pb-16 lg:pb-24">
      <div className="max-w-7xl mx-auto px-margin-mobile md:px-margin">
        <div className="grid grid-cols-1 lg:grid-cols-12 gap-space-2xl items-center">
          <div className="lg:col-span-6 flex flex-col gap-space-lg z-10 min-w-0">
            <p className="flex items-center gap-space-sm font-label-lg text-label-lg text-secondary">
              <span aria-hidden="true" className="w-2 h-2 rounded-full bg-lima" />
              {datos.insignia}
            </p>
            <h1 id="titulo-hero" className="font-headline-lg-mobile text-[2.25rem] leading-[1.1] sm:font-display-lg sm:text-[3.75rem] sm:leading-[1.05] text-primary font-semibold tracking-tight break-words max-w-[14ch]">
              {datos.titulo}
            </h1>
            <p className="font-body-lg text-body-lg text-secondary max-w-[46ch]">{datos.subtitulo}</p>
            <div className="flex flex-wrap items-center gap-space-md pt-space-xs">
              <a href="#demo" className="h-12 px-space-lg rounded-lg bg-accion hover:bg-accion-hover text-accion-texto font-label-lg text-label-lg shadow-sm flex items-center gap-space-sm">
                <Icono nombre="event_available" />
                <span>{datos.cta_principal}</span>
              </a>
              {datos.cta_secundario && (
                <a href="#videos" className="h-12 px-space-md rounded-lg text-primary font-label-lg text-label-lg hover:bg-surface-container flex items-center gap-space-sm">
                  <Icono nombre="play_circle" />
                  <span>{datos.cta_secundario}</span>
                </a>
              )}
            </div>
            {datos.sellos && <p className="pt-space-md border-t border-surface-container font-label-md text-label-md text-secondary max-w-[52ch]">{datos.sellos}</p>}
          </div>
          <div className="lg:col-span-6 relative min-w-0">
            <AgendaDia />
          </div>
        </div>
      </div>
      <span className="sr-only">{landing.mockupDescripcion}</span>
    </section>
  );
}
