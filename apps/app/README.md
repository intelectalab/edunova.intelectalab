# App de Edunova (Flutter)

Reemplaza a la app de React Native (`apps/movil`); mientras convivan se instala como `pe.edunova.app.flutter`.

```sh
flutter pub get
flutter test
flutter run --dart-define=API_URL=http://10.0.2.2:8100/api/v1   # emulador contra la API local
flutter build apk --release --dart-define=API_URL=https://edunova.intelectalab.com/api/v1
```

- Colores: `lib/tema/tokens.dart` se genera desde `packages/tokens/tokens.json` con `dart run tool/generar_tokens.dart`
  (el CI falla si no está al día).
- Letras: Lexend y Source Sans 3 en `assets/fuentes` (licencia OFL).
