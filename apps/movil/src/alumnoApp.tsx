import { useCallback, useEffect, useState } from 'react';
import { Pressable, RefreshControl, Text, View } from 'react-native';
import { Ionicons } from '@expo/vector-icons';
import { useNavigation, useRoute, type RouteProp } from '@react-navigation/native';
import type { BottomTabNavigationProp } from '@react-navigation/bottom-tabs';
import { NotasApp } from './academico';
import { AulaApp, EntrarMoodleApp } from './aula';
import { plazo } from './aulaLogica';
import { BibliotecaApp } from './biblioteca';
import { AgendaApp, ComunicadosApp } from './comunicacion';
import { useApp } from './contexto';
import { AsistenciaMes, HorarioDe, NotasPeriodo } from './familiaApp';
import { clasesDelDia, fechaDeHoy, fechaLarga, tonoNota, type Horario } from './inicioFamiliaLogica';
import { claseEnCurso, saludo, type ResumenAlumno } from './aulaAppLogica';
import type { PestanasParams, SeccionAcademico } from './navegacionLogica';
import { TONOS, useTema } from './tema';
import { MensajeError } from './ui';
import { BannerAnuncio, BotonGrande, Cabecera, FotoAlumno, Hoja, Insignia, Pantalla, Segmentos, TituloHoja, Vacio } from './vistas';

type Nav = BottomTabNavigationProp<PestanasParams>;

/** Resumen del alumno (GET /app/alumno), recargado al volver al frente o al deslizar. */
function useResumenAlumno() {
  const { api, refresco } = useApp();
  const [datos, setDatos] = useState<ResumenAlumno | null>(null);
  const [error, setError] = useState<string | null>(null);
  const [cargando, setCargando] = useState(false);
  const cargar = useCallback(async () => {
    setCargando(true);
    try {
      setDatos(await api.pedir<ResumenAlumno>('/app/alumno'));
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
  return { datos, error, cargando, cargar };
}

function CabeceraAlumno({ titulo }: { titulo?: string }) {
  const nav = useNavigation<Nav>();
  const { vista } = useApp();
  return <Cabecera titulo={titulo} subtitulo={titulo ? undefined : vista?.bienvenida} alAvisos={() => nav.navigate('avisos')} alPerfil={() => nav.navigate('perfil')} />;
}

// ── Inicio (MOB-02, diseño «inicio_alumno»): saludo, clases de hoy, pendientes, biblioteca y notas.

export function InicioAlumno() {
  const nav = useNavigation<Nav>();
  const { api, colegio, refrescar } = useApp();
  const { c, f, t } = useTema();
  const { datos, error, cargando, cargar } = useResumenAlumno();
  const [horario, setHorario] = useState<Horario | null>(null);
  useEffect(() => {
    if (!colegio.modulos || colegio.modulos.includes('ADM')) {
      api.pedir<{ horario: Horario | null }>('/mi/horario').then((r) => setHorario(r.horario)).catch(() => setHorario(null));
    }
  }, [api, colegio.modulos, datos]);

  const a = datos?.alumno;
  const hoy = new Date();
  const clases = horario && hoy.getDay() !== 0 ? clasesDelDia(horario, hoy.getDay()) : [];
  const enCurso = claseEnCurso(clases.filter((k) => !k.recreo), hoy);
  const sinRecreo = clases.filter((k) => !k.recreo);
  const pendientes = (datos?.pendientes.tareas.length ?? 0) + (datos?.pendientes.cuestionarios.length ?? 0);
  const abrirCurso = (curso: number) => nav.navigate('aula', { curso, vez: Date.now() });

  return (
    <Pantalla cabecera={<CabeceraAlumno />} refresco={<RefreshControl refreshing={cargando} onRefresh={() => { refrescar(); void cargar(); }} tintColor={c.acento} colors={[c.acento]} />}>
      {error && !datos && (
        <Hoja>
          <MensajeError>{error}</MensajeError>
          <BotonGrande titulo="Reintentar" icono="refresh" alPulsar={() => void cargar()} />
        </Hoja>
      )}
      {!datos && !error && <Vacio texto="Cargando…" />}
      {datos && !a && <Hoja><Vacio texto="Tu cuenta aún no está vinculada a una matrícula. Comunícate con secretaría." /></Hoja>}

      {a && (
        <Hoja estilo={{ flexDirection: 'row', alignItems: 'center', gap: 14 }}>
          <FotoAlumno hijo={a} tamano={60} />
          <View style={{ flex: 1, gap: 2 }}>
            <Text style={{ color: c.texto, ...f(21, '700') }}>¡{saludo()}, {a.nombres.split(' ')[0]}!</Text>
            {a.seccion && <Text style={{ color: c.acento, ...f(15, '600') }}>{a.seccion}</Text>}
            <Text style={{ color: c.suave, ...f(14) }}>{fechaDeHoy(hoy)}</Text>
          </View>
        </Hoja>
      )}

      {a && sinRecreo.length > 0 && (
        <Hoja>
          <TituloHoja icono="time-outline" titulo="Clases de hoy" />
          {sinRecreo.map((k, i) => (
            <View key={i} style={{ borderLeftWidth: 4, borderColor: i === enCurso ? c.acento : c.borde, paddingLeft: 12, paddingVertical: 4, gap: 2 }}>
              <View style={{ flexDirection: 'row', alignItems: 'center', gap: 8 }}>
                <Text style={{ color: c.suave, ...f(13) }}>{k.inicio} – {k.fin}</Text>
                {i === enCurso && <Insignia texto="En curso" tono="bien" />}
              </View>
              <Text style={{ color: c.texto, ...f(17, '700') }}>{k.area}</Text>
              <Text style={{ color: c.suave, ...f(14) }}>Prof. {k.docente}{k.ambiente ? ` · ${k.ambiente}` : ''}</Text>
            </View>
          ))}
        </Hoja>
      )}

      {a && datos!.modulos.includes('AUL') && (
        <Hoja>
          <TituloHoja icono="clipboard-outline" titulo="Pendientes de la semana" derecha={pendientes ? <Insignia texto={`${pendientes}`} tono="atencion" /> : undefined} />
          {pendientes === 0 && <Vacio texto="¡Todo al día! No tienes tareas ni cuestionarios pendientes." />}
          {datos!.pendientes.tareas.map((x) => (
            <View key={`t${x.id}`} style={{ backgroundColor: c.suaveAcento, borderRadius: 12, padding: 12, gap: 6 }}>
              <View style={{ flexDirection: 'row', gap: 6, alignItems: 'center' }}>
                <Insignia texto={x.curso} tono="neutro" />
                {x.atrasada && <Insignia texto="Atrasada" tono="mal" />}
              </View>
              <Text style={{ color: c.texto, ...f(16, '700') }}>{x.titulo}</Text>
              <Text style={{ color: x.atrasada ? TONOS.mal.texto : c.suave, ...f(14) }}>{x.atrasada ? 'Aún puedes entregarla (tardía)' : plazo(x.vence_at)}</Text>
              <BotonGrande titulo="Subir tarea" icono="cloud-upload-outline" alPulsar={() => abrirCurso(x.curso_id)} />
            </View>
          ))}
          {datos!.pendientes.cuestionarios.map((q) => (
            <View key={`q${q.id}`} style={{ backgroundColor: c.suaveAcento, borderRadius: 12, padding: 12, gap: 6 }}>
              <View style={{ flexDirection: 'row', gap: 6 }}>
                <Insignia texto={q.curso} tono="neutro" />
                <Insignia texto="Cuestionario" tono="bien" />
              </View>
              <Text style={{ color: c.texto, ...f(16, '700') }}>{q.titulo}</Text>
              <Text style={{ color: c.suave, ...f(14) }}>
                {q.minutos ? `${q.minutos} minutos · ` : ''}{q.intentos_restantes} {q.intentos_restantes === 1 ? 'intento' : 'intentos'}{q.cierra_at ? ` · cierra ${plazo(q.cierra_at).replace(/^vence /, '')}` : ''}
              </Text>
              <BotonGrande titulo="Iniciar cuestionario" icono="play-circle-outline" alPulsar={() => abrirCurso(q.curso_id)} />
            </View>
          ))}
        </Hoja>
      )}

      <BannerAnuncio />

      {a && datos!.notas_recientes.length > 0 && (
        <Hoja>
          <TituloHoja icono="reader-outline" titulo="Mis notas recientes" />
          {datos!.notas_recientes.map((n) => (
            <View key={n.id} style={{ flexDirection: 'row', alignItems: 'center', gap: 12 }}>
              <View style={{ flex: 1 }}>
                <Text style={{ color: c.texto, ...f(16, '700') }}>{n.area}</Text>
                <Text style={{ color: c.suave, ...f(14) }} numberOfLines={1}>{n.actividad}</Text>
              </View>
              <Insignia texto={n.valor} tono={tonoNota(n.valor)} />
            </View>
          ))}
          <Pressable accessibilityRole="link" onPress={() => nav.navigate('notas', { seccion: 'notas' })} style={{ flexDirection: 'row', justifyContent: 'space-between', paddingTop: 4 }}>
            <Text style={{ color: c.acento, ...f(15, '600') }}>Ver todas mis notas</Text>
            <Ionicons name="arrow-forward" size={18} color={c.acento} />
          </Pressable>
        </Hoja>
      )}

      {a && datos!.modulos.includes('BIB') && (
        <Hoja>
          <TituloHoja icono="library-outline" titulo="Biblioteca escolar" />
          {datos!.prestamos.length === 0 && <Vacio texto="No tienes libros prestados." />}
          {datos!.prestamos.map((p) => (
            <View key={p.id} style={{ flexDirection: 'row', alignItems: 'center', gap: 12 }}>
              <Ionicons name="book-outline" size={22} color={c.acento} />
              <View style={{ flex: 1 }}>
                <Text style={{ color: c.texto, ...f(16, '600') }}>{p.titulo}</Text>
                {p.autor && <Text style={{ color: c.suave, ...f(13) }}>{p.autor}</Text>}
              </View>
              <Insignia texto={p.vencido ? 'Vencido' : `Hasta el ${fechaLarga(p.vence)}`} tono={p.vencido ? 'mal' : 'neutro'} />
            </View>
          ))}
          <Text style={{ color: c.suave, ...f(13), lineHeight: t(18) }}>Busca y reserva libros en la pestaña Aula › Biblioteca.</Text>
        </Hoja>
      )}
    </Pantalla>
  );
}

// ── Aula: mis cursos (unidades, tareas con foto, cuestionarios, foros), Moodle y biblioteca.

export function AulaAlumno() {
  const ruta = useRoute<RouteProp<PestanasParams, 'aula'>>();
  const { api, color, colegio } = useApp();
  const [seccion, setSeccion] = useState<'cursos' | 'biblioteca'>('cursos');
  const conBiblioteca = !colegio.modulos || colegio.modulos.includes('BIB');
  return (
    <Pantalla cabecera={<CabeceraAlumno titulo="Aula" />}>
      {conBiblioteca && <Segmentos opciones={[{ valor: 'cursos' as const, texto: 'Mis cursos' }, { valor: 'biblioteca' as const, texto: 'Biblioteca' }]} valor={seccion} alCambiar={setSeccion} />}
      {seccion === 'cursos' && (
        <>
          <AulaApp key={ruta.params?.vez ?? 0} api={api} color={color} cursoInicial={ruta.params?.curso} />
          {colegio.modulos?.includes('MDL') && <EntrarMoodleApp api={api} color={color} />}
        </>
      )}
      {seccion === 'biblioteca' && <BibliotecaApp api={api} color={color} />}
    </Pantalla>
  );
}

// ── Notas: del periodo y libretas, asistencia del mes y horario.

export function NotasAlumno() {
  const ruta = useRoute<RouteProp<PestanasParams, 'notas'>>();
  const { api, color } = useApp();
  const { datos } = useResumenAlumno();
  const [seccion, setSeccion] = useState<SeccionAcademico>(ruta.params?.seccion ?? 'notas');
  useEffect(() => {
    if (ruta.params?.seccion) setSeccion(ruta.params.seccion);
  }, [ruta.params?.seccion]);
  const id = datos?.alumno?.id;
  return (
    <Pantalla cabecera={<CabeceraAlumno titulo="Notas" />}>
      <Segmentos opciones={[{ valor: 'notas' as const, texto: 'Notas' }, { valor: 'asistencia' as const, texto: 'Asistencia' }, { valor: 'horario' as const, texto: 'Horario' }]} valor={seccion} alCambiar={setSeccion} />
      {!datos && <Vacio texto="Cargando…" />}
      {datos && !id && <Hoja><Vacio texto="Tu cuenta aún no está vinculada a una matrícula." /></Hoja>}
      {id && seccion === 'notas' && (
        <>
          <NotasPeriodo alumnoId={id} />
          <NotasApp api={api} color={color} alumnoId={id} vacio="Tus libretas aparecen aquí cuando el colegio las publica." />
        </>
      )}
      {id && seccion === 'asistencia' && <AsistenciaMes alumnoId={id} />}
      {id && seccion === 'horario' && <HorarioDe ruta="/mi/horario" vacio="Aún no hay horario publicado para tu sección." />}
    </Pantalla>
  );
}

// ── Avisos: comunicados y agenda del colegio.

export function AvisosAlumno() {
  const { api, color } = useApp();
  return (
    <Pantalla cabecera={<CabeceraAlumno titulo="Avisos" />}>
      <ComunicadosApp api={api} color={color} vacio="No tienes comunicados." />
      <AgendaApp api={api} />
    </Pantalla>
  );
}
