// Dirección y oficina (S39, F6): textos del resumen de GET /app/oficina. Cada bloque llega solo si el colegio
// tiene el módulo y la persona el permiso; los que faltan llegan en null y no se muestran.

import 'familia.dart' show numero;
import 'navegacion.dart' show Tono;

/// Lo recaudado en el mes frente al mismo tramo del mes anterior: «+12 % frente al mes anterior».
({String texto, Tono tono})? variacion(Object? actual, Object? anterior) {
  final a = numero(actual);
  final b = numero(anterior);
  if (b <= 0) return null;
  final p = ((a - b) * 100 / b).round();
  if (p == 0) return (texto: 'Igual que el mes anterior a la fecha', tono: Tono.neutro);
  return (texto: '${p > 0 ? '+' : ''}$p % frente al mes anterior a la fecha', tono: p > 0 ? Tono.bien : Tono.atencion);
}

/// Tono de la asistencia del día: 90 % o más bien, 80 a 89 atención, menos mal.
Tono tonoAsistencia(Object? porcentaje) {
  if (porcentaje == null) return Tono.neutro;
  final p = numero(porcentaje);
  return p >= 90 ? Tono.bien : (p >= 80 ? Tono.atencion : Tono.mal);
}

/// «1 falta» / «3 faltas».
String plural(int n, String uno, String varios) => '$n ${n == 1 ? uno : varios}';

/// Rango de días de una justificación: «5 de mayo» o «5 al 7 de mayo».
String rangoDias(String desde, String hasta, String Function(String) fecha) => desde == hasta ? fecha(desde) : '${fecha(desde)} al ${fecha(hasta)}';
