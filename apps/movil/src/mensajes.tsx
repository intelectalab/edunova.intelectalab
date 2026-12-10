import { useCallback, useEffect, useRef, useState } from 'react';
import { KeyboardAvoidingView, Linking, Platform, Pressable, ScrollView, Text, TextInput, View } from 'react-native';
import { Image } from 'expo-image';
import * as ImagePicker from 'expo-image-picker';
import { Ionicons } from '@expo/vector-icons';
import { useFocusEffect, useNavigation, useRoute, type RouteProp } from '@react-navigation/native';
import type { NativeStackNavigationProp } from '@react-navigation/native-stack';
import { useSafeAreaInsets } from 'react-native-safe-area-context';
import { useApp, useFamilia } from './contexto';
import { leerFecha } from './fechas';
import { agruparPorDia, destinatario, errorNuevoMensaje, estadoMensaje, etiquetaContacto, horarioTexto, totalSinLeer, vistaPrevia,
  type Contacto, type ConversacionResumen, type Horario, type Mensaje } from './mensajesLogica';
import type { RaizParams } from './navegacionLogica';
import { useTema } from './tema';
import { MensajeError } from './ui';
import { BotonGrande, Cabecera, Hoja, Insignia, Pantalla, SelectorHijo, TituloHoja, Vacio } from './vistas';

// S38 · Mensajes en la app (COM-H03): la familia conversa con el tutor, los docentes de sus hijos y dirección;
// el docente responde desde el celular. Las fotos van como archivo confidencial: solo las ven los de la conversación.

type Nav = NativeStackNavigationProp<RaizParams>;
type Bandeja = { data: ConversacionResumen[]; horario: Horario; contactos: Record<string, Contacto[]> };

const hora = (iso: string) => leerFecha(iso).toLocaleTimeString('es-PE', { hour: '2-digit', minute: '2-digit' });
const cuando = (iso: string) => {
  const f = leerFecha(iso);
  return f.toDateString() === new Date().toDateString() ? hora(iso) : f.toLocaleDateString('es-PE', { day: 'numeric', month: 'short' });
};

function CabeceraVolver({ titulo, subtitulo }: { titulo: string; subtitulo?: string | null }) {
  const nav = useNavigation<Nav>();
  const { c, f } = useTema();
  return (
    <View>
      <Cabecera titulo={titulo} subtitulo={subtitulo} />
      <Pressable accessibilityRole="button" accessibilityLabel="Volver" onPress={() => nav.goBack()} style={{ flexDirection: 'row', alignItems: 'center', gap: 4, padding: 12, backgroundColor: c.tarjeta }}>
        <Ionicons name="chevron-back" size={20} color={c.acento} />
        <Text style={{ color: c.acento, ...f(15, '600') }}>Volver</Text>
      </Pressable>
    </View>
  );
}

/** Tarjeta de acceso a los mensajes con los no leídos (Avisos de la familia, inicio del docente). */
export function AccesoMensajes() {
  const nav = useNavigation<Nav>();
  const { api, grupo, refresco } = useApp();
  const { c, f } = useTema();
  const [sinLeer, setSinLeer] = useState<number | null>(null);
  useFocusEffect(useCallback(() => {
    let vivo = true;
    api.pedir<Bandeja>('/conversaciones').then((r) => vivo && setSinLeer(totalSinLeer(r.data))).catch(() => vivo && setSinLeer(null));
    return () => {
      vivo = false;
    };
  }, [api, refresco]));
  return (
    <Pressable accessibilityRole="button" accessibilityLabel={sinLeer ? `Mensajes, ${sinLeer} sin leer` : 'Mensajes'} onPress={() => nav.navigate('mensajes')}>
      <Hoja>
        <TituloHoja icono="chatbubbles-outline" titulo="Mensajes" derecha={sinLeer ? <Insignia texto={`${sinLeer} sin leer`} tono="bien" /> : <Ionicons name="chevron-forward" size={20} color={c.suave} />} />
        <Text style={{ color: c.suave, ...f(14) }}>
          {grupo === 'familia' ? 'Conversa con el tutor, los docentes de tus hijos y dirección.' : 'Mensajes de las familias de tus secciones.'}
        </Text>
      </Hoja>
    </Pressable>
  );
}

/** Bandeja: conversaciones con el último mensaje y los no leídos; la familia puede empezar una nueva. */
export function BandejaMensajes() {
  const nav = useNavigation<Nav>();
  const { api, grupo } = useApp();
  const { c, f } = useTema();
  const [datos, setDatos] = useState<Bandeja | null>(null);
  const [error, setError] = useState<string | null>(null);
  const [nuevo, setNuevo] = useState(false);
  const cargar = useCallback(() => {
    api.pedir<Bandeja>('/conversaciones').then((r) => { setDatos(r); setError(null); }).catch((e) => setError(e instanceof Error ? e.message : 'No se pudieron leer los mensajes.'));
  }, [api]);
  useFocusEffect(useCallback(() => {
    cargar();
  }, [cargar]));
  const esFamilia = grupo === 'familia';
  return (
    <Pantalla cabecera={<CabeceraVolver titulo="Mensajes" subtitulo={datos ? `Atención: ${horarioTexto(datos.horario)}` : undefined} />}>
      {esFamilia && !nuevo && <BotonGrande titulo="Nuevo mensaje" icono="create-outline" alPulsar={() => setNuevo(true)} />}
      {esFamilia && nuevo && datos && (
        <NuevoMensaje contactos={datos.contactos} horario={datos.horario} alCancelar={() => setNuevo(false)}
          alCrear={(id) => { setNuevo(false); cargar(); nav.navigate('conversacion', { id }); }} />
      )}
      <MensajeError>{error}</MensajeError>
      {datos && !datos.data.length && !nuevo && (
        <Hoja><Vacio texto={esFamilia ? 'Aún no tienes conversaciones. Escribe al tutor o a un docente con «Nuevo mensaje».' : 'Aún no tienes mensajes de las familias.'} /></Hoja>
      )}
      {datos && datos.data.length > 0 && (
        <Hoja estilo={{ padding: 0, gap: 0 }}>
          {datos.data.map((cv, i) => (
            <Pressable key={cv.id} accessibilityRole="button" onPress={() => nav.navigate('conversacion', { id: cv.id })}
              accessibilityLabel={`${cv.con ?? ''}, ${cv.asunto}${cv.sin_leer ? `, ${cv.sin_leer} sin leer` : ''}`}
              style={{ padding: 14, gap: 3, borderTopWidth: i ? 1 : 0, borderColor: c.borde }}>
              <View style={{ flexDirection: 'row', alignItems: 'center', gap: 8 }}>
                <Text style={{ flex: 1, color: c.texto, ...f(16, cv.sin_leer ? '700' : '600') }} numberOfLines={1}>{cv.con ?? 'Conversación'}</Text>
                <Text style={{ color: cv.sin_leer ? c.acento : c.suave, ...f(13, cv.sin_leer ? '700' : '400') }}>{cuando(cv.updated_at)}</Text>
              </View>
              <Text style={{ color: c.texto, ...f(14, '600') }} numberOfLines={1}>{cv.asunto}{cv.alumno ? ` · ${cv.alumno}` : ''}</Text>
              <View style={{ flexDirection: 'row', alignItems: 'center', gap: 8 }}>
                <Text style={{ flex: 1, color: c.suave, ...f(14) }} numberOfLines={1}>{vistaPrevia(cv)}</Text>
                {cv.sin_leer > 0 && (
                  <View style={{ minWidth: 22, height: 22, borderRadius: 11, backgroundColor: c.acento, alignItems: 'center', justifyContent: 'center', paddingHorizontal: 6 }}>
                    <Text style={{ color: c.sobreAcento, ...f(12, '700') }}>{cv.sin_leer}</Text>
                  </View>
                )}
              </View>
            </Pressable>
          ))}
        </Hoja>
      )}
    </Pantalla>
  );
}

function NuevoMensaje({ contactos, horario, alCancelar, alCrear }: { contactos: Record<string, Contacto[]>; horario: Horario; alCancelar: () => void; alCrear: (id: number) => void }) {
  const { api } = useApp();
  const { hijo } = useFamilia();
  const { c, f } = useTema();
  const [elegido, setElegido] = useState<Contacto | null>(null);
  const [asunto, setAsunto] = useState('');
  const [mensaje, setMensaje] = useState('');
  const [enviando, setEnviando] = useState(false);
  const [error, setError] = useState<string | null>(null);
  const lista = hijo ? contactos[String(hijo.id)] ?? [] : [];
  useEffect(() => setElegido(null), [hijo?.id]);
  const campo = { borderWidth: 1, borderColor: c.borde, borderRadius: 12, padding: 12, color: c.texto, backgroundColor: c.tarjeta, ...f(16) };
  return (
    <Hoja>
      <TituloHoja icono="create-outline" titulo="Nuevo mensaje" />
      <SelectorHijo compacto />
      <Text style={{ color: c.suave, ...f(13, '700') }}>PARA</Text>
      {!lista.length && <Vacio texto="La sección de este hijo aún no tiene tutor ni docentes con cuenta." />}
      {lista.map((k) => {
        const e = etiquetaContacto(k);
        const activo = elegido?.user_id === k.user_id && elegido.rol === k.rol;
        return (
          <Pressable key={`${k.rol}-${k.user_id}`} accessibilityRole="radio" accessibilityState={{ selected: activo }} onPress={() => setElegido(k)}
            style={{ flexDirection: 'row', alignItems: 'center', gap: 10, padding: 12, borderRadius: 12, borderWidth: 1, borderColor: activo ? c.acento : c.borde, backgroundColor: activo ? c.suaveAcento : c.tarjeta }}>
            <Ionicons name={activo ? 'radio-button-on' : 'radio-button-off'} size={20} color={activo ? c.acento : c.suave} />
            <View style={{ flex: 1 }}>
              <Text style={{ color: c.texto, ...f(15, '600') }}>{e.titulo}</Text>
              <Text style={{ color: c.suave, ...f(13) }}>{e.detalle}</Text>
            </View>
          </Pressable>
        );
      })}
      <TextInput accessibilityLabel="Asunto" placeholder="Asunto" placeholderTextColor={c.suave} value={asunto} onChangeText={setAsunto} maxLength={200} style={campo} />
      <TextInput accessibilityLabel="Mensaje" placeholder="Escribe tu mensaje" placeholderTextColor={c.suave} value={mensaje} onChangeText={setMensaje} multiline maxLength={5000}
        style={[campo, { minHeight: 110, textAlignVertical: 'top' }]} />
      <Text style={{ color: c.suave, ...f(13) }}>Fuera del horario de atención ({horarioTexto(horario)}) el mensaje se entrega al abrir el colegio.</Text>
      <MensajeError>{error}</MensajeError>
      <BotonGrande titulo="Enviar" icono="send" cargando={enviando} alPulsar={async () => {
        const falta = errorNuevoMensaje({ contacto: elegido, asunto, mensaje });
        if (falta || !hijo || !elegido) return setError(falta ?? 'Elige a tu hijo.');
        setEnviando(true);
        setError(null);
        try {
          const r = await api.pedir<{ id: number }>('/conversaciones', { metodo: 'POST', cuerpo: { alumno_id: hijo.id, ...destinatario(elegido), asunto: asunto.trim(), mensaje: mensaje.trim() } });
          alCrear(r.id);
        } catch (e) {
          setError(e instanceof Error ? e.message : 'No se pudo enviar.');
        } finally {
          setEnviando(false);
        }
      }} />
      <Pressable accessibilityRole="button" onPress={alCancelar} style={{ alignItems: 'center', padding: 8 }}>
        <Text style={{ color: c.acento, ...f(15, '600') }}>Cancelar</Text>
      </Pressable>
    </Hoja>
  );
}

type Conversacion = { id: number; asunto: string; cerrada: boolean; con: string; alumno: string | null; mensajes: Mensaje[]; horario: Horario };

/** Conversación tipo chat: burbujas por día, foto adjunta y estado de cada mensaje propio (se actualiza cada 10 s). */
export function ConversacionPantalla() {
  const { params } = useRoute<RouteProp<RaizParams, 'conversacion'>>();
  const { api, grupo } = useApp();
  const { c, f } = useTema();
  const abajo = useSafeAreaInsets().bottom;
  const [datos, setDatos] = useState<Conversacion | null>(null);
  const [texto, setTexto] = useState('');
  const [enviando, setEnviando] = useState(false);
  const [error, setError] = useState<string | null>(null);
  const lista = useRef<ScrollView>(null);
  const cargar = useCallback(() => {
    api.pedir<Conversacion>(`/conversaciones/${params.id}`).then((r) => { setDatos(r); setError(null); })
      .catch((e) => setError(e instanceof Error ? e.message : 'No se pudo abrir la conversación.'));
  }, [api, params.id]);
  useFocusEffect(useCallback(() => {
    cargar();
    const t = setInterval(cargar, 10000);
    return () => clearInterval(t);
  }, [cargar]));

  const enviar = async (cuerpo: { contenido?: string; archivo_id?: number }) => {
    setEnviando(true);
    setError(null);
    try {
      const r = await api.pedir<Conversacion & { entregado: boolean }>(`/conversaciones/${params.id}/mensajes`, { metodo: 'POST', cuerpo });
      setDatos(r);
      if (cuerpo.contenido) setTexto('');
      if (!r.entregado) setError(`Se entregará en el horario de atención (${horarioTexto(r.horario)}).`);
    } catch (e) {
      setError(e instanceof Error ? e.message : 'No se pudo enviar.');
    } finally {
      setEnviando(false);
    }
  };

  const adjuntar = async (camara: boolean) => {
    const permiso = camara ? await ImagePicker.requestCameraPermissionsAsync() : await ImagePicker.requestMediaLibraryPermissionsAsync();
    if (!permiso.granted) return setError(camara ? 'Permite el uso de la cámara para enviar una foto.' : 'Permite el acceso a tus fotos para enviar una.');
    const r = camara ? await ImagePicker.launchCameraAsync({ mediaTypes: ['images'], quality: 0.6 }) : await ImagePicker.launchImageLibraryAsync({ mediaTypes: ['images'], quality: 0.6 });
    const foto = r.canceled ? null : r.assets[0];
    if (!foto) return;
    setEnviando(true);
    try {
      const fd = new FormData();
      fd.append('archivo', { uri: foto.uri, name: foto.fileName ?? 'foto.jpg', type: foto.mimeType ?? 'image/jpeg' } as unknown as Blob);
      fd.append('confidencial', '1');
      const archivo = await api.pedir<{ id: number }>('/archivos', { metodo: 'POST', cuerpo: fd });
      await enviar({ archivo_id: archivo.id, ...(texto.trim() ? { contenido: texto.trim() } : {}) });
    } catch (e) {
      setError(e instanceof Error ? e.message : 'No se pudo enviar la foto.');
      setEnviando(false);
    }
  };

  const grupos = datos ? agruparPorDia(datos.mensajes) : [];
  return (
    <KeyboardAvoidingView style={{ flex: 1, backgroundColor: c.fondo }} behavior={Platform.OS === 'ios' ? 'padding' : undefined}>
      <CabeceraVolver titulo={datos?.con || 'Conversación'} subtitulo={datos ? `${datos.asunto}${datos.alumno ? ` · ${datos.alumno}` : ''}` : undefined} />
      <ScrollView ref={lista} contentContainerStyle={{ padding: 14, gap: 8 }} onContentSizeChange={() => lista.current?.scrollToEnd({ animated: false })}>
        {grupos.map((g) => (
          <View key={g.dia} style={{ gap: 8 }}>
            <Text style={{ alignSelf: 'center', color: c.suave, backgroundColor: c.tarjeta, paddingHorizontal: 10, paddingVertical: 3, borderRadius: 999, ...f(12, '600') }}>{g.dia}</Text>
            {g.mensajes.map((m) => <Burbuja key={m.id} mensaje={m} />)}
          </View>
        ))}
        {datos && !datos.mensajes.length && <Vacio texto="Sin mensajes todavía." />}
      </ScrollView>
      <MensajeError>{error}</MensajeError>
      {datos?.cerrada ? (
        <Text style={{ color: c.suave, textAlign: 'center', padding: 14, paddingBottom: 14 + abajo, ...f(14) }}>La conversación está cerrada.</Text>
      ) : (
        <View style={{ flexDirection: 'row', alignItems: 'flex-end', gap: 8, padding: 10, paddingBottom: 10 + abajo, backgroundColor: c.tarjeta, borderTopWidth: 1, borderColor: c.borde }}>
          <Pressable accessibilityRole="button" accessibilityLabel="Tomar foto" disabled={enviando} onPress={() => void adjuntar(true)} hitSlop={6} style={{ padding: 8 }}>
            <Ionicons name="camera-outline" size={24} color={c.acento} />
          </Pressable>
          <Pressable accessibilityRole="button" accessibilityLabel="Enviar una foto de la galería" disabled={enviando} onPress={() => void adjuntar(false)} hitSlop={6} style={{ padding: 8 }}>
            <Ionicons name="image-outline" size={24} color={c.acento} />
          </Pressable>
          <TextInput accessibilityLabel="Escribe un mensaje" placeholder={grupo === 'docente' ? 'Responder…' : 'Escribe un mensaje…'} placeholderTextColor={c.suave}
            value={texto} onChangeText={setTexto} multiline maxLength={5000}
            style={{ flex: 1, maxHeight: 120, borderWidth: 1, borderColor: c.borde, borderRadius: 20, paddingHorizontal: 14, paddingVertical: 9, color: c.texto, backgroundColor: c.fondo, ...f(16) }} />
          <Pressable accessibilityRole="button" accessibilityLabel="Enviar" disabled={enviando || !texto.trim()} onPress={() => void enviar({ contenido: texto.trim() })}
            style={{ width: 44, height: 44, borderRadius: 22, backgroundColor: c.acento, alignItems: 'center', justifyContent: 'center', opacity: enviando || !texto.trim() ? 0.5 : 1 }}>
            <Ionicons name="send" size={20} color={c.sobreAcento} />
          </Pressable>
        </View>
      )}
    </KeyboardAvoidingView>
  );
}

function Burbuja({ mensaje: m }: { mensaje: Mensaje }) {
  const { c, f, t } = useTema();
  const estado = estadoMensaje(m);
  return (
    <View style={{ alignSelf: m.mio ? 'flex-end' : 'flex-start', maxWidth: '84%', gap: 2 }}>
      {!m.mio && <Text style={{ color: c.suave, ...f(12, '600'), marginLeft: 6 }}>{m.autor}</Text>}
      <View style={{ backgroundColor: m.mio ? c.acento : c.tarjeta, borderRadius: 16, borderBottomRightRadius: m.mio ? 4 : 16, borderBottomLeftRadius: m.mio ? 16 : 4,
        padding: 10, gap: 6, borderWidth: m.mio ? 0 : 1, borderColor: c.borde }}>
        {m.archivo_id !== null && (m.es_imagen ? <FotoMensaje archivoId={m.archivo_id} /> : <Adjunto archivoId={m.archivo_id} nombre={m.adjunto} mio={m.mio} />)}
        {!!m.contenido && <Text style={{ color: m.mio ? c.sobreAcento : c.texto, ...f(16), lineHeight: t(22) }}>{m.contenido}</Text>}
        <Text style={{ alignSelf: 'flex-end', color: m.mio ? c.sobreAcento : c.suave, opacity: 0.85, ...f(11) }}>
          {hora(m.mio ? m.created_at : m.entregar_at)}{estado ? ` · ${estado}` : ''}
        </Text>
      </View>
    </View>
  );
}

function useEnlace(archivoId: number): string | null {
  const { api } = useApp();
  const [url, setUrl] = useState<string | null>(null);
  useEffect(() => {
    let vivo = true;
    api.pedir<{ url: string }>(`/archivos/${archivoId}/enlace`).then((r) => vivo && setUrl(r.url)).catch(() => undefined);
    return () => {
      vivo = false;
    };
  }, [api, archivoId]);
  return url;
}

function FotoMensaje({ archivoId }: { archivoId: number }) {
  const url = useEnlace(archivoId);
  const { c } = useTema();
  return (
    <Pressable accessibilityRole="imagebutton" accessibilityLabel="Foto adjunta, tocar para abrir" disabled={!url} onPress={() => url && void Linking.openURL(url)}>
      {url ? <Image source={{ uri: url }} style={{ width: 220, height: 220, borderRadius: 10, backgroundColor: c.borde }} contentFit="cover" />
        : <View style={{ width: 220, height: 220, borderRadius: 10, backgroundColor: c.borde }} />}
    </Pressable>
  );
}

function Adjunto({ archivoId, nombre, mio }: { archivoId: number; nombre: string | null; mio: boolean }) {
  const url = useEnlace(archivoId);
  const { c, f } = useTema();
  const color = mio ? c.sobreAcento : c.acento;
  return (
    <Pressable accessibilityRole="link" disabled={!url} onPress={() => url && void Linking.openURL(url)} style={{ flexDirection: 'row', alignItems: 'center', gap: 6 }}>
      <Ionicons name="document-attach-outline" size={20} color={color} />
      <Text style={{ color, ...f(15, '600'), textDecorationLine: 'underline' }} numberOfLines={1}>{nombre ?? 'Archivo adjunto'}</Text>
    </Pressable>
  );
}
