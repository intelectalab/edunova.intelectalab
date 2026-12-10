import { useCallback, useEffect, useState } from 'react';
import { Linking, Pressable, Text, View } from 'react-native';
import { Ionicons } from '@expo/vector-icons';
import type { Cliente } from './api';
import { MapaMovilidad } from './mapa';
import { senalVieja, textoLlegada } from './mapaLogica';
import { distanciaLegible } from './serviciosLogica';
import { TONOS, useTema } from './tema';
import { Enlace, Hoja, Insignia, TituloHoja, Vacio } from './vistas';
import { Boton, Campo, colores, estilos, MensajeError } from './ui';
import { leerFecha } from './fechas';

type Hijo = {
  asignacion_id: number; alumno: string; ruta: string; placa: string | null; paradero: string; hora_estimada: string | null; turno: string | null;
  paradero_ubicacion: { latitud: number; longitud: number } | null; paradero_mapa_url: string | null;
  recorrido: { estado: string; sentido: string | null } | null;
  en_vivo: { latitud: number; longitud: number; distancia_m: number | null; llegada_min: number | null; mapa_url: string; posicion_at: string | null; trazo?: [number, number][] } | null;
  bitacora: { tipo: string; ocurrido_at: string }[];
};
type Ficha = { grupo_sanguineo: string | null; seguro: string | null; alergias: string | null; condiciones: string | null; medicacion: string | null; contacto_emergencia: string | null; telefono_emergencia: string | null };
const EVENTO: Record<string, string> = { subio: 'Subió a la movilidad', bajo: 'Bajó de la movilidad', no_subio: 'No subió' };
const hora = (iso: string) => leerFecha(iso).toLocaleTimeString('es-PE', { hour: '2-digit', minute: '2-digit' });

/**
 * EDUN-166 / S38 (MOV-H06) · La familia sigue la movilidad: la unidad en vivo en el mapa con su paradero,
 * la llegada estimada, el aviso si la unidad no envía señal y la bitácora del día (se actualiza cada 20 s).
 */
export function MovilidadFamiliaApp({ api }: { api: Cliente; color: string }) {
  const [hijos, setHijos] = useState<Hijo[] | null>(null);
  const [error, setError] = useState<string | null>(null);
  const cargar = useCallback(() => {
    api.pedir<{ data: Hijo[] }>('/familia/movilidad').then((r) => { setHijos(r.data); setError(null); })
      .catch((e) => setError(e instanceof Error ? e.message : 'No se pudo actualizar la movilidad.'));
  }, [api]);
  useEffect(() => {
    cargar();
    const t = setInterval(cargar, 20000);
    return () => clearInterval(t);
  }, [cargar]);
  if (!hijos) return error ? <MensajeError>{error}</MensajeError> : null;
  if (!hijos.length) return <Hoja><TituloHoja icono="bus-outline" titulo="Movilidad" /><Vacio texto="Tus hijos no tienen una ruta de movilidad asignada." /></Hoja>;
  return (
    <>
      {hijos.map((h) => <MovilidadHijo key={h.asignacion_id} hijo={h} />)}
      <MensajeError>{error}</MensajeError>
    </>
  );
}

function MovilidadHijo({ hijo: h }: { hijo: Hijo }) {
  const { c, f } = useTema();
  const vivo = h.en_vivo;
  const unidad = vivo ? { latitud: vivo.latitud, longitud: vivo.longitud } : null;
  const vieja = vivo ? senalVieja(vivo.posicion_at) : false;
  const estado = vivo
    ? { texto: textoLlegada(vivo.distancia_m, vivo.llegada_min), tono: 'bien' as const }
    : h.recorrido?.estado === 'finalizado' ? { texto: 'Recorrido terminado', tono: 'neutro' as const } : { texto: 'Aún no sale', tono: 'neutro' as const };
  return (
    <Hoja>
      <TituloHoja icono="bus-outline" titulo={h.alumno} derecha={<Insignia texto={estado.texto} tono={estado.tono} />} />
      <Text style={{ color: c.suave, ...f(14) }}>{h.ruta}{h.placa ? ` · placa ${h.placa}` : ''}</Text>
      {(unidad || h.paradero_ubicacion) && <MapaMovilidad unidad={unidad} paradero={h.paradero_ubicacion} trazo={vivo?.trazo ?? []} />}
      <View style={{ gap: 4 }}>
        <Text style={{ color: c.texto, ...f(15, '600') }}>Paradero {h.paradero}{h.hora_estimada ? ` · pasa a las ${h.hora_estimada}` : ''}</Text>
        {vivo && vivo.distancia_m !== null && <Text style={{ color: c.texto, ...f(15) }}>La unidad está a {distanciaLegible(vivo.distancia_m)} de tu paradero.</Text>}
        {vivo && vieja && <Text style={{ color: TONOS.atencion.texto, ...f(14, '600') }}>La unidad no envía su ubicación hace unos minutos; el mapa puede estar atrasado.</Text>}
        {!vivo && <Text style={{ color: c.suave, ...f(14) }}>{h.recorrido?.estado === 'finalizado' ? 'El recorrido de hoy terminó.' : 'Verás la unidad en el mapa cuando el recorrido empiece. Te avisamos cuando esté cerca.'}</Text>}
      </View>
      {h.bitacora.length > 0 && (
        <View style={{ gap: 6, borderTopWidth: 1, borderColor: c.borde, paddingTop: 10 }}>
          <Text style={{ color: c.suave, ...f(13, '700') }}>HOY</Text>
          {h.bitacora.map((e, i) => (
            <View key={i} style={{ flexDirection: 'row', alignItems: 'center', gap: 8 }}>
              <Ionicons name={e.tipo === 'subio' ? 'arrow-up-circle' : e.tipo === 'bajo' ? 'arrow-down-circle' : 'alert-circle'} size={20} color={e.tipo === 'no_subio' ? TONOS.mal.texto : c.acento} />
              <Text style={{ color: c.texto, ...f(15) }}>{hora(e.ocurrido_at)} · {EVENTO[e.tipo] ?? e.tipo}</Text>
            </View>
          ))}
        </View>
      )}
      {vivo && <Enlace texto="Abrir en el mapa del teléfono" alPulsar={() => void Linking.openURL(vivo.mapa_url)} />}
    </Hoja>
  );
}

const CAMPOS: [keyof Ficha, string][] = [['alergias', 'Alergias'], ['condiciones', 'Condiciones (asma, diabetes…)'], ['medicacion', 'Medicación'], ['contacto_emergencia', 'Contacto de emergencia'], ['telefono_emergencia', 'Teléfono de emergencia'], ['seguro', 'Seguro'], ['grupo_sanguineo', 'Grupo sanguíneo']];

/** EDUN-177 · La familia actualiza la ficha de salud desde la app (solo la ve enfermería). */
export function FichaSaludApp({ api, color }: { api: Cliente; color: string }) {
  const [hijos, setHijos] = useState<{ id: number; nombre: string }[]>([]);
  const [hijo, setHijo] = useState<number | null>(null);
  const [ficha, setFicha] = useState<Ficha | null>(null);
  const [abierta, setAbierta] = useState(false);
  const [enviando, setEnviando] = useState(false);
  const [mensaje, setMensaje] = useState<string | null>(null);
  const [error, setError] = useState<string | null>(null);
  useEffect(() => {
    api.pedir<{ hijos: { alumno_id?: number; id?: number; nombres: string }[] }>('/me/familia')
      .then((r) => setHijos((r.hijos ?? []).map((x) => ({ id: Number(x.alumno_id ?? x.id), nombre: x.nombres })))).catch(() => setHijos([]));
  }, [api]);
  const id = hijo ?? hijos[0]?.id ?? null;
  useEffect(() => {
    if (!id || !abierta) return;
    api.pedir<{ ficha: Ficha | null }>(`/familia/salud/${id}`).then((r) => setFicha(r.ficha ?? ({} as Ficha))).catch((e) => setError(e instanceof Error ? e.message : 'No se pudo abrir.'));
  }, [api, id, abierta]);
  if (!hijos.length) return null;
  return (
    <View style={estilos.tarjeta}>
      <Text style={estilos.etiqueta}>Ficha de salud</Text>
      {!abierta ? <Boton titulo="Ver y actualizar" borde color={color} alPulsar={() => { setAbierta(true); setMensaje(null); }} /> : (
        <>
          {hijos.length > 1 && (
            <View style={{ flexDirection: 'row', flexWrap: 'wrap', gap: 6 }}>
              {hijos.map((h) => (
                <Pressable key={h.id} accessibilityRole="button" accessibilityState={{ selected: h.id === id }} onPress={() => { setHijo(h.id); setFicha(null); }} style={{ paddingHorizontal: 10, paddingVertical: 6, borderRadius: 8, borderWidth: 1, borderColor: color, backgroundColor: h.id === id ? color : 'transparent' }}>
                  <Text style={{ color: h.id === id ? colores.blanco : color }}>{h.nombre}</Text>
                </Pressable>
              ))}
            </View>
          )}
          {ficha && CAMPOS.map(([k, etiqueta]) => <Campo key={k} etiqueta={etiqueta} value={ficha[k] ?? ''} onChangeText={(v) => setFicha({ ...ficha, [k]: v })} multiline={['alergias', 'condiciones', 'medicacion'].includes(k)} keyboardType={k === 'telefono_emergencia' ? 'phone-pad' : 'default'} />)}
          <Boton titulo="Guardar" color={color} cargando={enviando} deshabilitado={!ficha} alPulsar={async () => {
            setEnviando(true);
            setError(null);
            try {
              await api.pedir(`/familia/salud/${id}`, { metodo: 'PUT', cuerpo: ficha });
              setMensaje('Ficha actualizada. Solo la ve enfermería.');
              setAbierta(false);
            } catch (e) {
              setError(e instanceof Error ? e.message : 'No se pudo guardar.');
            } finally {
              setEnviando(false);
            }
          }} />
        </>
      )}
      {mensaje && <Text style={estilos.subtitulo}>{mensaje}</Text>}
      <MensajeError>{error}</MensajeError>
    </View>
  );
}

type Menu = { id: number; fecha: string; entrada: string | null; fondo: string; bebida: string | null; postre: string | null; kcal: number | null; alergenos: string | null };

/** EDUN-172 · La familia ve en la app el menú publicado de la semana. */
export function MenuComedorApp({ api }: { api: Cliente }) {
  const [menu, setMenu] = useState<Menu[]>([]);
  useEffect(() => {
    api.pedir<{ menu: Menu[] }>('/familia/comedor').then((r) => setMenu(r.menu)).catch(() => setMenu([]));
  }, [api]);
  if (!menu.length) return null;
  return (
    <View style={estilos.tarjeta}>
      <Text style={estilos.etiqueta}>Menú del comedor</Text>
      {menu.map((m) => (
        <Text key={m.id} style={estilos.subtitulo}>{m.fecha.split('-').reverse().slice(0, 2).join('/')} · {[m.entrada, m.fondo, m.postre].filter(Boolean).join(', ')}{m.kcal ? ` · ${m.kcal} kcal` : ''}{m.alergenos ? ` · alérgenos: ${m.alergenos}` : ''}</Text>
      ))}
    </View>
  );
}
