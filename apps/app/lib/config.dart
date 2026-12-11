/// Dirección de la API (termina en /api/v1). Se elige al compilar:
///   flutter build apk --dart-define=API_URL=https://edunova.intelectalab.com/api/v1
/// En el emulador de Android, «localhost» de la computadora es 10.0.2.2.
const apiUrl = String.fromEnvironment('API_URL', defaultValue: 'http://10.0.2.2:8100/api/v1');

/// La versión final solo habla con el servidor por https (el token y los datos de los alumnos viajan cifrados).
bool apiSegura(String url, {required bool versionFinal}) => !versionFinal || url.startsWith('https://');
