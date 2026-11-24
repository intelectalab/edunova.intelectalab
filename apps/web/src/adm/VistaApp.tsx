import { useState } from 'react';
import { useSesion } from '../sesion/contexto';
import { Aviso, Campo } from '../panel/ui';
import { useAccion, useCarga, useImagenApi } from '../panel/utilidades';
import { bannerVigente, cuerpoVista, mover, NOMBRE_TARJETA, SERVICIOS, serviciosVisibles, type ClaveServicio, type VistaApp } from './vistaAppLogica';

const hoy = () => new Date().toISOString().slice(0, 10);

/**
 * Configuración → Vista de la app: el colegio decide la bienvenida, el orden y la visibilidad de las
 * tarjetas del inicio de la familia, los servicios visibles y un banner de anuncios con fechas. El color
 * y el logo son los de la plataforma (pestaña «Imagen en la app»). La app toma los cambios al volver al frente.
 */
export function EditorVistaApp({ editable }: { editable: boolean }) {
  const { pedir } = useSesion();
  const { datos, setDatos, error } = useCarga(() => pedir<VistaApp>('/institucion/app'));
  // La acción vive aquí para que el aviso de «guardado» no se pierda cuando el formulario se recrea.
  const accion = useAccion();
  if (error) return <Aviso tipo="error">{error}</Aviso>;
  if (!datos) return <p className="ayuda">Cargando…</p>;
  return <Formulario key={datos.version} inicial={datos} editable={editable} alGuardar={setDatos} accion={accion} />;
}

function Formulario({ inicial, editable, alGuardar, accion }: { inicial: VistaApp; editable: boolean; alGuardar: (v: VistaApp) => void; accion: ReturnType<typeof useAccion> }) {
  const { pedir, estado } = useSesion();
  const colegio = estado!.colegio_activo!;
  const [v, setV] = useState<VistaApp>(inicial);
  const cambiar = (c: Partial<VistaApp>) => setV({ ...v, ...c });
  const cambiarBanner = (c: Partial<VistaApp['banner']>) => setV({ ...v, banner: { ...v.banner, ...c } });

  async function guardar() {
    await accion.ejecutar(async () => alGuardar(await pedir<VistaApp>('/institucion/app', { metodo: 'PUT', cuerpo: cuerpoVista(v) })), 'Vista guardada. La app la toma al volver a abrirse.');
  }

  async function subirImagen(archivo: File | undefined) {
    if (!archivo) return;
    const cuerpo = new FormData();
    cuerpo.append('imagen', archivo);
    await accion.ejecutar(async () => alGuardar(await pedir<VistaApp>('/institucion/app/banner', { metodo: 'POST', cuerpo })), 'Imagen del anuncio actualizada.');
  }

  const alternarServicio = (clave: ClaveServicio, visible: boolean) =>
    cambiar({ servicios_ocultos: visible ? v.servicios_ocultos.filter((s) => s !== clave) : [...v.servicios_ocultos, clave] });

  return (
    <div className="vista-app">
      <div className="vista-app-campos">
        <div className="tarjeta">
          <h2>Bienvenida</h2>
          <p className="ayuda">Un saludo corto que aparece arriba en el inicio de la app (hasta 80 caracteres).</p>
          <Campo etiqueta="Mensaje de bienvenida" ancho>
            <input value={v.bienvenida ?? ''} maxLength={80} disabled={!editable} placeholder="¡Bienvenidos al cuarto bimestre!" onChange={(e) => cambiar({ bienvenida: e.target.value })} />
          </Campo>
        </div>

        <div className="tarjeta">
          <h2>Tarjetas del inicio de la familia</h2>
          <p className="ayuda">Elige cuáles se muestran y en qué orden. La familia ve solo las de los módulos encendidos.</p>
          <ol className="lista-orden">
            {v.tarjetas.map((t, i) => (
              <li key={t.clave} className={t.visible ? '' : 'apagada'}>
                <label className="casilla">
                  <input type="checkbox" checked={t.visible} disabled={!editable} aria-label={`Mostrar ${NOMBRE_TARJETA[t.clave].titulo}`}
                    onChange={(e) => cambiar({ tarjetas: v.tarjetas.map((x) => (x.clave === t.clave ? { ...x, visible: e.target.checked } : x)) })} />
                  <span>
                    <strong>{NOMBRE_TARJETA[t.clave].titulo}</strong>
                    <small>{NOMBRE_TARJETA[t.clave].detalle}</small>
                  </span>
                </label>
                {editable && (
                  <span className="lista-orden-botones">
                    <button type="button" className="boton boton-chico boton-borde" aria-label={`Subir ${NOMBRE_TARJETA[t.clave].titulo}`} disabled={i === 0} onClick={() => cambiar({ tarjetas: mover(v.tarjetas, i, -1) })}>↑</button>
                    <button type="button" className="boton boton-chico boton-borde" aria-label={`Bajar ${NOMBRE_TARJETA[t.clave].titulo}`} disabled={i === v.tarjetas.length - 1} onClick={() => cambiar({ tarjetas: mover(v.tarjetas, i, 1) })}>↓</button>
                  </span>
                )}
              </li>
            ))}
          </ol>
        </div>

        <div className="tarjeta">
          <h2>Servicios visibles</h2>
          <p className="ayuda">Accesos que aparecen en «Servicios del colegio». Los de módulos apagados no se muestran.</p>
          {SERVICIOS.map((s) => {
            const encendido = !colegio.modulos || colegio.modulos.includes(s.modulo);
            return (
              <label key={s.clave} className="interruptor">
                <span>{s.nombre}{!encendido && <small className="ayuda"> · módulo apagado</small>}</span>
                <input type="checkbox" aria-label={`Mostrar ${s.nombre}`} checked={!v.servicios_ocultos.includes(s.clave)} disabled={!editable || !encendido}
                  onChange={(e) => alternarServicio(s.clave, e.target.checked)} />
              </label>
            );
          })}
        </div>

        <div className="tarjeta">
          <h2>Banner de anuncios</h2>
          <p className="ayuda">Un anuncio con imagen (por ejemplo, la feria escolar). Se muestra solo entre las fechas que elijas.</p>
          <label className="interruptor">
            <span>Mostrar el anuncio</span>
            <input type="checkbox" aria-label="Mostrar el anuncio" checked={v.banner.activo} disabled={!editable} onChange={(e) => cambiarBanner({ activo: e.target.checked })} />
          </label>
          <div className="campos">
            <Campo etiqueta="Título">
              <input value={v.banner.titulo ?? ''} maxLength={80} disabled={!editable} onChange={(e) => cambiarBanner({ titulo: e.target.value })} />
            </Campo>
            <Campo etiqueta="Texto (opcional)" ancho>
              <textarea rows={2} value={v.banner.texto ?? ''} maxLength={200} disabled={!editable} onChange={(e) => cambiarBanner({ texto: e.target.value })} />
            </Campo>
            <Campo etiqueta="Enlace (opcional)" ayuda="Empieza con https://">
              <input type="url" value={v.banner.enlace ?? ''} maxLength={300} disabled={!editable} placeholder="https://" onChange={(e) => cambiarBanner({ enlace: e.target.value })} />
            </Campo>
            <Campo etiqueta="Texto del botón">
              <input value={v.banner.texto_enlace ?? ''} maxLength={30} disabled={!editable} placeholder="Ver más" onChange={(e) => cambiarBanner({ texto_enlace: e.target.value })} />
            </Campo>
            <Campo etiqueta="Desde">
              <input type="date" value={v.banner.desde ?? ''} disabled={!editable} onChange={(e) => cambiarBanner({ desde: e.target.value || null })} />
            </Campo>
            <Campo etiqueta="Hasta">
              <input type="date" value={v.banner.hasta ?? ''} disabled={!editable} onChange={(e) => cambiarBanner({ hasta: e.target.value || null })} />
            </Campo>
          </div>
          {editable && (
            <div className="acciones">
              <label className="boton boton-claro">
                {v.banner.tiene_imagen ? 'Cambiar imagen' : 'Subir imagen'}
                <input type="file" accept="image/png,image/jpeg,image/webp" hidden onChange={(e) => void subirImagen(e.target.files?.[0])} />
              </label>
              {v.banner.tiene_imagen && (
                <button type="button" className="boton boton-borde" onClick={() => void accion.ejecutar(async () => alGuardar(await pedir<VistaApp>('/institucion/app/banner', { metodo: 'DELETE' })), 'Imagen quitada.')}>
                  Quitar imagen
                </button>
              )}
            </div>
          )}
          <p className="ayuda">Imagen PNG, JPG o WEBP de hasta 2 MB; se ve mejor apaisada (1200 × 500).</p>
        </div>

        <Aviso tipo="error">{accion.error}</Aviso>
        <Aviso tipo="ok">{accion.ok}</Aviso>
        {editable && (
          <div className="acciones">
            <button type="button" className="boton" disabled={accion.enviando} onClick={() => void guardar()}>Guardar vista de la app</button>
            <button type="button" className="boton boton-borde" disabled={accion.enviando} onClick={() => setV(inicial)}>Descartar cambios</button>
          </div>
        )}
      </div>
      <VistaPrevia v={v} />
    </div>
  );
}

/** Vista previa del inicio de la familia en un teléfono, con los colores y el logo de la plataforma. */
function VistaPrevia({ v }: { v: VistaApp }) {
  const { estado } = useSesion();
  const colegio = estado!.colegio_activo!;
  const logo = useImagenApi('/institucion/logo', colegio.marca?.tiene_logo ?? false, JSON.stringify(colegio.marca));
  const imagen = useImagenApi('/app/vista/banner', v.banner.tiene_imagen, String(v.version));
  const servicios = serviciosVisibles(v.servicios_ocultos, colegio.modulos);
  const vigente = bannerVigente(v.banner, hoy());

  const bloque = (clave: VistaApp['tarjetas'][number]['clave']) => {
    switch (clave) {
      case 'pension':
        return <div className="tel-tarjeta"><small className="tel-ambar">VENCE EN 5 DÍAS</small><div className="tel-fila"><b>Pensión de noviembre</b><b className="tel-monto">S/ 350.00</b></div><span className="tel-boton">Pagar en línea</span></div>;
      case 'asistencia':
        return <div className="tel-tarjeta"><div className="tel-fila"><b>Asistencia de hoy</b><span className="tel-insignia">Presente</span></div><small>Ingresó a las 07:44 h, a tiempo.</small></div>;
      case 'notas':
        return <div className="tel-tarjeta"><b>Notas recientes</b><div className="tel-fila"><span>Matemática</span><span className="tel-insignia">AD</span></div><div className="tel-fila"><span>Comunicación</span><span className="tel-insignia">A</span></div></div>;
      case 'tareas':
        return <div className="tel-tarjeta"><b>2 tareas pendientes</b></div>;
      case 'comunicado':
        return <div className="tel-tarjeta"><div className="tel-fila"><b>Comunicado importante</b><span className="tel-insignia tel-rojo">Nuevo</span></div><small>Entrega de libretas y escuela de padres</small><span className="tel-boton">Confirmar lectura</span></div>;
      case 'banner':
        if (!vigente) return null;
        return (
          <div className="tel-banner">
            {imagen && <img src={imagen} alt="" />}
            <div>
              {v.banner.titulo && <b>{v.banner.titulo}</b>}
              {v.banner.texto && <small>{v.banner.texto}</small>}
              {v.banner.enlace && <span className="tel-enlace">{v.banner.texto_enlace || 'Ver más'} →</span>}
            </div>
          </div>
        );
      case 'servicios':
        return servicios.length ? <div className="tel-servicios">{servicios.map((s) => <span key={s.clave}>{s.nombre}</span>)}</div> : null;
    }
  };

  return (
    <aside className="vista-app-previa" aria-label="Vista previa de la app">
      <p className="ayuda">Vista previa del inicio de la familia</p>
      <div className="telefono">
        <div className="tel-cabecera">
          <span className="tel-logo">{logo ? <img src={logo} alt="" /> : colegio.nombre.slice(0, 2).toUpperCase()}</span>
          <div><b>{colegio.nombre}</b><small>{v.bienvenida?.trim() || 'Nombre del apoderado'}</small></div>
        </div>
        <div className="tel-cuerpo">
          <div className="tel-tarjeta tel-hijo"><b>Valeria Quispe</b><small>3.° de Secundaria A</small></div>
          {v.tarjetas.filter((t) => t.visible).map((t) => <div key={t.clave}>{bloque(t.clave)}</div>)}
        </div>
        <div className="tel-pestanas"><span className="activa">Inicio</span><span>Pagos</span><span>Académico</span><span>Avisos</span><span>Perfil</span></div>
      </div>
      {!vigente && v.banner.activo && <p className="ayuda">El anuncio no se ve hoy: revisa el título y las fechas.</p>}
    </aside>
  );
}
