/**
 * Encabezado común de las secciones de la landing: la insignia del CMS como una línea corta
 * (sin píldora ni mayúsculas), el H2 y la descripción.
 */
export function Encabezado({ id, insignia, titulo, descripcion, centrado = false }: { id: string; insignia?: string | null; titulo: string; descripcion?: string | null; centrado?: boolean }) {
  return (
    <div className={`flex flex-col gap-space-sm mb-space-xl ${centrado ? 'items-center text-center' : ''}`}>
      {insignia && <p className="font-label-lg text-label-lg text-secondary">{insignia}</p>}
      <h2 id={id} className="font-headline-lg-mobile text-headline-lg-mobile md:font-headline-lg md:text-[2.5rem] md:leading-[1.15] font-semibold text-primary max-w-[22ch]">
        {titulo}
      </h2>
      {descripcion && <p className={`font-body-lg text-body-lg text-secondary ${centrado ? 'max-w-2xl' : 'max-w-3xl'}`}>{descripcion}</p>}
    </div>
  );
}
