// Vista de la app elegida por el colegio en la web (GET /app/vista).

import 'json.dart';

enum ClaveTarjeta { pension, asistencia, notas, tareas, comunicado, banner, servicios }

class BannerApp {
  const BannerApp({this.titulo, this.texto, this.enlace, this.textoEnlace, this.tieneImagen = false});

  factory BannerApp.desde(Json j) => BannerApp(
    titulo: j['titulo'] as String?,
    texto: j['texto'] as String?,
    enlace: j['enlace'] as String?,
    textoEnlace: j['texto_enlace'] as String?,
    tieneImagen: j['tiene_imagen'] == true,
  );

  final String? titulo;
  final String? texto;
  final String? enlace;
  final String? textoEnlace;
  final bool tieneImagen;
}

class VistaApp {
  const VistaApp({
    required this.nombre,
    this.colorPrimario,
    this.tieneLogo = false,
    this.bienvenida,
    this.tarjetas = const [],
    this.serviciosOcultos = const [],
    this.banner,
    this.version = 0,
  });

  factory VistaApp.desde(Json j) {
    final marca = mapa(j['marca']);
    return VistaApp(
      nombre: marca['nombre'] as String? ?? '',
      colorPrimario: marca['color_primario'] as String?,
      tieneLogo: marca['tiene_logo'] == true,
      bienvenida: j['bienvenida'] as String?,
      tarjetas: textos(j['tarjetas']),
      serviciosOcultos: textos(j['servicios_ocultos']),
      banner: j['banner'] == null ? null : BannerApp.desde(mapa(j['banner'])),
      version: (j['version'] as num?)?.toInt() ?? 0,
    );
  }

  final String nombre;
  final String? colorPrimario;
  final bool tieneLogo;
  final String? bienvenida;
  final List<String> tarjetas;
  final List<String> serviciosOcultos;
  final BannerApp? banner;
  final int version;
}

/// Tarjetas del inicio en el orden del colegio; sin vista (o si no se pudo leer), las de siempre.
List<ClaveTarjeta> ordenInicio(List<String>? tarjetas) {
  if (tarjetas == null) return ClaveTarjeta.values;
  final orden = <ClaveTarjeta>[];
  for (final t in tarjetas) {
    final clave = ClaveTarjeta.values.where((c) => c.name == t).firstOrNull;
    if (clave != null && !orden.contains(clave)) orden.add(clave);
  }
  return orden;
}

final _http = RegExp(r'^https?://', caseSensitive: false);

/// Enlace del anuncio que se puede abrir: solo http(s), para no abrir esquemas raros en el teléfono.
String? enlaceSeguro(String? enlace) => enlace != null && _http.hasMatch(enlace.trim()) ? enlace.trim() : null;
