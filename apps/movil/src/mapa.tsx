import { useState } from 'react';
import { Text, View } from 'react-native';
import { Image } from 'expo-image';
import { Ionicons } from '@expo/vector-icons';
import { ATRIBUCION, PLANTILLA_MOSAICOS, reducirTrazo, TAMANO_MOSAICO, vistaMapa, type Punto } from './mapaLogica';
import { useTema } from './tema';

// OpenStreetMap pide identificar la aplicación en cada mosaico; la plantilla se cambia con EXPO_PUBLIC_MAPA_MOSAICOS.
const PLANTILLA = process.env.EXPO_PUBLIC_MAPA_MOSAICOS || PLANTILLA_MOSAICOS;
const CABECERAS = { 'User-Agent': 'EdunovaApp/1.0 (app escolar)' };

/**
 * S38 · Mapa de la movilidad (MOV-H06): la unidad en vivo, el paradero del hijo y el camino recorrido,
 * dibujados sobre mosaicos de OpenStreetMap sin librería nativa de mapas.
 */
export function MapaMovilidad({ unidad, paradero, trazo = [], alto = 220 }: { unidad: Punto | null; paradero: Punto | null; trazo?: [number, number][]; alto?: number }) {
  const { c, f } = useTema();
  const [ancho, setAncho] = useState(0);
  const camino = reducirTrazo(trazo);
  const puntos = [unidad, paradero].filter((p): p is Punto => !!p);
  const vista = vistaMapa(puntos, ancho, alto, PLANTILLA);
  const descripcion = unidad && paradero ? 'Mapa con la movilidad y tu paradero' : unidad ? 'Mapa con la movilidad' : 'Mapa con tu paradero';
  return (
    <View accessible accessibilityRole="image" accessibilityLabel={descripcion} onLayout={(e) => setAncho(Math.round(e.nativeEvent.layout.width))}
      style={{ height: alto, borderRadius: 14, overflow: 'hidden', backgroundColor: '#e5e7eb', borderWidth: 1, borderColor: c.borde }}>
      {vista && (
        <>
          {vista.mosaicos.map((m) => (
            <Image key={`${m.z}-${m.x}-${m.y}-${m.izquierda}`} source={{ uri: m.url, headers: CABECERAS }} cachePolicy="disk" transition={150}
              style={{ position: 'absolute', left: m.izquierda, top: m.arriba, width: TAMANO_MOSAICO, height: TAMANO_MOSAICO }} />
          ))}
          {camino.map((p, i) => {
            const q = vista.ubicar(p);
            return <View key={i} style={{ position: 'absolute', left: q.izquierda - 3, top: q.arriba - 3, width: 6, height: 6, borderRadius: 3, backgroundColor: c.acento, opacity: 0.35 + (0.5 * i) / Math.max(camino.length, 1) }} />;
          })}
          {paradero && <Marcador punto={vista.ubicar(paradero)} icono="home" fondo="#ffffff" color={c.acento} borde={c.acento} />}
          {unidad && <Marcador punto={vista.ubicar(unidad)} icono="bus" fondo={c.acento} color={c.sobreAcento} borde="#ffffff" />}
        </>
      )}
      <View style={{ position: 'absolute', right: 0, bottom: 0, backgroundColor: 'rgba(255,255,255,0.85)', paddingHorizontal: 6, paddingVertical: 2, borderTopLeftRadius: 6 }}>
        <Text style={{ color: '#374151', ...f(10) }}>{ATRIBUCION}</Text>
      </View>
    </View>
  );
}

function Marcador({ punto, icono, fondo, color, borde }: { punto: { izquierda: number; arriba: number }; icono: 'bus' | 'home'; fondo: string; color: string; borde: string }) {
  return (
    <View style={{ position: 'absolute', left: punto.izquierda - 17, top: punto.arriba - 17, width: 34, height: 34, borderRadius: 17, backgroundColor: fondo,
      alignItems: 'center', justifyContent: 'center', borderWidth: 2, borderColor: borde, elevation: 3,
      shadowColor: '#000', shadowOpacity: 0.25, shadowRadius: 3, shadowOffset: { width: 0, height: 1 } }}>
      <Ionicons name={icono} size={18} color={color} />
    </View>
  );
}
