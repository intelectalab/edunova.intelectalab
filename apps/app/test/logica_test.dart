import 'package:edunova_app/config.dart';
import 'package:edunova_app/logica/accesibilidad.dart';
import 'package:edunova_app/logica/avisos.dart';
import 'package:edunova_app/logica/marca.dart';
import 'package:edunova_app/logica/navegacion.dart';
import 'package:edunova_app/logica/vista.dart';
import 'package:edunova_app/nucleo/api.dart';
import 'package:edunova_app/tema/tokens.dart';
import 'package:flutter_test/flutter_test.dart';

// Las mismas reglas y casos que las pruebas de la app de React Native (navegacion.test.ts, logica.test.ts, s38.test.ts).

void main() {
  group('navegación según el rol', () {
    test('agrupa los roles y deja elegir el modo a quien tiene varios', () {
      expect(gruposDe(['apoderado']), [Grupo.familia]);
      expect(gruposDe(['docente', 'apoderado']), [Grupo.familia, Grupo.docente]);
      expect(gruposDe(['conductor']), [Grupo.operacion]);
      expect(gruposDe(['director', 'tesoreria']), [Grupo.oficina]);
      expect(gruposDe([]), [Grupo.oficina]);
      expect(grupoInicial(['docente', 'apoderado'], 'docente'), Grupo.docente);
      expect(grupoInicial(['docente', 'apoderado'], 'alumno'), Grupo.familia);
      expect(grupoInicial(['docente', 'apoderado'], ''), Grupo.familia);
    });

    test('la familia tiene cinco pestañas; sin pagos ni tienda no aparece Pagos', () {
      final p = Pestana.values.asNameMap();
      List<Pestana> de(List<String> n) => n.map((x) => p[x]!).toList();
      expect(pestanasDe(Grupo.familia, ['PAG', 'CAL']), de(['inicio', 'pagos', 'academico', 'avisos', 'perfil']));
      expect(pestanasDe(Grupo.familia, ['CAL']), de(['inicio', 'academico', 'avisos', 'perfil']));
      expect(pestanasDe(Grupo.docente, ['CAL']), de(['inicio', 'asistencia', 'conducta', 'perfil']));
      expect(pestanasDe(Grupo.docente, ['CAL', 'AUL']), de(['inicio', 'asistencia', 'revisar', 'conducta', 'perfil']));
      expect(pestanasDe(Grupo.alumno, ['AUL']), de(['inicio', 'aula', 'notas', 'avisos', 'perfil']));
      expect(pestanasDe(Grupo.alumno, ['CAL']), de(['inicio', 'notas', 'avisos', 'perfil']));
      expect(pestanasDe(Grupo.operacion, ['CAL']), de(['inicio', 'perfil']));
      expect(pestanasDe(Grupo.familia, null), hasLength(5));
    });

    test('un aviso abre su pestaña y lo desconocido abre el inicio', () {
      final familia = pestanasDe(Grupo.familia, ['PAG']);
      expect(pestanaDeAviso('pagos', familia), Pestana.pagos);
      expect(pestanaDeAviso('comunicados', familia), Pestana.avisos);
      expect(pestanaDeAviso('notas', familia), Pestana.academico);
      expect(pestanaDeAviso('expedientes', familia), Pestana.inicio);
      expect(pestanaDeAviso('pagos', [Pestana.inicio, Pestana.perfil]), Pestana.inicio);
      expect(pestanaDeAviso(null, familia), Pestana.inicio);
      expect(pestanaDeAviso('aula', pestanasDe(Grupo.alumno, ['AUL'])), Pestana.aula);
      expect(pestanaDeAviso('aula', pestanasDe(Grupo.docente, ['AUL', 'CAL'])), Pestana.revisar);
      expect(pestanaDeAviso('notas', pestanasDe(Grupo.alumno, ['AUL'])), Pestana.notas);
    });

    test('el aviso de un mensaje abre la conversación; el de la movilidad, el mapa', () {
      expect(usaMensajes(Grupo.familia, ['COM']), isTrue);
      expect(usaMensajes(Grupo.docente, ['COM', 'CAL']), isTrue);
      expect(usaMensajes(Grupo.familia, ['CAL']), isFalse);
      expect(usaMensajes(Grupo.alumno, ['COM']), isFalse);
      expect(rutaDeAviso('mensajes', 12, Grupo.familia, ['COM']), const AConversacion(12));
      expect(rutaDeAviso('mensajes', null, Grupo.docente, ['COM']), const AMensajes());
      expect(rutaDeAviso('mensajes', 12, Grupo.alumno, ['COM']), const APestana(Pestana.inicio));
      expect(rutaDeAviso('movilidad', null, Grupo.familia, ['MOV']), const AServicio(ClaveServicio.movilidad));
      expect(rutaDeAviso('movilidad', null, Grupo.docente, ['MOV']), const APestana(Pestana.inicio));
      expect(rutaDeAviso('pagos', null, Grupo.familia, ['PAG']), const APestana(Pestana.pagos));
    });

    test('muestra a la familia solo los servicios de los módulos encendidos y no ocultos', () {
      expect(serviciosFamilia(['MOV', 'DOC']).map((s) => s.name), ['movilidad', 'autorizaciones', 'tramites']);
      expect(serviciosFamilia(null), hasLength(7));
      expect(serviciosFamilia(['MOV', 'DOC'], ['tramites']).map((s) => s.name), ['movilidad', 'autorizaciones']);
      expect(ClaveServicio.recojo.titulo, 'Recojo y salidas');
    });

    test('operación: un botón por función del rol y la barra de conexión', () {
      expect(funcionesOperacion(['porteria'], ['CAL', 'POR']).map((f) => f.name), ['puerta', 'porteria']);
      expect(funcionesOperacion(['porteria'], ['CAL']).map((f) => f.name), ['puerta']);
      expect(funcionesOperacion(['conductor'], ['MOV']).map((f) => f.name), ['recorrido']);
      expect(funcionesOperacion(['auxiliar'], ['CAL']).map((f) => f.name), ['puerta', 'asistencia']);
      expect(funcionesOperacion(['enfermeria'], []).map((f) => f.name), ['topico']);
      expect(funcionesOperacion(['nutricionista'], ['COD']).map((f) => f.titulo), ['Pase de comedor']);
      expect(textoConexion(true, 0, false), (texto: 'En línea · nada por enviar', tono: Tono.bien));
      expect(textoConexion(false, 3, false), (texto: 'Sin conexión · 3 registros por enviar', tono: Tono.atencion));
      expect(textoConexion(true, 1, true), (texto: 'En línea · enviando 1 registro…', tono: Tono.atencion));
    });
  });

  group('imagen del colegio', () {
    test('usa el color del colegio o el de Edunova', () {
      expect(colorDeMarca('#1D4ED8'), '#1d4ed8');
      expect(colorDeMarca(null), Tokens.hex['primario']);
      expect(colorDeMarca('azul'), Tokens.hex['primario']);
      expect(colorDesdeHex('#3a6f9f'), Tokens.primario);
    });

    test('elige el texto que más contrasta', () {
      expect(textoSobre('#047857'), '#ffffff');
      expect(textoSobre('#fde047'), '#111827');
    });

    test('saca las iniciales sin el prefijo del colegio', () {
      expect(iniciales('IEP Los Andes'), 'LA');
      expect(iniciales('Colegio San Martín de Porres'), 'SM');
    });
  });

  group('vista de la app elegida por el colegio', () {
    test('ordena las tarjetas del inicio, ignora claves desconocidas y usa las de siempre sin vista', () {
      expect(ordenInicio(null), ClaveTarjeta.values);
      expect(ordenInicio(['comunicado', 'pension', 'otra', 'pension', 'servicios']), [ClaveTarjeta.comunicado, ClaveTarjeta.pension, ClaveTarjeta.servicios]);
    });

    test('abre solo enlaces http(s)', () {
      expect(enlaceSeguro('https://colegio.pe/feria'), 'https://colegio.pe/feria');
      expect(enlaceSeguro(' http://colegio.pe '), 'http://colegio.pe');
      expect(enlaceSeguro('javascript:alert(1)'), isNull);
      expect(enlaceSeguro(null), isNull);
    });

    test('lee la vista de la API', () {
      final v = VistaApp.desde({
        'marca': {'nombre': 'IEP Los Andes', 'color_primario': '#047857', 'tiene_logo': true},
        'bienvenida': 'Bienvenidos',
        'tarjetas': ['pension'],
        'servicios_ocultos': ['biblioteca'],
        'banner': {'titulo': 'Feria', 'tiene_imagen': false},
        'version': 4,
      });
      expect((v.nombre, v.colorPrimario, v.tieneLogo, v.version, v.banner?.titulo), ('IEP Los Andes', '#047857', true, 4, 'Feria'));
      expect(VistaApp.desde({}).banner, isNull);
    });
  });

  group('sesión y avisos', () {
    EstadoSesion estado({List<Colegio>? colegios, Colegio? activo, String dosPasos = 'no_requerido'}) => EstadoSesion(
      usuario: const Usuario(id: 1, nombres: 'Ana', apellidos: 'Pérez'),
      colegios:
          colegios ??
          const [
            Colegio(id: 3, nombre: 'IEP Los Andes', roles: ['apoderado']),
          ],
      colegioActivo: activo,
      dosPasos: dosPasos,
    );

    test('decide la siguiente pantalla tras ingresar', () {
      expect(siguientePaso(estado(dosPasos: 'verificar')), Paso.dosPasos);
      expect(siguientePaso(estado(dosPasos: 'configurar')), Paso.configurarDosPasos);
      expect(siguientePaso(estado(colegios: [])), Paso.sinColegio);
      expect(siguientePaso(estado()), Paso.elegirColegio);
      expect(siguientePaso(estado(activo: const Colegio(id: 3, nombre: 'IEP Los Andes'))), Paso.inicio);
    });

    test('abre la pantalla indicada o el inicio con el aviso', () {
      expect(destinoDeAviso({'pantalla': 'notificaciones'}), const Destino(origen: 'notificaciones'));
      expect(
        destinoDeAviso({'pantalla': 'pagos', 'id': '12', 'tipo': 'pagos'}, 'Vence tu pensión'),
        const Destino(id: 12, tipo: 'pagos', aviso: 'Vence tu pensión', origen: 'pagos'),
      );
      expect(destinoDeAviso(null), const Destino());
    });

    test('lee la letra grande y el contraste guardados (también los de la app anterior)', () {
      expect(Accesibilidad.leer('{"escala":1.25,"contraste":true}'), const Accesibilidad(escala: 1.25, contraste: true));
      expect(Accesibilidad.leer('{"escala":3}'), const Accesibilidad());
      expect(Accesibilidad.leer('dañado'), const Accesibilidad());
      expect(Accesibilidad.leer(null), const Accesibilidad());
      expect(Accesibilidad.leer(const Accesibilidad(escala: 1.5).aTexto()).escala, 1.5);
    });
  });

  test('la versión final solo usa una API https', () {
    expect(apiSegura('https://api.colegio.pe/api/v1', versionFinal: true), isTrue);
    expect(apiSegura('http://10.0.2.2:8100/api/v1', versionFinal: true), isFalse);
    expect(apiSegura('http://10.0.2.2:8100/api/v1', versionFinal: false), isTrue);
  });
}
