'use client';

import { useId, useState } from 'react';
import { Icono } from '@/componentes/base';
import type { ModuloWeb, SeccionModulos } from '@/lib/landing';

/** Imagen del módulo (si no tiene, la tarjeta muestra solo su ícono). */
function ImagenModulo({ modulo }: { modulo: ModuloWeb }) {
  if (modulo.imagen) {
    return (
      // eslint-disable-next-line @next/next/no-img-element -- imágenes de la Biblioteca de medios (EDUN-237), dominio variable
      <img
        src={modulo.imagen.url}
        alt={modulo.imagen.alt ?? ''}
        width={modulo.imagen.ancho ?? 1200}
        height={modulo.imagen.alto ?? 800}
        loading="lazy"
        className="w-full h-44 object-cover"
      />
    );
  }
  return null;
}

function Tarjeta({ modulo }: { modulo: ModuloWeb }) {
  return (
    <a
      href={`/funcionalidades#modulo-${modulo.clave}`}
      className="group w-full bg-surface-container-lowest rounded-2xl border border-surface-container-high hover:border-primary transition-colors flex flex-col overflow-hidden focus-visible:outline focus-visible:outline-2 focus-visible:outline-offset-2 focus-visible:outline-primary"
    >
      {modulo.imagen && (
        <span className="border-b border-surface-container">
          <ImagenModulo modulo={modulo} />
        </span>
      )}
      <span className="p-space-lg flex flex-col gap-space-sm flex-1">
        {!modulo.imagen && (
          <span aria-hidden="true" className="w-11 h-11 rounded-lg bg-surface-container text-primary flex items-center justify-center mb-space-xs">
            <Icono nombre={modulo.icono} />
          </span>
        )}
        <span className="font-title-lg text-title-lg text-primary">{modulo.nombre}</span>
        <span className="font-body-md text-body-md text-secondary">{modulo.descripcion}</span>
        {modulo.etiqueta && (
          <span className="mt-auto pt-space-sm flex items-center gap-space-xs font-label-md text-label-md text-accion">
            {modulo.etiqueta}
            <Icono nombre="arrow_forward" tamano="sm" />
          </span>
        )}
      </span>
    </a>
  );
}

/**
 * EDUN-251 · Grid de los 6 módulos principales y catálogo desplegable con el resto,
 * en el orden publicado en el CMS. El botón cuenta los módulos visibles.
 */
export function Modulos({ seccion, modulos }: { seccion: SeccionModulos; modulos: ModuloWeb[] }) {
  const [abierto, setAbierto] = useState(false);
  const idCatalogo = useId();
  const grid = modulos.filter((m) => m.en_grid).slice(0, 6);
  const resto = modulos.filter((m) => !grid.includes(m));
  const textoVer = seccion.boton_ver.replace('{n}', String(modulos.length));

  return (
    <section id="funcionalidades" aria-labelledby="titulo-modulos" className="w-full py-20 bg-surface-container-low scroll-mt-28">
      <div className="max-w-7xl mx-auto px-margin-mobile md:px-margin">
        <div className="flex flex-col md:flex-row md:items-end justify-between mb-space-xl gap-space-md">
          <div>
            <p className="font-label-lg text-label-lg text-secondary">{seccion.insignia}</p>
            <h2 id="titulo-modulos" className="font-headline-lg-mobile text-headline-lg-mobile md:font-headline-lg md:text-[2.5rem] md:leading-[1.15] font-semibold text-primary mt-2 max-w-[22ch]">
              {seccion.titulo}
            </h2>
          </div>
          {seccion.descripcion && <p className="font-body-md text-body-md text-secondary max-w-md">{seccion.descripcion}</p>}
        </div>

        <ul className="grid grid-cols-1 md:grid-cols-2 lg:grid-cols-3 gap-space-lg">
          {grid.map((m) => (
            <li key={m.clave} className="flex">
              <Tarjeta modulo={m} />
            </li>
          ))}
        </ul>

        {resto.length > 0 && (
          <div className="mt-space-xl flex flex-col items-center gap-space-lg">
            <button
              type="button"
              aria-expanded={abierto}
              aria-controls={idCatalogo}
              onClick={() => setAbierto((a) => !a)}
              className="inline-flex items-center gap-space-xs px-space-lg h-11 rounded-lg bg-surface-container-lowest border border-outline-variant text-primary font-label-lg text-label-lg hover:bg-surface-container focus-visible:outline focus-visible:outline-2 focus-visible:outline-primary"
            >
              <span>{abierto ? seccion.boton_ocultar : textoVer}</span>
              <Icono nombre={abierto ? 'expand_less' : 'expand_more'} />
            </button>
            <ul id={idCatalogo} className={`w-full grid-cols-1 sm:grid-cols-2 lg:grid-cols-4 gap-space-md ${abierto ? 'grid' : 'hidden'}`}>
              {resto.map((m) => (
                <li key={m.clave}>
                  <a
                    href={`/funcionalidades#modulo-${m.clave}`}
                    className="h-full bg-surface-container-lowest rounded-xl border border-surface-container-high p-space-md flex gap-space-sm hover:border-primary focus-visible:outline focus-visible:outline-2 focus-visible:outline-primary"
                  >
                    <Icono nombre={m.icono} tamano="lg" className="text-primary shrink-0" />
                    <span className="flex flex-col gap-1">
                      <span className="font-title-md text-title-md text-primary">{m.nombre}</span>
                      <span className="font-body-sm text-body-sm text-secondary">{m.descripcion}</span>
                    </span>
                  </a>
                </li>
              ))}
            </ul>
          </div>
        )}
      </div>
    </section>
  );
}
