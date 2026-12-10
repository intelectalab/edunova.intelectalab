// Lectura segura del JSON de la API (el análisis exige conversiones explícitas).

typedef Json = Map<String, dynamic>;

Json mapa(Object? v) => v is Map ? v.cast<String, dynamic>() : <String, dynamic>{};

List<Json> lista(Object? v) => v is List ? v.map(mapa).toList() : <Json>[];

List<String> textos(Object? v) => v is List ? v.whereType<String>().toList() : <String>[];

List<String>? textosONulo(Object? v) => v is List ? v.whereType<String>().toList() : null;
