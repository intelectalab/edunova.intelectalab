import type { ReactElement } from 'react';
import { Pressable, RefreshControl, Text, View } from 'react-native';
import { Ionicons } from '@expo/vector-icons';
import { useNavigation, useRoute, type CompositeNavigationProp, type RouteProp } from '@react-navigation/native';
import type { BottomTabNavigationProp } from '@react-navigation/bottom-tabs';
import type { NativeStackNavigationProp } from '@react-navigation/native-stack';
import { AsistenciaApp, EstadoConexion, PuertaQrApp } from './academico';
import { useEstadoCola } from './colaDispositivo';
import { PaseComedorApp } from './comedor';
import { useApp } from './contexto';
import { funcionesOperacion, funcionOperacion, textoConexion, type ClaveOperacion, type PestanasParams, type RaizParams } from './navegacionLogica';
import { EnfermeriaApp, RecorridoApp } from './personal';
import { PorteriaApp } from './porteria';
import { TONOS, useTema } from './tema';
import { MensajeError } from './ui';
import { BannerAnuncio, Cabecera, Hoja, Pantalla, Vacio, type Icono } from './vistas';

// S38 · Inicio de operación (auxiliar, portería, movilidad, enfermería, comedor): botones grandes según el
// rol, y el estado de la conexión con lo que falta enviar siempre a la vista (se trabaja sin señal).

type Nav = CompositeNavigationProp<BottomTabNavigationProp<PestanasParams>, NativeStackNavigationProp<RaizParams>>;

/** Barra fija con la conexión y los registros guardados en el teléfono que faltan enviar. */
export function BarraConexion() {
  const red = useEstadoCola();
  const { f } = useTema();
  const { texto, tono } = textoConexion(red.enLinea, red.pendientes, red.sincronizando);
  const k = TONOS[tono];
  return (
    <View accessibilityLiveRegion="polite" accessibilityLabel={texto}
      style={{ flexDirection: 'row', alignItems: 'center', gap: 8, backgroundColor: k.fondo, paddingHorizontal: 14, paddingVertical: 10, borderRadius: 12 }}>
      <Ionicons name={red.enLinea ? 'cloud-done-outline' : 'cloud-offline-outline'} size={20} color={k.texto} />
      <Text style={{ flex: 1, color: k.texto, ...f(15, '700') }}>{texto}</Text>
    </View>
  );
}

export function InicioOperacion() {
  const nav = useNavigation<Nav>();
  const { colegio, estado, vista, aviso, refrescar } = useApp();
  const { c, f } = useTema();
  const funciones = funcionesOperacion(colegio.roles, colegio.modulos);
  return (
    <Pantalla cabecera={<Cabecera subtitulo={vista?.bienvenida} alPerfil={() => nav.navigate('perfil')} />}
      refresco={<RefreshControl refreshing={false} onRefresh={refrescar} tintColor={c.acento} colors={[c.acento]} />}>
      <BarraConexion />
      {aviso && <Hoja><Text style={{ color: c.texto, ...f(15) }}>{aviso}</Text></Hoja>}
      {colegio.estado === 'suspendido' && <MensajeError>El acceso del colegio está pausado. Comunícate con el colegio.</MensajeError>}
      <Text style={{ color: c.texto, ...f(20, '700') }}>Hola, {estado.usuario.nombres}</Text>
      {!funciones.length && <Hoja><Vacio texto="Tu rol no tiene funciones en la app con los módulos que usa el colegio. Tu trabajo está en la web." /></Hoja>}
      <View style={{ gap: 12 }}>
        {funciones.map((fn) => (
          <Pressable key={fn.clave} accessibilityRole="button" accessibilityLabel={`${fn.titulo}. ${fn.detalle}`} onPress={() => nav.navigate('operacion', { clave: fn.clave })}
            style={({ pressed }) => ({ flexDirection: 'row', alignItems: 'center', gap: 14, minHeight: 84, padding: 16, borderRadius: 18, backgroundColor: c.acento, opacity: pressed ? 0.85 : 1 })}>
            <View style={{ width: 52, height: 52, borderRadius: 14, backgroundColor: 'rgba(255,255,255,0.18)', alignItems: 'center', justifyContent: 'center' }}>
              <Ionicons name={fn.icono as Icono} size={30} color={c.sobreAcento} />
            </View>
            <View style={{ flex: 1 }}>
              <Text style={{ color: c.sobreAcento, ...f(19, '700') }}>{fn.titulo}</Text>
              <Text style={{ color: c.sobreAcento, opacity: 0.9, ...f(14) }}>{fn.detalle}</Text>
            </View>
            <Ionicons name="chevron-forward" size={24} color={c.sobreAcento} />
          </Pressable>
        ))}
      </View>
      <EstadoConexion color={c.acento} />
      <BannerAnuncio />
    </Pantalla>
  );
}

/** La función elegida, encima del inicio, con la barra de conexión arriba. */
export function FuncionOperacionPantalla() {
  const { params } = useRoute<RouteProp<RaizParams, 'operacion'>>();
  const nav = useNavigation<Nav>();
  const { api, color } = useApp();
  const { c, f } = useTema();
  const fn = funcionOperacion(params.clave);
  const contenido: Record<ClaveOperacion, ReactElement> = {
    asistencia: <AsistenciaApp api={api} color={color} />,
    puerta: <PuertaQrApp api={api} color={color} />,
    porteria: <PorteriaApp api={api} color={color} />,
    recorrido: <RecorridoApp api={api} color={color} />,
    topico: <EnfermeriaApp api={api} color={color} />,
    comedor: <PaseComedorApp api={api} color={color} />,
  };
  return (
    <Pantalla cabecera={
      <View>
        <Cabecera titulo={fn.titulo} />
        <Pressable accessibilityRole="button" accessibilityLabel="Volver" onPress={() => nav.goBack()} style={{ flexDirection: 'row', alignItems: 'center', gap: 4, padding: 12, backgroundColor: c.tarjeta }}>
          <Ionicons name="chevron-back" size={20} color={c.acento} />
          <Text style={{ color: c.acento, ...f(15, '600') }}>Volver</Text>
        </Pressable>
      </View>
    }>
      <BarraConexion />
      {contenido[params.clave]}
      <EstadoConexion color={color} />
    </Pantalla>
  );
}
