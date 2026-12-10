import { RefreshControl, Text } from 'react-native';
import { useNavigation } from '@react-navigation/native';
import type { BottomTabNavigationProp } from '@react-navigation/bottom-tabs';
import { EstadoConexion } from './academico';
import { useApp } from './contexto';
import type { PestanasParams } from './navegacionLogica';
import { useTema } from './tema';
import { MensajeError } from './ui';
import { BannerAnuncio, Cabecera, Hoja, Pantalla, Vacio } from './vistas';

/**
 * Inicio de oficina hasta que se rehaga en S39 (resumen de dirección). Familia, alumno, docente y operación
 * (S38, operacionApp.tsx) tienen sus propias pantallas.
 */
export function PanelRol() {
  const nav = useNavigation<BottomTabNavigationProp<PestanasParams>>();
  const { colegio, color, aviso, estado, vista, refrescar } = useApp();
  const { c, f } = useTema();
  return (
    <Pantalla cabecera={<Cabecera subtitulo={vista?.bienvenida} alPerfil={() => nav.navigate('perfil')} />}
      refresco={<RefreshControl refreshing={false} onRefresh={refrescar} tintColor={c.acento} colors={[c.acento]} />}>
      {aviso && <Hoja><Text style={{ color: c.texto, ...f(15) }}>{aviso}</Text></Hoja>}
      {colegio.estado === 'suspendido' && <MensajeError>El acceso del colegio está pausado. Comunícate con el colegio.</MensajeError>}
      <EstadoConexion color={color} />
      <BannerAnuncio />
      <Hoja>
        <Text style={{ color: c.texto, ...f(17, '700') }}>Hola, {estado.usuario.nombres}</Text>
        <Vacio texto="Tu trabajo diario está en la web del colegio. Aquí recibes los avisos y puedes configurarlos en tu perfil." />
      </Hoja>
    </Pantalla>
  );
}
