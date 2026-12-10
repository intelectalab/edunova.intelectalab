/// Dirección de la API (termina en /api/v1). Se elige al compilar:
///   flutter build apk --dart-define=API_URL=https://edunova.intelectalab.com/api/v1
/// En el emulador de Android, «localhost» de la computadora es 10.0.2.2.
const apiUrl = String.fromEnvironment('API_URL', defaultValue: 'http://10.0.2.2:8100/api/v1');
