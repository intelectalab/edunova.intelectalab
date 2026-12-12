<?php

use Illuminate\Support\Facades\Hash;
use Illuminate\Support\Facades\Http;

/*
| S39 · Resumen de dirección y oficina en la app (GET /app/oficina): indicadores según el permiso de cada
| rol y aprobaciones rápidas de justificaciones y salidas anticipadas con las rutas que ya existen.
*/

beforeEach(function () {
    Http::fake(['exp.host/*' => Http::response(['data' => [['status' => 'ok']]])]);
    $db = dueno();
    $sus = $db->table('suscripciones')->where('institucion_id', demoId())->value('id');
    foreach (['ADM', 'CAL', 'PAG', 'POR', 'DOC'] as $codigo) {
        $m = $db->table('modulos_catalogo')->where('codigo', $codigo)->value('id');
        if (! $db->table('suscripcion_modulos')->where('suscripcion_id', $sus)->where('modulo_id', $m)->exists()) {
            $db->table('suscripcion_modulos')->insert(['institucion_id' => demoId(), 'suscripcion_id' => $sus, 'modulo_id' => $m]);
        }
        $db->table('suscripcion_modulos')->where('suscripcion_id', $sus)->where('modulo_id', $m)->update(['activo' => true]);
    }
});

/** Un alumno matriculado con una justificación y una salida anticipada pendientes. */
function pendientesS39(): array
{
    $db = dueno();
    $inst = demoId();
    $anio = (int) $db->table('anios_escolares')->where('institucion_id', $inst)->where('anio', 2027)->value('id');
    $seccion = (int) $db->table('secciones')->where('anio_escolar_id', $anio)->orderBy('id')->value('id');
    $alumno = $db->table('alumnos')->insertGetId(['institucion_id' => $inst, 'apellido_paterno' => 'Ofi'.uniqid(), 'nombres' => 'Teo', 'numero_documento' => (string) random_int(60000000, 69999999)]);
    $db->table('matriculas')->insert(['institucion_id' => $inst, 'alumno_id' => $alumno, 'anio_escolar_id' => $anio, 'seccion_id' => $seccion]);
    $u = $db->table('users')->insertGetId(['nombres' => 'Eva', 'apellidos' => 'Ofi '.uniqid(), 'numero_documento' => (string) random_int(20000000, 29999999), 'email' => 'eva.'.uniqid().'@familia.prueba', 'password' => Hash::make('x')]);
    $just = $db->table('justificaciones_inasistencia')->insertGetId(['institucion_id' => $inst, 'alumno_id' => $alumno, 'fecha_desde' => now()->subDays(2)->toDateString(),
        'fecha_hasta' => now()->subDay()->toDateString(), 'motivo' => 'Cita médica S39', 'solicitado_por' => $u]);
    $salida = $db->table('por_salidas')->insertGetId(['institucion_id' => $inst, 'alumno_id' => $alumno, 'fecha' => now()->toDateString(), 'hora' => '11:30', 'motivo' => 'Dentista S39', 'origen' => 'app', 'solicitado_por' => $u]);

    return ['alumno' => $alumno, 'justificacion' => $just, 'salida' => $salida];
}

it('dirección ve los indicadores y resuelve desde la app lo que espera su decisión', function () {
    $p = pendientesS39();
    $director = directorDemo();
    $r = enDemo($director, 'GET', '/app/oficina')->assertOk();
    expect($r->json('asistencia'))->toHaveKeys(['matriculados', 'presentes', 'faltas', 'sin_registro', 'porcentaje', 'dia_de_clases'])
        ->and($r->json('pagos'))->toHaveKeys(['recaudado_mes', 'recaudado_mes_anterior'])
        ->and($r->json('tramites'))->toHaveKeys(['pendientes', 'por_firmar'])
        ->and($r->json('admision'))->toHaveKeys(['nuevas_semana', 'en_proceso'])
        ->and($r->json('puede'))->toBe(['resolver_justificaciones' => true, 'autorizar_salidas' => true]);
    expect(collect($r->json('justificaciones.lista'))->pluck('id'))->toContain($p['justificacion']);
    expect(collect($r->json('salidas.lista'))->pluck('id'))->toContain($p['salida']);
    $antes = ['j' => $r->json('justificaciones.pendientes'), 's' => $r->json('salidas.pendientes')];

    enDemo($director, 'POST', "/asistencia/justificaciones/{$p['justificacion']}", ['decision' => 'aceptar'])->assertSuccessful();
    enDemo($director, 'POST', "/porteria/anticipadas/{$p['salida']}/decision", ['decision' => 'autorizar'])->assertSuccessful();
    $d = enDemo($director, 'GET', '/app/oficina')->json();
    expect($d['justificaciones']['pendientes'])->toBe($antes['j'] - 1)->and($d['salidas']['pendientes'])->toBe($antes['s'] - 1);
    expect(collect($d['salidas']['lista'])->pluck('id'))->not->toContain($p['salida']);
});

it('cada rol ve solo lo suyo y la familia no ve indicadores del colegio', function () {
    pendientesS39();
    $teso = enDemo(personaDemo('tesoreria'), 'GET', '/app/oficina')->assertOk();
    expect($teso->json('pagos'))->not->toBeNull()->and($teso->json('justificaciones'))->toBeNull()->and($teso->json('salidas'))->toBeNull();

    $familia = enDemo(personaDemo('apoderado'), 'GET', '/app/oficina')->assertOk()->json();
    foreach (['asistencia', 'pagos', 'justificaciones', 'salidas', 'tramites', 'conducta', 'admision'] as $bloque) {
        expect($familia[$bloque])->toBeNull();
    }
    expect($familia['puede'])->toBe(['resolver_justificaciones' => false, 'autorizar_salidas' => false]);
});

it('sin el módulo no viaja su bloque aunque el rol tenga el permiso', function () {
    $db = dueno();
    $sus = $db->table('suscripciones')->where('institucion_id', demoId())->value('id');
    $por = $db->table('modulos_catalogo')->where('codigo', 'POR')->value('id');
    $db->table('suscripcion_modulos')->where('suscripcion_id', $sus)->where('modulo_id', $por)->update(['activo' => false]);
    $r = enDemo(directorDemo(), 'GET', '/app/oficina')->assertOk();
    expect($r->json('salidas'))->toBeNull()->and($r->json('puede.autorizar_salidas'))->toBeFalse()->and($r->json('asistencia'))->not->toBeNull();
    $db->table('suscripcion_modulos')->where('suscripcion_id', $sus)->where('modulo_id', $por)->update(['activo' => true]);
});
