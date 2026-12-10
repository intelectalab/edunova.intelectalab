// Cada aviso push trae `pantalla` (y a veces `id`): la app abre la pantalla relacionada.
// `origen` conserva la pantalla pedida para abrir la pestaña que corresponde (navegacion.dart).

class Destino {
  const Destino({this.id, this.tipo, this.aviso, this.origen});

  final int? id;
  final String? tipo;

  /// Título del aviso, para mostrarlo cuando no hay una pantalla propia.
  final String? aviso;
  final String? origen;

  @override
  bool operator ==(Object other) => other is Destino && other.id == id && other.tipo == tipo && other.aviso == aviso && other.origen == origen;

  @override
  int get hashCode => Object.hash(id, tipo, aviso, origen);
}

final _numero = RegExp(r'^\d+$');

Destino destinoDeAviso(Map<String, dynamic>? datos, [String? titulo]) {
  final pantalla = datos?['pantalla'];
  final id = datos?['id'];
  final tipo = datos?['tipo'];
  return Destino(
    id: id is int ? id : (id is String && _numero.hasMatch(id) ? int.parse(id) : null),
    tipo: tipo is String ? tipo : null,
    aviso: titulo,
    origen: pantalla is String ? pantalla : null,
  );
}
