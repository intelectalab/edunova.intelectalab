import 'package:edunova_app/logica/navegacion.dart';
import 'package:edunova_app/nucleo/api.dart';
import 'package:edunova_app/nucleo/sesion.dart';
import 'package:flutter_test/flutter_test.dart';

import 'apoyo.dart';

void main() {
  group('cliente de la API', () {
    test('envía el token y el colegio activo, y devuelve el JSON', () async {
      final srv = ServidorFalso({
        'GET /auth/yo': (_) => (200, {'ok': true}),
      });
      final api = clienteFalso(
        srv,
        Credenciales()
          ..token = 'T1'
          ..colegio = 3,
      );
      expect(await api.pedirMapa('/auth/yo'), {'ok': true});
      final o = srv.pedidos.single;
      expect(o.uri.toString(), 'https://api.prueba/api/v1/auth/yo');
      expect(o.headers, allOf(containsPair('Authorization', 'Bearer T1'), containsPair('X-Institucion', '3'), containsPair('Accept', 'application/json')));
    });

    test('convierte los errores de Laravel en mensajes legibles', () async {
      final srv = ServidorFalso({
        'POST /auth/ingresar': (_) => (
          422,
          {
            'message': 'x',
            'errors': {
              'usuario': ['Escribe tu DNI o correo.'],
            },
          },
        ),
      });
      final error = await clienteFalso(srv).pedir('/auth/ingresar', metodo: 'POST', cuerpo: {}).then<Object?>((_) => null, onError: (Object e) => e);
      expect(error, isA<ErrorApi>().having((e) => e.mensaje, 'mensaje', 'Escribe tu DNI o correo.').having((e) => e.estado, 'estado', 422));
      expect(mensajeDe(401, null), contains('sesión'));
      expect(mensajeDe(403, {'message': 'Solo dirección.'}), 'Solo dirección.');
      expect(mensajeDe(500, null), contains('no responde'));
    });

    test('avisa cuando no hay conexión', () async {
      final srv = ServidorFalso({})..sinRed = true;
      expect(
        () => clienteFalso(srv).pedir('/auth/yo'),
        throwsA(isA<ErrorApi>().having((e) => e.estado, 'estado', 0).having((e) => e.mensaje, 'mensaje', contains('conexión'))),
      );
    });
  });

  group('sesión', () {
    test('sin sesión guardada pide ingresar; al ingresar con un colegio entra directo', () async {
      final tel = TelefonoFalso();
      final srv = ServidorFalso({'POST /auth/ingresar': (_) => (200, sesion(activo: colegio(), token: 'T9'))});
      final c = contenedor(tel, srv);
      addTearDown(c.dispose);
      await c.read(sesionProvider.notifier).listo;
      expect(c.read(sesionProvider).fase, Fase.ingreso);

      await c.read(sesionProvider.notifier).ingresar('12345678', 'clave');
      expect(c.read(sesionProvider).fase, Fase.inicio);
      expect((tel.token, tel.colegio), ('T9', 3));
      expect(srv.pedidos.single.data, {'usuario': '12345678', 'password': 'clave', 'dispositivo': 'app'});
    });

    test('con varios colegios hay que elegir uno, y el colegio va en las peticiones siguientes', () async {
      final tel = TelefonoFalso();
      final dos = [
        colegio(),
        colegio(id: 5, roles: ['docente']),
      ];
      final srv = ServidorFalso({
        'POST /auth/ingresar': (_) => (200, sesion(colegios: dos, token: 'T1')),
        'POST /auth/colegio': (o) => (200, sesion(colegios: dos, activo: dos[1])),
        'GET /auth/yo': (_) => (200, sesion(colegios: dos, activo: dos[1])),
      });
      final c = contenedor(tel, srv);
      addTearDown(c.dispose);
      await c.read(sesionProvider.notifier).listo;
      await c.read(sesionProvider.notifier).ingresar('ana@familia.prueba', 'clave');
      expect(c.read(sesionProvider).fase, Fase.elegirColegio);

      await c.read(sesionProvider.notifier).elegirColegio(5);
      expect(srv.pedidos.last.data, {'institucion_id': 5});
      expect(c.read(sesionProvider).fase, Fase.inicio);
      expect(tel.colegio, 5);
      await c.read(sesionProvider.notifier).refrescar();
      expect(srv.pedidos.last.headers['X-Institucion'], '5');
      expect(c.read(sesionProvider).refresco, 1);
    });

    test('retoma la sesión guardada; si el token venció la borra y pide ingresar', () async {
      final tel = TelefonoFalso()
        ..token = 'VIEJO'
        ..colegio = 3;
      var vigente = true;
      final srv = ServidorFalso({
        'GET /auth/yo': (_) => vigente ? (200, sesion(activo: colegio())) : (401, {'message': 'Unauthenticated.'}),
      });
      final c = contenedor(tel, srv);
      addTearDown(c.dispose);
      await c.read(sesionProvider.notifier).listo;
      expect(c.read(sesionProvider).fase, Fase.inicio);
      expect(srv.pedidos.single.headers['Authorization'], 'Bearer VIEJO');

      vigente = false;
      await c.read(sesionProvider.notifier).refrescar();
      expect(c.read(sesionProvider).fase, Fase.ingreso);
      expect(tel.token, isNull);
    });

    test('sin señal entra con la última sesión guardada (para trabajar sin conexión); al salir se olvida', () async {
      final tel = TelefonoFalso()
        ..token = 'T1'
        ..colegio = 3;
      final srv = ServidorFalso({
        'GET /auth/yo': (_) => (200, sesion(activo: colegio(roles: ['porteria']))),
        'POST /auth/salir': (_) => (200, {'message': 'ok'}),
      });
      final c1 = contenedor(tel, srv);
      await c1.read(sesionProvider.notifier).listo;
      expect(c1.read(sesionProvider).fase, Fase.inicio);
      await Future<void>.delayed(Duration.zero);
      expect(tel.secretos[claveUltimaSesion], contains('porteria'));
      c1.dispose();

      srv.sinRed = true;
      final c2 = contenedor(tel, srv);
      addTearDown(c2.dispose);
      await c2.read(sesionProvider.notifier).listo;
      expect(c2.read(sesionProvider).fase, Fase.inicio);
      expect(c2.read(sesionProvider).colegio?.roles, ['porteria']);
      expect(tel.token, 'T1');

      srv.sinRed = false;
      await c2.read(sesionProvider.notifier).salir();
      expect(tel.secretos[claveUltimaSesion], '');
    });

    test('con huella activada la pide al abrir; si no la confirma, pide la contraseña', () async {
      final tel = TelefonoFalso()
        ..token = 'T1'
        ..biometria = true
        ..conHuella = true
        ..huellaAcepta = false;
      final srv = ServidorFalso({'GET /auth/yo': (_) => (200, sesion(activo: colegio()))});
      final c = contenedor(tel, srv);
      addTearDown(c.dispose);
      await c.read(sesionProvider.notifier).listo;
      expect(c.read(sesionProvider).fase, Fase.ingreso);
      expect(c.read(sesionProvider).huellaPendiente, isTrue);
      expect(srv.pedidos, isEmpty);

      // Desde el ingreso puede volver a intentarlo: con la huella confirmada retoma la sesión guardada.
      tel.huellaAcepta = true;
      await c.read(sesionProvider.notifier).entrarConHuella();
      expect(c.read(sesionProvider).fase, Fase.inicio);
      expect(c.read(sesionProvider).huellaPendiente, isFalse);
    });

    test('el segundo factor se verifica antes de entrar', () async {
      final tel = TelefonoFalso();
      final srv = ServidorFalso({
        'POST /auth/ingresar': (_) => (
          200,
          sesion(
            activo: colegio(roles: ['director']),
            dosPasos: 'verificar',
            token: 'T1',
          ),
        ),
        'POST /auth/dos-pasos/verificar': (_) => (200, {'message': 'ok'}),
        'GET /auth/yo': (_) => (
          200,
          sesion(
            activo: colegio(roles: ['director']),
            dosPasos: 'ok',
          ),
        ),
      });
      final c = contenedor(tel, srv);
      addTearDown(c.dispose);
      await c.read(sesionProvider.notifier).listo;
      await c.read(sesionProvider.notifier).ingresar('director@colegio.prueba', 'clave');
      expect(c.read(sesionProvider).fase, Fase.dosPasos);
      await c.read(sesionProvider.notifier).verificarDosPasos('123456');
      expect(c.read(sesionProvider).fase, Fase.inicio);
    });

    test('cerrar sesión avisa al servidor y borra todo del teléfono, aunque no haya red', () async {
      final tel = TelefonoFalso()..token = 'T1';
      final srv = ServidorFalso({'GET /auth/yo': (_) => (200, sesion(activo: colegio()))});
      final c = contenedor(tel, srv);
      addTearDown(c.dispose);
      await c.read(sesionProvider.notifier).listo;
      srv.sinRed = true;
      await c.read(sesionProvider.notifier).salir();
      expect(c.read(sesionProvider).fase, Fase.ingreso);
      expect(c.read(sesionProvider).sesion, isNull);
      expect(tel.token, isNull);
      expect(srv.pedidos.last.uri.path, endsWith('/auth/salir'));
    });

    test('recuerda el modo elegido por quien tiene varios roles', () async {
      final tel = TelefonoFalso()..token = 'T1';
      final srv = ServidorFalso({
        'GET /auth/yo': (_) => (200, sesion(activo: colegio(roles: ['apoderado', 'docente']))),
      });
      final c = contenedor(tel, srv);
      addTearDown(c.dispose);
      c.listen(grupoProvider, (_, _) {});
      await c.read(sesionProvider.notifier).listo;
      await Future<void>.delayed(Duration.zero);
      expect(c.read(grupoProvider), Grupo.familia);
      c.read(grupoGuardadoProvider.notifier).elegir(Grupo.docente);
      expect(c.read(grupoProvider), Grupo.docente);
      expect(tel.preferencias[claveGrupo], 'docente');
    });
  });
}
