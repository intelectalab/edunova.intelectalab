import 'package:edunova_app/main.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('muestra la marca y el estado del servidor, y deja volver a consultar', (tester) async {
    var consultas = 0;
    final respuestas = [EstadoServidor.sinConexion, EstadoServidor.enLinea];
    await tester.pumpWidget(EdunovaApp(comprobar: () async => respuestas[consultas++]));
    await tester.pumpAndSettle();
    expect(find.text('Edunova'), findsOneWidget);
    expect(find.text('Sin conexión con el servidor'), findsOneWidget);

    await tester.tap(find.widgetWithText(FilledButton, 'Volver a consultar'));
    await tester.pumpAndSettle();
    expect(find.text('Conectado con el servidor'), findsOneWidget);
    expect(consultas, 2);
  });
}
