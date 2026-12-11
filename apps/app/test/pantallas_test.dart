import 'package:edunova_app/main.dart';
import 'package:edunova_app/nucleo/sesion.dart';
import 'package:edunova_app/pantallas/perfil.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'apoyo.dart';

/// Deja avanzar el reloj de la prueba para que dio entregue las respuestas del servidor falso.
Future<void> esperar(WidgetTester t) async {
  for (var i = 0; i < 3; i++) {
    await t.pump(const Duration(milliseconds: 500));
  }
  await t.pumpAndSettle();
}

Future<void> abrir(WidgetTester t, TelefonoFalso tel, ServidorFalso srv) async {
  // Pantalla de teléfono alta (412 × 915) para que el perfil quepa casi entero.
  t.view
    ..physicalSize = const Size(1236, 2745)
    ..devicePixelRatio = 3;
  addTearDown(t.view.reset);
  await t.pumpWidget(ProviderScope(overrides: falsos(tel, srv), child: const EdunovaApp()));
  await esperar(t);
}

Map<String, Object?> vista() => {
  'marca': {'nombre': 'IEP Los Andes', 'color_primario': '#047857', 'tiene_logo': false},
  'bienvenida': 'Bienvenidos al año escolar',
  'tarjetas': ['pension', 'asistencia', 'notas', 'tareas', 'comunicado', 'banner', 'servicios'],
  'servicios_ocultos': <String>[],
  'banner': {'titulo': 'Feria de ciencias', 'texto': 'Este viernes', 'tiene_imagen': false},
  'version': 2,
};

void main() {
  testWidgets('ingresa con DNI y contraseña y muestra el error de Laravel', (t) async {
    final srv = ServidorFalso({
      'POST /auth/ingresar': (_) => (
        422,
        {
          'errors': {
            'usuario': ['Los datos no coinciden.'],
          },
        },
      ),
    });
    await abrir(t, TelefonoFalso(), srv);
    expect(find.text('Ingresa con tu DNI o correo. Es la misma cuenta que usas en la web del colegio.'), findsOneWidget);
    final boton = find.widgetWithText(FilledButton, 'Ingresar');
    expect(t.widget<FilledButton>(boton).onPressed, isNull);

    await t.enterText(find.byKey(const Key('usuario')), ' 12345678 ');
    await t.enterText(find.byKey(const Key('clave')), 'clave');
    await t.pump();
    await t.tap(boton);
    await esperar(t);
    expect(find.text('Los datos no coinciden.'), findsOneWidget);
    expect(srv.pedidos.single.data, containsPair('usuario', '12345678'));
  });

  testWidgets('recuperar la contraseña muestra el mensaje del servidor', (t) async {
    final srv = ServidorFalso({
      'POST /auth/recuperar': (_) => (200, {'message': 'Si tus datos están registrados, te enviamos un enlace.'}),
    });
    await abrir(t, TelefonoFalso(), srv);
    await t.enterText(find.byKey(const Key('usuario')), '12345678');
    await t.tap(find.text('¿Olvidaste tu contraseña?'));
    await t.pumpAndSettle();
    await t.tap(find.text('Enviar enlace'));
    await esperar(t);
    expect(find.byKey(const Key('hecho')), findsOneWidget);
    expect(srv.pedidos.single.data, {'usuario': '12345678'});
  });

  testWidgets('la familia ve sus pestañas, la bienvenida y el anuncio del colegio', (t) async {
    final srv = ServidorFalso({
      'GET /auth/yo': (_) => (200, sesion(activo: colegio())),
      'GET /app/vista': (_) => (200, vista()),
      'GET /app/familia': (_) => (200, {'hijos': <Object>[], 'comunicados_sin_leer': 0, 'modulos': <String>[]}),
    });
    await abrir(t, TelefonoFalso()..token = 'T1', srv);
    for (final p in ['Inicio', 'Pagos', 'Académico', 'Avisos', 'Perfil']) {
      expect(find.descendant(of: find.byType(NavigationBar), matching: find.text(p)), findsOneWidget);
    }
    expect(find.text('Bienvenidos al año escolar'), findsOneWidget);
    expect(find.text('Feria de ciencias'), findsOneWidget);
    expect(find.text('Tu cuenta aún no tiene hijos vinculados. Comunícate con secretaría del colegio.'), findsOneWidget);
  });

  testWidgets('en el perfil cambia de modo, agranda la letra y cierra sesión', (t) async {
    final tel = TelefonoFalso()..token = 'T1';
    final srv = ServidorFalso({
      'GET /auth/yo': (_) => (
        200,
        sesion(
          activo: colegio(roles: ['apoderado', 'docente'], modulos: ['CAL']),
        ),
      ),
      'GET /app/vista': (_) => (200, vista()),
      'GET /auth/notificaciones/preferencias': (_) => (
        200,
        {
          'data': [
            {'tipo': 'comunicados', 'nombre': 'Comunicados', 'push': true},
          ],
        },
      ),
      'POST /auth/salir': (_) => (200, {'message': 'Sesión cerrada.'}),
      'GET /app/docente': (_) => (
        200,
        {
          'docente': {'id': 1, 'nombres': 'Ana', 'apellidos': 'Pérez'},
          'clases_hoy': <Object>[],
          'secciones': <Object>[],
          'tutor_de': <String>[],
          'por_revisar': 0,
          'modulos': ['CAL'],
        },
      ),
    });
    await abrir(t, tel, srv);
    await t.tap(find.descendant(of: find.byType(NavigationBar), matching: find.text('Perfil')));
    await t.pumpAndSettle();
    expect(find.text('Usar la app como'), findsOneWidget);
    await t.ensureVisible(find.text('Comunicados'));
    await t.pumpAndSettle();
    expect(find.text('Comunicados'), findsOneWidget);

    await t.ensureVisible(find.text('Grande'));
    await t.pumpAndSettle();
    await t.tap(find.text('Grande'));
    await t.pumpAndSettle();
    expect(tel.preferencias[claveAccesibilidad], contains('1.25'));

    await t.ensureVisible(find.text('Docente'));
    await t.pumpAndSettle();
    await t.tap(find.text('Docente'));
    await t.pumpAndSettle();
    // El docente vuelve al inicio con sus pestañas (sin aula: el colegio no tiene el módulo).
    for (final p in ['Inicio', 'Asistencia', 'Conducta', 'Perfil']) {
      expect(find.descendant(of: find.byType(NavigationBar), matching: find.text(p)), findsOneWidget);
    }
    expect(find.text('Hoy no tienes clases en el horario.'), findsOneWidget);

    await t.tap(find.descendant(of: find.byType(NavigationBar), matching: find.text('Perfil')));
    await t.pumpAndSettle();
    await t.scrollUntilVisible(
      find.text('Cerrar sesión'),
      300,
      scrollable: find.descendant(of: find.byType(PerfilPantalla), matching: find.byType(Scrollable)).first,
    );
    await t.pumpAndSettle();
    await t.tap(find.text('Cerrar sesión'));
    await esperar(t);
    expect(find.text('Edunova'), findsOneWidget);
    expect(tel.token, isNull);
  });
}
