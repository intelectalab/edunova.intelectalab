<?php

use App\Models\User;
use App\Modulos\SEG\Services\AlmacenArchivos;
use Illuminate\Support\Carbon;
use Illuminate\Support\Facades\Hash;
use Illuminate\Support\Facades\Http;
use Illuminate\Support\Facades\Storage;

/*
| S37 · App del alumno y del docente: inicio de cada uno, horario propio y entregas por revisar.
*/

beforeEach(function () {
    Http::fake(['exp.host/*' => Http::response(['data' => [['status' => 'ok']]])]);
    Storage::fake(AlmacenArchivos::DISCO);
    $db = dueno();
    $sus = $db->table('suscripciones')->where('institucion_id', demoId())->value('id');
    foreach (['AUL', 'CAL', 'ADM', 'BIB'] as $codigo) {
        $m = $db->table('modulos_catalogo')->where('codigo', $codigo)->value('id');
        if (! $db->table('suscripcion_modulos')->where('suscripcion_id', $sus)->where('modulo_id', $m)->exists()) {
            $db->table('suscripcion_modulos')->insert(['institucion_id' => demoId(), 'suscripcion_id' => $sus, 'modulo_id' => $m]);
        }
        $db->table('suscripcion_modulos')->where('suscripcion_id', $sus)->where('modulo_id', $m)->update(['activo' => true]);
    }
});

function postAulaApp(User $u, string $url, array $datos)
{
    actuarComo($u, true, demoId());

    return test()->post('/api/v1'.$url, $datos, ['X-Institucion' => (string) demoId(), 'Accept' => 'application/json']);
}

/** Docente con carga en una sección nueva de 2027, dos alumnos con cuenta y la madre del primero. */
function seccionAulaApp(): array
{
    $db = dueno();
    $inst = demoId();
    $anio = (int) $db->table('anios_escolares')->where('institucion_id', $inst)->where('anio', 2027)->value('id');
    $grado = $db->table('secciones')->where('anio_escolar_id', $anio)->value('grado_id');
    $seccion = $db->table('secciones')->insertGetId(['institucion_id' => $inst, 'anio_escolar_id' => $anio, 'grado_id' => $grado, 'nombre' => 'Y'.random_int(10, 99999)]);
    $area = $db->table('areas_curriculares')->where('nivel', $db->table('grados')->where('id', $grado)->value('nivel'))->orderBy('orden')->value('id');
    $docente = personaDemo('docente');
    $personal = $db->table('personal')->insertGetId(['institucion_id' => $inst, 'user_id' => $docente->id, 'nombres' => 'Profe', 'apellidos' => 'App '.uniqid(), 'numero_documento' => (string) random_int(30000000, 39999999), 'cargo' => 'Docente']);
    $db->table('cargas_docentes')->insert(['institucion_id' => $inst, 'seccion_id' => $seccion, 'area_curricular_id' => $area, 'personal_id' => $personal, 'horas_semanales' => 4]);
    $alumnos = [];
    foreach (['Uno', 'Dos'] as $n) {
        $u = $db->table('users')->insertGetId(['nombres' => "Alumno{$n}", 'apellidos' => 'App '.uniqid(), 'numero_documento' => (string) random_int(70000000, 79999999), 'email' => 'aa.'.uniqid().'@alumno.prueba', 'password' => Hash::make('x')]);
        $db->table('membresias')->insert(['institucion_id' => $inst, 'user_id' => $u, 'rol_id' => $db->table('roles')->where('codigo', 'alumno')->value('id')]);
        $al = $db->table('alumnos')->insertGetId(['institucion_id' => $inst, 'user_id' => $u, 'apellido_paterno' => 'App'.$n, 'nombres' => $n, 'numero_documento' => (string) random_int(60000000, 69999999)]);
        $db->table('matriculas')->insert(['institucion_id' => $inst, 'alumno_id' => $al, 'anio_escolar_id' => $anio, 'seccion_id' => $seccion, 'origen' => 'manual']);
        $alumnos[] = ['id' => $al, 'user' => User::query()->findOrFail($u)];
    }
    $mu = $db->table('users')->insertGetId(['nombres' => 'Madre', 'apellidos' => 'App '.uniqid(), 'numero_documento' => (string) random_int(20000000, 29999999), 'email' => 'mm.'.uniqid().'@familia.prueba', 'password' => Hash::make('x')]);
    $db->table('membresias')->insert(['institucion_id' => $inst, 'user_id' => $mu, 'rol_id' => $db->table('roles')->where('codigo', 'apoderado')->value('id')]);
    $apo = $db->table('apoderados')->insertGetId(['institucion_id' => $inst, 'user_id' => $mu, 'numero_documento' => (string) random_int(40000000, 49999999), 'apellidos' => 'App', 'nombres' => 'Madre']);
    $db->table('alumno_apoderado')->insert(['institucion_id' => $inst, 'alumno_id' => $alumnos[0]['id'], 'apoderado_id' => $apo, 'parentesco' => 'madre']);
    $curso = collect(enDemo($docente, 'GET', '/aula/cursos')->assertOk()->json('data'))->firstWhere('seccion_id', $seccion);

    return ['curso' => $curso['id'], 'docente' => $docente, 'alumnos' => $alumnos, 'madre' => User::query()->findOrFail($mu), 'seccion' => $seccion];
}

/** Curso con una tarea pendiente, una entregada sin revisar, un cuestionario abierto y la clase de hoy del docente. */
function aulaApp(): array
{
    $a = seccionAulaApp();
    $db = dueno();
    $c = $a['curso'];
    $u = enDemo($a['docente'], 'POST', "/aula/cursos/{$c}/unidades", ['titulo' => 'Unidad 1'])->assertCreated()->json('id');
    $pendiente = postAulaApp($a['docente'], "/aula/cursos/{$c}/tareas", ['aula_unidad_id' => $u, 'titulo' => 'Ensayo argumentativo', 'instrucciones' => 'Escribe un ensayo', 'vence_at' => now()->addDays(2)->toIso8601String(), 'publicar' => 1])->assertCreated()->json('id');
    $entregada = postAulaApp($a['docente'], "/aula/cursos/{$c}/tareas", ['aula_unidad_id' => $u, 'titulo' => 'Mapa del Perú', 'instrucciones' => 'Dibuja el mapa', 'vence_at' => now()->addDay()->toIso8601String(), 'publicar' => 1])->assertCreated()->json('id');
    postAulaApp($a['alumnos'][0]['user'], "/aula/cursos/{$c}/tareas/{$entregada}/entrega", ['texto' => 'Aquí está mi mapa'])->assertOk();
    $quiz = $db->table('aula_cuestionarios')->insertGetId(['institucion_id' => demoId(), 'aula_unidad_id' => $u, 'titulo' => 'Cuestionario de genética', 'minutos' => 30, 'intentos_max' => 2, 'publicado_at' => now()]);

    // Clase de hoy (si hoy es de lunes a sábado).
    $carga = $db->table('aula_cursos')->where('id', $c)->value('carga_docente_id');
    $cargaFila = $db->table('cargas_docentes')->find($carga);
    $turno = $db->table('secciones')->where('id', $a['seccion'])->value('turno');
    $bloque = $db->table('bloques_horarios')->where('institucion_id', demoId())->where('turno', $turno)->where('es_recreo', false)->orderBy('orden')->value('id')
        ?? $db->table('bloques_horarios')->insertGetId(['institucion_id' => demoId(), 'turno' => $turno, 'orden' => 1, 'hora_inicio' => '07:30', 'hora_fin' => '08:15']);
    $anio = $db->table('secciones')->where('id', $a['seccion'])->value('anio_escolar_id');
    if (now()->dayOfWeekIso <= 6) {
        $db->table('horario_sesiones')->insert(['institucion_id' => demoId(), 'anio_escolar_id' => $anio, 'seccion_id' => $a['seccion'], 'dia_semana' => now()->dayOfWeekIso,
            'bloque_horario_id' => $bloque, 'carga_docente_id' => $carga, 'personal_id' => $cargaFila->personal_id]);
    }

    return $a + ['pendiente' => $pendiente, 'entregada' => $entregada, 'quiz' => $quiz];
}

it('el alumno ve sus tareas y cuestionarios pendientes, sin las que ya entregó', function () {
    $a = aulaApp();
    $r = enDemo($a['alumnos'][0]['user'], 'GET', '/app/alumno')->assertOk();
    expect($r->json('alumno.id'))->toBe($a['alumnos'][0]['id'])
        ->and(collect($r->json('pendientes.tareas'))->pluck('id')->all())->toBe([$a['pendiente']])
        ->and($r->json('pendientes.tareas.0'))->toMatchArray(['titulo' => 'Ensayo argumentativo', 'curso_id' => $a['curso'], 'atrasada' => false])
        ->and($r->json('pendientes.cuestionarios.0'))->toMatchArray(['id' => $a['quiz'], 'intentos_restantes' => 2, 'minutos' => 30]);

    // El otro alumno no entregó nada: ve las dos tareas.
    expect(enDemo($a['alumnos'][1]['user'], 'GET', '/app/alumno')->json('pendientes.tareas'))->toHaveCount(2);
    // Quien no es alumno recibe un inicio vacío.
    expect(enDemo($a['madre'], 'GET', '/app/alumno')->assertOk()->json('alumno'))->toBeNull();
});

it('el docente ve sus clases de hoy, sus secciones y lo que tiene por revisar, y revisa desde la lista', function () {
    $a = aulaApp();
    // Además es tutor de la sección.
    $personal = dueno()->table('personal')->where('user_id', $a['docente']->id)->value('id');
    dueno()->table('secciones')->where('id', $a['seccion'])->update(['tutor_personal_id' => $personal]);
    $r = enDemo($a['docente'], 'GET', '/app/docente')->assertOk();
    expect($r->json('tutor_de'))->toHaveCount(1)
        ->and($r->json('docente.nombres'))->toBe('Profe')
        ->and($r->json('por_revisar'))->toBe(1)
        ->and(collect($r->json('secciones'))->pluck('id')->all())->toContain($a['seccion']);
    if (now()->dayOfWeekIso <= 6) {
        expect(collect($r->json('clases_hoy'))->pluck('seccion_id')->all())->toContain($a['seccion']);
    }

    $lista = enDemo($a['docente'], 'GET', '/aula/por-revisar')->assertOk()->json('data');
    expect($lista)->toHaveCount(1)
        ->and($lista[0])->toMatchArray(['tarea_id' => $a['entregada'], 'curso_id' => $a['curso'], 'alumno_id' => $a['alumnos'][0]['id'], 'texto' => 'Aquí está mi mapa', 'tiene_archivo' => false]);
    enDemo($a['docente'], 'POST', "/aula/cursos/{$a['curso']}/tareas/{$a['entregada']}/entregas/{$a['alumnos'][0]['id']}/revision", ['nota' => 'A', 'comentario' => 'Muy bien'])->assertOk();
    expect(enDemo($a['docente'], 'GET', '/aula/por-revisar')->json('data'))->toBe([]);

    // Otro docente no ve las entregas de este curso; un alumno no puede pedir la lista.
    expect(enDemo(personaDemo('docente'), 'GET', '/aula/por-revisar')->assertOk()->json('data'))->toBe([]);
    enDemo($a['alumnos'][0]['user'], 'GET', '/aula/por-revisar')->assertForbidden();
});

it('un ingreso por la puerta no da por tomada la asistencia de la sección; la del docente sí', function () {
    $a = aulaApp();
    $tomada = fn () => collect(enDemo($a['docente'], 'GET', '/app/docente')->json('secciones'))->firstWhere('id', $a['seccion'])['asistencia_tomada'];
    $fila = fn (string $origen) => ['institucion_id' => demoId(), 'alumno_id' => $a['alumnos'][0]['id'], 'seccion_id' => $a['seccion'], 'fecha' => now()->toDateString(),
        'estado' => 'P', 'hora_registro' => '07:40:00', 'origen' => $origen];
    expect($tomada())->toBeFalse();
    dueno()->table('asistencias')->insert($fila('qr'));
    expect($tomada())->toBeFalse();
    dueno()->table('asistencias')->where('alumno_id', $a['alumnos'][0]['id'])->where('fecha', now()->toDateString())->update(['origen' => 'movil']);
    expect($tomada())->toBeTrue();
});

it('el inicio del docente dice si hoy hay clases: no el sábado, ni en un feriado, ni fuera del año escolar', function () {
    $a = aulaApp();
    $anio = dueno()->table('anios_escolares')->where('institucion_id', demoId())->orderByRaw("estado = 'abierto' desc")->orderByDesc('anio')->first(['id', 'fecha_inicio', 'fecha_fin']);
    // Un lunes dentro del año escolar.
    $lunes = Carbon::parse($anio->fecha_inicio)->addWeek()->startOfWeek()->setTime(10, 0);
    try {
        Carbon::setTestNow($lunes);
        expect(enDemo($a['docente'], 'GET', '/app/docente')->json('dia_de_clases'))->toBeTrue();
        Carbon::setTestNow($lunes->copy()->addDays(5));
        expect(enDemo($a['docente'], 'GET', '/app/docente')->json('dia_de_clases'))->toBeFalse();
        Carbon::setTestNow(Carbon::parse($anio->fecha_fin)->addMonth()->startOfWeek()->setTime(10, 0));
        expect(enDemo($a['docente'], 'GET', '/app/docente')->json('dia_de_clases'))->toBeFalse();

        $feriado = $lunes->copy()->addWeeks(2);
        dueno()->table('feriados')->insertOrIgnore(['institucion_id' => demoId(), 'anio_escolar_id' => $anio->id, 'fecha' => $feriado->toDateString(), 'motivo' => 'Feriado de prueba']);
        Carbon::setTestNow($feriado);
        expect(enDemo($a['docente'], 'GET', '/app/docente')->json('dia_de_clases'))->toBeFalse();
    } finally {
        Carbon::setTestNow();
    }
});

it('cada uno ve su propio horario: el docente sus clases en las secciones y el alumno el de su sección', function () {
    $a = aulaApp();
    if (now()->dayOfWeekIso > 6) {
        expect(true)->toBeTrue();

        return;
    }
    $docente = enDemo($a['docente'], 'GET', '/mi/horario')->assertOk()->json('horario');
    expect($docente['modo'])->toBe('docente')->and($docente['celdas'])->not->toBeEmpty();
    $alumno = enDemo($a['alumnos'][0]['user'], 'GET', '/mi/horario')->assertOk()->json('horario');
    expect($alumno['celdas'][0]['docente'])->toContain('Profe');
    expect(enDemo($a['madre'], 'GET', '/mi/horario')->assertOk()->json('horario'))->toBeNull();
});
