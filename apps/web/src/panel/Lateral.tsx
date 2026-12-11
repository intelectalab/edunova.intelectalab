import { useEffect, useMemo, useRef, useState, type ReactNode } from 'react';
import type { Colegio } from '../sesion/contexto';
import { estadoCalendario, hoyIso, type Calendario } from './calendario';
import { NOMBRE_ROL } from './utilidades';

// Barra lateral de la web de gestión: el colegio y su calendario escolar arriba, un buscador para ir directo a una
// pantalla y los grupos del menú plegables (abierto el de la pantalla actual).

export type Opcion = { ruta: string; nombre: string; grupo: string };

/** Íconos de trazo (20 px) por grupo del menú. */
const ICONOS: Record<string, ReactNode> = {
  Principal: <path d="M4 10.5 12 4l8 6.5V20a1 1 0 0 1-1 1h-5v-6h-4v6H5a1 1 0 0 1-1-1z" />,
  Institución: <path d="M3 21h18M5 21V9l7-5 7 5v12M9 21v-6h6v6M9 11h.01M15 11h.01" />,
  Académico: <path d="M4 5.5A1.5 1.5 0 0 1 5.5 4H11v16H5.5A1.5 1.5 0 0 1 4 18.5zM20 5.5A1.5 1.5 0 0 0 18.5 4H13v16h5.5a1.5 1.5 0 0 0 1.5-1.5z" />,
  Matrícula: <path d="M8 4h8v3H8zM6 5.5H5a1 1 0 0 0-1 1V20a1 1 0 0 0 1 1h14a1 1 0 0 0 1-1V6.5a1 1 0 0 0-1-1h-1M8 12h8M8 16h5" />,
  Pagos: <path d="M3 7h18v10H3zM12 14.5a2.5 2.5 0 1 0 0-5 2.5 2.5 0 0 0 0 5zM6 10v.01M18 14v.01" />,
  Comunicación: <path d="M4 5h16v11H9l-5 4zM8 9h8M8 12h5" />,
  Documentos: <path d="M6 3h8l4 4v14H6zM14 3v4h4M9 12h6M9 16h6" />,
  Servicios: <path d="M5 16V7a3 3 0 0 1 3-3h8a3 3 0 0 1 3 3v9M5 16h14v2H5zM7 18v2M17 18v2M5 11h14M8 14h.01M16 14h.01" />,
  'Aula virtual': <path d="M3 5h18v11H3zM8 20h8M12 16v4" />,
  Familia: <path d="M9 11a3 3 0 1 0 0-6 3 3 0 0 0 0 6zM17 11a2.5 2.5 0 1 0 0-5 2.5 2.5 0 0 0 0 5zM3 20c0-3.3 2.7-6 6-6s6 2.7 6 6M15 14.2c.6-.1 1.3-.2 2-.2 2.8 0 5 2.2 5 5" />,
  Cuenta: <path d="M12 12a4 4 0 1 0 0-8 4 4 0 0 0 0 8zM4 21c0-4.4 3.6-8 8-8s8 3.6 8 8" />,
};

export function Icono({ grupo }: { grupo: string }) {
  return (
    <svg className="icono" viewBox="0 0 24 24" width="20" height="20" fill="none" stroke="currentColor" strokeWidth="1.7" strokeLinecap="round" strokeLinejoin="round" aria-hidden="true">
      {ICONOS[grupo] ?? ICONOS.Principal}
    </svg>
  );
}

/** Para buscar sin tildes ni mayúsculas: «configuracion» encuentra «Configuración». */
const normal = (t: string) => t.normalize('NFD').replace(/\p{Diacritic}/gu, '').toLowerCase();

/** El año escolar como una cinta: un tramo por bimestre o trimestre, lleno hasta hoy. */
export function CintaCalendario({ calendario, hoy = hoyIso() }: { calendario: Calendario; hoy?: string }) {
  const e = estadoCalendario(calendario, hoy);
  return (
    <div className="calendario">
      <div className="calendario-cinta" role="img" aria-label={`${e.titulo}. ${e.detalle}.`}>
        {e.tramos.map((t) => (
          <span key={t.numero} className={`calendario-tramo${t.actual ? ' actual' : ''}`} style={{ flexGrow: t.dias }} title={t.nombre}>
            <span style={{ width: `${Math.round(t.avance * 100)}%` }} />
          </span>
        ))}
      </div>
      <strong>{e.titulo}</strong>
      <span>{e.detalle}</span>
    </div>
  );
}

type Props = {
  colegio: Colegio & { calendario?: Calendario | null };
  logo: { src: string; alt: string };
  usuario: { nombres: string; apellidos: string };
  opciones: Opcion[];
  actual: string;
  abierto: boolean;
  alAbrir: (v: boolean) => void;
  alSalir: () => void;
};

export function Lateral({ colegio, logo, usuario, opciones, actual, abierto, alAbrir, alSalir }: Props) {
  const [busqueda, setBusqueda] = useState('');
  const grupoActual = opciones.find((o) => o.ruta === actual)?.grupo;
  // El grupo de la pantalla actual se abre solo (también al llegar por un enlace del contenido) salvo que la
  // persona lo haya plegado; los demás, como los deje.
  const [abiertos, setAbiertos] = useState<Set<string>>(() => new Set());
  const [plegados, setPlegados] = useState<Set<string>>(() => new Set());
  // Menús cortos (familia, docente: hasta tres grupos) van abiertos; solo los largos se pliegan.
  const pocos = new Set(opciones.filter((o) => o.grupo !== 'Principal').map((o) => o.grupo)).size <= 3;
  const estaAbierto = (g: string) => abiertos.has(g) || ((pocos || g === grupoActual) && !plegados.has(g));
  const buscador = useRef<HTMLInputElement>(null);

  // «/» lleva al buscador desde cualquier parte (salvo cuando ya se escribe en un campo).
  useEffect(() => {
    const tecla = (e: KeyboardEvent) => {
      const t = e.target as HTMLElement | null;
      if (e.key !== '/' || t?.closest('input, textarea, select, [contenteditable="true"]')) return;
      e.preventDefault();
      alAbrir(true);
      buscador.current?.focus();
    };
    window.addEventListener('keydown', tecla);
    return () => window.removeEventListener('keydown', tecla);
  }, [alAbrir]);

  const grupos = useMemo(() => [...new Set(opciones.map((o) => o.grupo))], [opciones]);
  const encontradas = busqueda.trim() ? opciones.filter((o) => normal(`${o.nombre} ${o.grupo}`).includes(normal(busqueda.trim()))) : null;
  const alternar = (g: string) => {
    const abrir = !estaAbierto(g);
    setAbiertos((a) => { const n = new Set(a); if (abrir) n.add(g); else n.delete(g); return n; });
    setPlegados((a) => { const n = new Set(a); if (abrir) n.delete(g); else n.add(g); return n; });
  };
  const enlace = (o: Opcion) => (
    <a key={o.ruta} href={`#/${o.ruta}`} aria-current={actual === o.ruta ? 'page' : undefined} onClick={() => { alAbrir(false); setBusqueda(''); }}>
      {o.nombre}
    </a>
  );

  return (
    <aside className={`lateral${abierto ? ' abierto' : ''}`}>
      <div className="lateral-marca">
        <span className="lateral-logo"><img src={logo.src} alt={logo.alt} /></span>
        <div className="lateral-colegio">
          <strong>{colegio.nombre}</strong>
          <span>con Edunova</span>
        </div>
        <button type="button" className="boton boton-chico boton-claro boton-movil" onClick={() => alAbrir(!abierto)} aria-expanded={abierto}>
          Menú
        </button>
      </div>
      {colegio.calendario && <CintaCalendario calendario={colegio.calendario} />}
      <div className="lateral-cuerpo">
        <label className="lateral-buscar">
          <span className="sr">Ir a una pantalla</span>
          <svg viewBox="0 0 24 24" width="18" height="18" fill="none" stroke="currentColor" strokeWidth="1.8" strokeLinecap="round" aria-hidden="true"><circle cx="11" cy="11" r="6.5" /><path d="m16 16 4 4" /></svg>
          <input
            ref={buscador}
            type="search"
            placeholder="Ir a…"
            value={busqueda}
            onChange={(e) => setBusqueda(e.target.value)}
            onKeyDown={(e) => {
              if (e.key === 'Escape') setBusqueda('');
              if (e.key === 'Enter' && encontradas?.[0]) { window.location.hash = `#/${encontradas[0].ruta}`; setBusqueda(''); alAbrir(false); }
            }}
          />
          <kbd aria-hidden="true">/</kbd>
        </label>
        <nav aria-label="Menú principal">
          {encontradas ? (
            encontradas.length ? <div className="lateral-resultados">{encontradas.map(enlace)}<p className="lateral-vacio">Enter abre la primera.</p></div> : <p className="lateral-vacio">Ninguna pantalla se llama así.</p>
          ) : (
            grupos.map((g) => {
              const items = opciones.filter((o) => o.grupo === g);
              // Un grupo de una sola pantalla (el inicio) va directo, sin plegar.
              if (items.length === 1 && g === 'Principal') {
                const o = items[0];
                return (
                  <a key={g} className="lateral-directo" href={`#/${o.ruta}`} aria-current={actual === o.ruta ? 'page' : undefined} onClick={() => alAbrir(false)}>
                    <Icono grupo={g} /> {o.nombre}
                  </a>
                );
              }
              const abiertoG = estaAbierto(g);
              return (
                <div key={g} className={`lateral-grupo${g === grupoActual ? ' con-actual' : ''}`}>
                  <button type="button" aria-expanded={abiertoG} onClick={() => alternar(g)}>
                    <Icono grupo={g} />
                    <span>{g}</span>
                    <svg className="flecha" viewBox="0 0 24 24" width="16" height="16" fill="none" stroke="currentColor" strokeWidth="2" strokeLinecap="round" aria-hidden="true"><path d="m9 6 6 6-6 6" /></svg>
                  </button>
                  <div className="lateral-items" hidden={!abiertoG}>{items.map(enlace)}</div>
                </div>
              );
            })
          )}
        </nav>
      </div>
      <div className="lateral-pie">
        <span className="lateral-usuario">
          <strong>{usuario.nombres} {usuario.apellidos}</strong>
          <small>{colegio.roles.map((r) => NOMBRE_ROL[r] ?? r).join(', ')}</small>
        </span>
        <button type="button" onClick={alSalir}>Cerrar sesión</button>
      </div>
    </aside>
  );
}
