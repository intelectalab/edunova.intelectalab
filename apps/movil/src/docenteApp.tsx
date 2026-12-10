import { useCallback, useEffect, useState } from 'react';
import { Linking, Modal, Pressable, RefreshControl, ScrollView, Switch, Text, TextInput, View } from 'react-native';
import { Ionicons } from '@expo/vector-icons';
import { useNavigation, useRoute, type RouteProp } from '@react-navigation/native';
import type { BottomTabNavigationProp } from '@react-navigation/bottom-tabs';
import { AsistenciaApp, EstadoConexion } from './academico';
import { EntrarMoodleApp } from './aula';
import { asistenciaPendiente, claseEnCurso, notaValida, notasDeEscala, saludo, type EntregaPorRevisar, type ResumenDocente } from './aulaAppLogica';
import { useApp } from './contexto';
import { leerFecha } from './fechas';
import { HorarioDe } from './familiaApp';
import { fechaDeHoy } from './inicioFamiliaLogica';
import { usaMensajes, type PestanasParams } from './navegacionLogica';
import { AccesoMensajes } from './mensajes';
import { TONOS, useTema } from './tema';
import { MensajeError } from './ui';
import { BannerAnuncio, BotonGrande, Cabecera, Enlace, Hoja, Insignia, Pantalla, Segmentos, TituloHoja, Vacio } from './vistas';

type Nav = BottomTabNavigationProp<PestanasParams>;

function CabeceraDocente({ titulo }: { titulo?: string }) {
  const nav = useNavigation<Nav>();
  const { vista } = useApp();
  return <Cabecera titulo={titulo} subtitulo={titulo ? undefined : vista?.bienvenida} alPerfil={() => nav.navigate('perfil')} />;
}

const cuando = (iso: string) => leerFecha(iso).toLocaleString('es-PE', { day: '2-digit', month: 'short', hour: '2-digit', minute: '2-digit' });

// ── Inicio (MOB-03): clases de hoy con «Tomar asistencia», entregas por revisar y mi horario.

export function InicioDocente() {
  const nav = useNavigation<Nav>();
  const { api, refresco, refrescar, colegio, color } = useApp();
  const { c, f } = useTema();
  const [datos, setDatos] = useState<ResumenDocente | null>(null);
  const [error, setError] = useState<string | null>(null);
  const [cargando, setCargando] = useState(false);
  const [verHorario, setVerHorario] = useState(false);
  const cargar = useCallback(async () => {
    setCargando(true);
    try {
      setDatos(await api.pedir<ResumenDocente>('/app/docente'));
      setError(null);
    } catch (e) {
      setError(e instanceof Error ? e.message : 'No se pudo cargar el inicio.');
    } finally {
      setCargando(false);
    }
  }, [api]);
  useEffect(() => {
    void cargar();
  }, [cargar, refresco]);

  const d = datos?.docente;
  const enCurso = datos ? claseEnCurso(datos.clases_hoy) : -1;
  const faltan = datos ? asistenciaPendiente(datos.secciones, datos.clases_hoy) : [];

  return (
    <Pantalla cabecera={<CabeceraDocente />} refresco={<RefreshControl refreshing={cargando} onRefresh={() => { refrescar(); void cargar(); }} tintColor={c.acento} colors={[c.acento]} />}>
      <EstadoConexion color={color} />
      {error && !datos && (
        <Hoja>
          <MensajeError>{error}</MensajeError>
          <BotonGrande titulo="Reintentar" icono="refresh" alPulsar={() => void cargar()} />
        </Hoja>
      )}
      {!datos && !error && <Vacio texto="Cargando…" />}
      {datos && (
        <Hoja>
          <Text style={{ color: c.texto, ...f(21, '700') }}>¡{saludo()}{d ? `, ${d.nombres.split(' ')[0]}` : ''}!</Text>
          <Text style={{ color: c.suave, ...f(14) }}>{fechaDeHoy()}{datos.tutor_de.length ? ` · Tutor(a) de ${datos.tutor_de.join(', ')}` : ''}</Text>
        </Hoja>
      )}

      {datos && datos.modulos.includes('AUL') && (
        <Pressable accessibilityRole="button" onPress={() => nav.navigate('revisar')}>
          <Hoja estilo={{ flexDirection: 'row', alignItems: 'center', gap: 12 }}>
            <View style={{ width: 44, height: 44, borderRadius: 12, backgroundColor: datos.por_revisar ? TONOS.atencion.fondo : c.suaveAcento, alignItems: 'center', justifyContent: 'center' }}>
              <Ionicons name="document-text-outline" size={22} color={datos.por_revisar ? TONOS.atencion.texto : c.acento} />
            </View>
            <View style={{ flex: 1 }}>
              <Text style={{ color: c.texto, ...f(17, '700') }}>{datos.por_revisar ? `${datos.por_revisar} ${datos.por_revisar === 1 ? 'entrega por revisar' : 'entregas por revisar'}` : 'Sin entregas por revisar'}</Text>
              <Text style={{ color: c.suave, ...f(14) }}>Tareas del aula de todos tus cursos</Text>
            </View>
            <Ionicons name="chevron-forward" size={20} color={c.suave} />
          </Hoja>
        </Pressable>
      )}

      {usaMensajes('docente', colegio.modulos) && <AccesoMensajes />}

      {datos && faltan.length > 0 && (
        <Hoja estilo={{ backgroundColor: TONOS.atencion.fondo, borderColor: TONOS.atencion.fondo }}>
          <Text style={{ color: TONOS.atencion.texto, ...f(15, '700') }}>Asistencia de hoy por tomar: {faltan.map((s) => s.nombre).join(', ')}</Text>
          <BotonGrande titulo="Tomar asistencia" icono="checkbox-outline" alPulsar={() => nav.navigate('asistencia', { seccion: faltan[0]!.id, vez: Date.now() })} />
        </Hoja>
      )}

      {datos && (
        <Hoja>
          <TituloHoja icono="time-outline" titulo="Mis clases de hoy" />
          {datos.clases_hoy.length === 0 && <Vacio texto="Hoy no tienes clases en el horario." />}
          {datos.clases_hoy.map((k, i) => {
            const tomada = datos.secciones.find((s) => s.id === k.seccion_id)?.asistencia_tomada;
            return (
              <View key={i} style={{ borderLeftWidth: 4, borderColor: i === enCurso ? c.acento : c.borde, paddingLeft: 12, paddingVertical: 4, gap: 4 }}>
                <View style={{ flexDirection: 'row', alignItems: 'center', gap: 8 }}>
                  <Text style={{ color: c.suave, ...f(13) }}>{k.inicio} – {k.fin}</Text>
                  {i === enCurso && <Insignia texto="En curso" tono="bien" />}
                </View>
                <Text style={{ color: c.texto, ...f(17, '700') }}>{k.area}</Text>
                <Text style={{ color: c.suave, ...f(14) }}>{k.seccion}{k.ambiente ? ` · ${k.ambiente}` : ''}</Text>
                {datos.modulos.includes('CAL') && (tomada
                  ? <Text style={{ color: TONOS.bien.texto, ...f(14, '600') }}>Asistencia tomada ✓</Text>
                  : <Enlace texto="Tomar asistencia" alPulsar={() => nav.navigate('asistencia', { seccion: k.seccion_id, vez: Date.now() })} />)}
              </View>
            );
          })}
          <Enlace texto={verHorario ? 'Ocultar mi horario' : 'Ver mi horario de la semana'} alPulsar={() => setVerHorario(!verHorario)} />
        </Hoja>
      )}
      {verHorario && <HorarioDe ruta="/mi/horario" vacio="Aún no tienes horario publicado." />}
      <BannerAnuncio />
      {colegio.modulos?.includes('MDL') && <EntrarMoodleApp api={api} color={color} />}
    </Pantalla>
  );
}

// ── Asistencia: mis secciones (también sin conexión).

export function AsistenciaDocente() {
  const ruta = useRoute<RouteProp<PestanasParams, 'asistencia'>>();
  const { api, color } = useApp();
  return (
    <Pantalla cabecera={<CabeceraDocente titulo="Asistencia" />}>
      <EstadoConexion color={color} />
      <AsistenciaApp key={ruta.params?.vez ?? 0} api={api} color={color} seccionInicial={ruta.params?.seccion} />
    </Pantalla>
  );
}

// ── Revisar: entregas del aula de todos mis cursos, con nota y comentario desde el celular.

export function RevisarDocente() {
  const { api, refresco } = useApp();
  const { c, f } = useTema();
  const [lista, setLista] = useState<EntregaPorRevisar[] | null>(null);
  const [error, setError] = useState<string | null>(null);
  const [abierta, setAbierta] = useState<EntregaPorRevisar | null>(null);
  const [cargando, setCargando] = useState(false);
  const cargar = useCallback(async () => {
    setCargando(true);
    try {
      setLista((await api.pedir<{ data: EntregaPorRevisar[] }>('/aula/por-revisar')).data);
      setError(null);
    } catch (e) {
      setError(e instanceof Error ? e.message : 'No se pudieron cargar las entregas.');
    } finally {
      setCargando(false);
    }
  }, [api]);
  useEffect(() => {
    void cargar();
  }, [cargar, refresco]);

  return (
    <Pantalla cabecera={<CabeceraDocente titulo="Por revisar" />} refresco={<RefreshControl refreshing={cargando} onRefresh={() => void cargar()} tintColor={c.acento} colors={[c.acento]} />}>
      <MensajeError>{error}</MensajeError>
      {!lista && !error && <Vacio texto="Cargando…" />}
      {lista?.length === 0 && <Hoja><Vacio texto="¡Al día! No tienes entregas por revisar." /></Hoja>}
      {lista?.map((e) => (
        <Pressable key={e.id} accessibilityRole="button" accessibilityLabel={`Revisar ${e.tarea} de ${e.alumno}`} onPress={() => setAbierta(e)}>
          <Hoja estilo={{ gap: 6 }}>
            <View style={{ flexDirection: 'row', gap: 6, flexWrap: 'wrap' }}>
              <Insignia texto={e.curso} tono="neutro" />
              {e.tardia && <Insignia texto="Tardía" tono="atencion" />}
            </View>
            <Text style={{ color: c.texto, ...f(16, '700') }}>{e.tarea}</Text>
            <Text style={{ color: c.texto, ...f(15) }}>{e.alumno}</Text>
            <Text style={{ color: c.suave, ...f(13) }}>Entregó el {cuando(e.entregado_at)}{e.tiene_archivo ? ' · con archivo' : ''}</Text>
          </Hoja>
        </Pressable>
      ))}
      <RevisarEntrega entrega={abierta} alCerrar={() => setAbierta(null)} alRevisar={(id) => { setLista((l) => l?.filter((x) => x.id !== id) ?? null); setAbierta(null); }} />
    </Pantalla>
  );
}

function RevisarEntrega({ entrega, alCerrar, alRevisar }: { entrega: EntregaPorRevisar | null; alCerrar: () => void; alRevisar: (id: number) => void }) {
  const { api } = useApp();
  const { c, f } = useTema();
  const [nota, setNota] = useState('');
  const [comentario, setComentario] = useState('');
  const [error, setError] = useState<string | null>(null);
  const [enviando, setEnviando] = useState(false);
  useEffect(() => {
    setNota('');
    setComentario('');
    setError(null);
  }, [entrega?.id]);
  if (!entrega) return null;
  const opciones = notasDeEscala(entrega.escala);
  const base = `/aula/cursos/${entrega.curso_id}/tareas/${entrega.tarea_id}/entregas/${entrega.alumno_id}`;
  const guardar = async () => {
    setEnviando(true);
    setError(null);
    try {
      await api.pedir(`${base}/revision`, { metodo: 'POST', cuerpo: { nota: nota.trim().toUpperCase(), comentario: comentario.trim() || null } });
      alRevisar(entrega.id);
    } catch (e) {
      setError(e instanceof Error ? e.message : 'No se pudo guardar la revisión.');
    } finally {
      setEnviando(false);
    }
  };
  return (
    <Modal visible animationType="slide" onRequestClose={alCerrar}>
      <View style={{ flex: 1, backgroundColor: c.fondo }}>
        <View style={{ flexDirection: 'row', alignItems: 'center', gap: 8, padding: 16, paddingTop: 48, backgroundColor: c.tarjeta, borderBottomWidth: 1, borderColor: c.borde }}>
          <Pressable accessibilityRole="button" accessibilityLabel="Volver" onPress={alCerrar} hitSlop={10}><Ionicons name="close" size={26} color={c.texto} /></Pressable>
          <Text style={{ flex: 1, color: c.texto, ...f(18, '700') }} numberOfLines={1}>Revisar entrega</Text>
        </View>
        <ScrollView contentContainerStyle={{ padding: 16, gap: 14 }} keyboardShouldPersistTaps="handled">
          <Hoja>
            <Insignia texto={entrega.curso} tono="neutro" />
            <Text style={{ color: c.texto, ...f(18, '700') }}>{entrega.tarea}</Text>
            <Text style={{ color: c.texto, ...f(16) }}>{entrega.alumno}</Text>
            <Text style={{ color: c.suave, ...f(14) }}>Entregó el {cuando(entrega.entregado_at)}{entrega.tardia ? ' (tardía)' : ''}</Text>
            {entrega.texto && <Text style={{ color: c.texto, ...f(15), backgroundColor: c.suaveAcento, borderRadius: 10, padding: 12 }}>{entrega.texto}</Text>}
            {entrega.tiene_archivo && (
              <BotonGrande titulo="Ver archivo entregado" icono="document-attach-outline" alPulsar={async () => {
                try {
                  await Linking.openURL((await api.pedir<{ url: string }>(`${base}/archivo`)).url);
                } catch (e) {
                  setError(e instanceof Error ? e.message : 'No se pudo abrir el archivo.');
                }
              }} />
            )}
          </Hoja>
          <Hoja>
            <TituloHoja icono="ribbon-outline" titulo="Nota" />
            {opciones ? (
              <Segmentos opciones={opciones.map((o) => ({ valor: o, texto: o }))} valor={nota.toUpperCase()} alCambiar={setNota} />
            ) : (
              <TextInput accessibilityLabel="Nota de 0 a 20" value={nota} onChangeText={(v) => setNota(v.replace(/\D/g, '').slice(0, 2))} keyboardType="number-pad" placeholder="De 0 a 20"
                placeholderTextColor={c.suave} style={{ borderWidth: 1, borderColor: c.borde, borderRadius: 10, padding: 12, color: c.texto, ...f(18), backgroundColor: c.tarjeta }} />
            )}
            <Text style={{ color: c.suave, ...f(14) }}>Comentario para el alumno (opcional)</Text>
            <TextInput accessibilityLabel="Comentario para el alumno" value={comentario} onChangeText={setComentario} multiline maxLength={2000}
              style={{ minHeight: 90, borderWidth: 1, borderColor: c.borde, borderRadius: 10, padding: 12, color: c.texto, ...f(15), backgroundColor: c.tarjeta, textAlignVertical: 'top' }} />
            <MensajeError>{error}</MensajeError>
            <BotonGrande titulo="Guardar revisión" icono="checkmark" cargando={enviando} alPulsar={() => (notaValida(nota, entrega.escala) ? void guardar() : setError(opciones ? 'Elige la nota.' : 'La nota va de 0 a 20.'))} />
            <Text style={{ color: c.suave, ...f(13) }}>El alumno y su familia reciben un aviso con la nota.</Text>
          </Hoja>
        </ScrollView>
      </View>
    </Modal>
  );
}

// ── Conducta: méritos e incidencias de los alumnos de mis secciones.

type Alumno = { id: number; nombre: string };
const GRAVEDAD = [{ valor: 'leve' as const, texto: 'Leve' }, { valor: 'moderada' as const, texto: 'Moderada' }, { valor: 'grave' as const, texto: 'Grave' }];

export function ConductaDocente() {
  const { api } = useApp();
  const { c, f } = useTema();
  const [secciones, setSecciones] = useState<{ id: number; nombre: string }[] | null>(null);
  const [seccion, setSeccion] = useState<number | null>(null);
  const [alumnos, setAlumnos] = useState<Alumno[] | null>(null);
  const [alumno, setAlumno] = useState<Alumno | null>(null);
  const [ok, setOk] = useState<string | null>(null);
  const [error, setError] = useState<string | null>(null);
  useEffect(() => {
    api.pedir<{ data: { id: number; nombre: string }[] }>('/asistencia/secciones').then((r) => { setSecciones(r.data); setSeccion((s) => s ?? r.data[0]?.id ?? null); })
      .catch((e) => { setSecciones([]); setError(e instanceof Error ? e.message : 'No se pudieron cargar tus secciones.'); });
  }, [api]);
  useEffect(() => {
    if (!seccion) return;
    setAlumnos(null);
    const hoy = new Date();
    const fecha = `${hoy.getFullYear()}-${String(hoy.getMonth() + 1).padStart(2, '0')}-${String(hoy.getDate()).padStart(2, '0')}`;
    api.pedir<{ alumnos: Alumno[] }>(`/asistencia/secciones/${seccion}?fecha=${fecha}`).then((r) => setAlumnos(r.alumnos)).catch(() => setAlumnos([]));
  }, [api, seccion]);

  return (
    <Pantalla cabecera={<CabeceraDocente titulo="Conducta" />}>
      <Hoja>
        <Text style={{ color: c.suave, ...f(14) }}>Registra un mérito o una incidencia. Si eliges avisar, la familia recibe una notificación.</Text>
        {secciones && secciones.length > 1 && <Segmentos opciones={secciones.map((s) => ({ valor: String(s.id), texto: s.nombre }))} valor={String(seccion ?? '')} alCambiar={(v) => setSeccion(Number(v))} />}
      </Hoja>
      {ok && <Hoja estilo={{ backgroundColor: TONOS.bien.fondo, borderColor: TONOS.bien.fondo }}><Text style={{ color: TONOS.bien.texto, ...f(15, '600') }}>{ok}</Text></Hoja>}
      <MensajeError>{error}</MensajeError>
      {secciones?.length === 0 && !error && <Hoja><Vacio texto="No tienes secciones asignadas." /></Hoja>}
      {seccion && !alumnos && <Vacio texto="Cargando alumnos…" />}
      {alumnos?.map((a) => (
        <Pressable key={a.id} accessibilityRole="button" onPress={() => { setOk(null); setAlumno(a); }}>
          <Hoja estilo={{ flexDirection: 'row', alignItems: 'center', gap: 12, padding: 14 }}>
            <Ionicons name="person-circle-outline" size={26} color={c.acento} />
            <Text style={{ flex: 1, color: c.texto, ...f(16) }}>{a.nombre}</Text>
            <Ionicons name="add-circle-outline" size={22} color={c.suave} />
          </Hoja>
        </Pressable>
      ))}
      <RegistrarConducta alumno={alumno} alCerrar={() => setAlumno(null)} alRegistrar={(texto) => { setOk(texto); setAlumno(null); }} />
    </Pantalla>
  );
}

function RegistrarConducta({ alumno, alCerrar, alRegistrar }: { alumno: Alumno | null; alCerrar: () => void; alRegistrar: (texto: string) => void }) {
  const { api } = useApp();
  const { c, f } = useTema();
  const [tipo, setTipo] = useState<'merito' | 'incidencia'>('merito');
  const [gravedad, setGravedad] = useState<'leve' | 'moderada' | 'grave'>('leve');
  const [detalle, setDetalle] = useState('');
  const [avisar, setAvisar] = useState(true);
  const [error, setError] = useState<string | null>(null);
  const [enviando, setEnviando] = useState(false);
  useEffect(() => {
    setTipo('merito');
    setGravedad('leve');
    setDetalle('');
    setAvisar(true);
    setError(null);
  }, [alumno?.id]);
  if (!alumno) return null;
  const guardar = async () => {
    if (detalle.trim().length < 5) return setError('Describe lo ocurrido (al menos 5 caracteres).');
    setEnviando(true);
    setError(null);
    try {
      await api.pedir(`/tutoria/alumnos/${alumno.id}/conducta`, { metodo: 'POST', cuerpo: { tipo, gravedad: tipo === 'incidencia' ? gravedad : null, detalle: detalle.trim(), avisar_padre: avisar } });
      alRegistrar(`${tipo === 'merito' ? 'Mérito' : 'Incidencia'} registrado para ${alumno.nombre}${avisar ? '; la familia fue avisada' : ''}.`);
    } catch (e) {
      setError(e instanceof Error ? e.message : 'No se pudo registrar.');
    } finally {
      setEnviando(false);
    }
  };
  return (
    <Modal visible animationType="slide" onRequestClose={alCerrar}>
      <View style={{ flex: 1, backgroundColor: c.fondo }}>
        <View style={{ flexDirection: 'row', alignItems: 'center', gap: 8, padding: 16, paddingTop: 48, backgroundColor: c.tarjeta, borderBottomWidth: 1, borderColor: c.borde }}>
          <Pressable accessibilityRole="button" accessibilityLabel="Volver" onPress={alCerrar} hitSlop={10}><Ionicons name="close" size={26} color={c.texto} /></Pressable>
          <Text style={{ flex: 1, color: c.texto, ...f(18, '700') }} numberOfLines={1}>{alumno.nombre}</Text>
        </View>
        <ScrollView contentContainerStyle={{ padding: 16, gap: 14 }} keyboardShouldPersistTaps="handled">
          <Hoja>
            <Segmentos opciones={[{ valor: 'merito' as const, texto: 'Mérito' }, { valor: 'incidencia' as const, texto: 'Incidencia' }]} valor={tipo} alCambiar={setTipo} />
            {tipo === 'incidencia' && (
              <>
                <Text style={{ color: c.suave, ...f(14) }}>Gravedad</Text>
                <Segmentos opciones={GRAVEDAD} valor={gravedad} alCambiar={setGravedad} />
              </>
            )}
            <Text style={{ color: c.suave, ...f(14) }}>{tipo === 'merito' ? '¿Qué hizo bien?' : '¿Qué ocurrió?'}</Text>
            <TextInput accessibilityLabel="Detalle" value={detalle} onChangeText={setDetalle} multiline maxLength={2000}
              style={{ minHeight: 110, borderWidth: 1, borderColor: c.borde, borderRadius: 10, padding: 12, color: c.texto, ...f(15), backgroundColor: c.tarjeta, textAlignVertical: 'top' }} />
            <View style={{ flexDirection: 'row', alignItems: 'center', gap: 12 }}>
              <Text style={{ flex: 1, color: c.texto, ...f(16) }}>Avisar a la familia</Text>
              <Switch accessibilityLabel="Avisar a la familia" value={avisar} onValueChange={setAvisar} trackColor={{ true: c.acento }} />
            </View>
            <MensajeError>{error}</MensajeError>
            <BotonGrande titulo="Registrar" icono="checkmark" cargando={enviando} alPulsar={() => void guardar()} />
          </Hoja>
        </ScrollView>
      </View>
    </Modal>
  );
}
