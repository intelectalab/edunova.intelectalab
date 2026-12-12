import 'package:edunova_app/logica/navegacion.dart';
import 'package:edunova_app/pantallas/perfil.dart' show tiposDeAviso;
import 'package:flutter_test/flutter_test.dart';

// El perfil muestra solo los avisos que le llegan a cada quien (al conductor no le sirven «Pagos» ni «Notas»).
void main() {
  test('familia y alumno ven todos los tipos de aviso', () {
    expect(tiposDeAviso([Grupo.familia]), isNull);
    expect(tiposDeAviso([Grupo.operacion, Grupo.alumno]), isNull);
  });

  test('el personal ve comunicados y soporte; el docente, además, tareas', () {
    expect(tiposDeAviso([Grupo.operacion]), {'comunicados', 'soporte'});
    expect(tiposDeAviso([Grupo.oficina]), {'comunicados', 'soporte'});
    expect(tiposDeAviso([Grupo.docente, Grupo.oficina]), {'comunicados', 'soporte', 'tareas'});
  });
}
