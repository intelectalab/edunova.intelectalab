<?php

use App\Models\User;
use App\Modulos\SEG\Services\AlmacenArchivos;
use Illuminate\Http\UploadedFile;
use Illuminate\Support\Carbon;
use Illuminate\Support\Facades\Artisan;
use Illuminate\Support\Facades\Hash;
use Illuminate\Support\Facades\Http;
use Illuminate\Support\Facades\Storage;

/*
| S38 · Mensajes en la app (familia ↔ tutor y docentes de sus hijos, foto adjunta, aviso push al entregarse)
| y mapa de la movilidad (paradero y camino de la unidad).
*/

beforeEach(function () {
    Http::fake(['exp.host/*' => Http::response(['data' => [['status' => 'ok']]])]);
    Storage::fake(AlmacenArchivos::DISCO);
    $db = dueno();
    $sus = $db->table('suscripciones')->where('institucion_id', demoId())->value('id');
    foreach (['COM', 'MOV'] as $codigo) {
        $m = $db->table('modulos_catalogo')->where('codigo', $codigo)->value('id');
        if (! $db->table('suscripcion_modulos')->where('suscripcion_id', $sus)->where('modulo_id', $m)->exists()) {
            $db->table('suscripcion_modulos')->insert(['institucion_id' => demoId(), 'suscripcion_id' => $sus, 'modulo_id' => $m]);
        }
        $db->table('suscripcion_modulos')->where('suscripcion_id', $sus)->where('modulo_id', $m)->update(['activo' => true]);
    }
});

afterEach(fn () => Carbon::setTestNow());

/** Sección nueva con tutor, dos docentes de curso (uno también es el tutor) y una familia con su hijo. */
function escenarioS38(): array
{
    $db = dueno();
    $inst = demoId();
    $anio = (int) $db->table('anios_escolares')->where('institucion_id', $inst)->where('anio', 2027)->value('id');
    $grado = (int) $db->table('grados')->where('institucion_id', $inst)->where('nivel', 'secundaria')->where('numero', 3)->value('id');
    $personal = function (User $u, string $nombre) use ($db, $inst) {
        return $db->table('personal')->insertGetId(['institucion_id' => $inst, 'user_id' => $u->id, 'numero_documento' => (string) random_int(10000000, 99999999), 'apellidos' => 'S38 '.uniqid(), 'nombres' => $nombre, 'cargo' => 'Docente']);
    };
    $tutor = personaDemo('tutor');
    $docente = personaDemo('docente');
    $pTutor = $personal($tutor, 'Tutora');
    $pDocente = $personal($docente, 'Profe');
    $seccion = $db->table('secciones')->insertGetId(['institucion_id' => $inst, 'anio_escolar_id' => $anio, 'grado_id' => $grado, 'nombre' => 'S'.random_int(100, 999), 'tutor_personal_id' => $pTutor]);
    $areas = $db->table('areas_curriculares')->where('nivel', 'secundaria')->orderBy('orden')->limit(3)->pluck('id', 'nombre');
    [$a1, $a2, $a3] = $areas->values()->all();
    $db->table('cargas_docentes')->insert([
        ['institucion_id' => $inst, 'seccion_id' => $seccion, 'area_curricular_id' => $a1, 'personal_id' => $pDocente],
        ['institucion_id' => $inst, 'seccion_id' => $seccion, 'area_curricular_id' => $a2, 'personal_id' => $pDocente],
        ['institucion_id' => $inst, 'seccion_id' => $seccion, 'area_curricular_id' => $a3, 'personal_id' => $pTutor],
    ]);
    $u = $db->table('users')->insertGetId(['nombres' => 'Rosa', 'apellidos' => 'S38 '.uniqid(), 'numero_documento' => (string) random_int(20000000, 29999999), 'email' => 'rosa.'.uniqid().'@familia.prueba', 'password' => Hash::make('x')]);
    $db->table('membresias')->insert(['institucion_id' => $inst, 'user_id' => $u, 'rol_id' => $db->table('roles')->where('codigo', 'apoderado')->value('id')]);
    $apo = $db->table('apoderados')->insertGetId(['institucion_id' => $inst, 'user_id' => $u, 'numero_documento' => (string) random_int(40000000, 49999999), 'apellidos' => 'S38', 'nombres' => 'Rosa']);
    $alumno = $db->table('alumnos')->insertGetId(['institucion_id' => $inst, 'apellido_paterno' => 'S38', 'nombres' => 'Iker', 'numero_documento' => (string) random_int(70000000, 79999999)]);
    $db->table('alumno_apoderado')->insert(['institucion_id' => $inst, 'alumno_id' => $alumno, 'apoderado_id' => $apo, 'parentesco' => 'madre']);
    $db->table('matriculas')->insert(['institucion_id' => $inst, 'alumno_id' => $alumno, 'anio_escolar_id' => $anio, 'seccion_id' => $seccion]);
    foreach ([$u, $docente->id, $tutor->id] as $id) {
        $db->table('dispositivos_moviles')->insert(['user_id' => $id, 'plataforma' => 'android', 'token_push' => 'ExponentPushToken['.bin2hex(random_bytes(6)).']']);
    }

    return ['familia' => User::query()->findOrFail($u), 'alumno' => $alumno, 'tutor' => $tutor, 'docente' => $docente, 'cursos' => $areas->keys()->all()];
}

it('la familia escribe a un docente de su hijo; la bandeja trae el último mensaje y los no leídos', function () {
    $e = escenarioS38();
    $contactos = collect(enDemo($e['familia'], 'GET', '/conversaciones')->assertOk()->json('contactos.'.$e['alumno']));
    // El tutor aparece una vez (como tutor), y el docente con sus dos cursos.
    expect($contactos->where('user_id', $e['tutor']->id)->pluck('rol')->all())->toBe(['tutor']);
    $docente = $contactos->firstWhere('user_id', $e['docente']->id);
    expect($docente['rol'])->toBe('docente')->and($docente['curso'])->toContain($e['cursos'][0])->toContain($e['cursos'][1]);

    Carbon::setTestNow(Carbon::parse('2027-04-07 10:00', 'America/Lima')); // miércoles, en horario
    $base = ['alumno_id' => $e['alumno'], 'asunto' => 'Exposición', 'mensaje' => '¿Puede ser en grupo?'];
    enDemo($e['familia'], 'POST', '/conversaciones', $base + ['rol' => 'docente'])->assertUnprocessable()->assertJsonValidationErrors('con');
    enDemo($e['familia'], 'POST', '/conversaciones', $base + ['rol' => 'docente', 'con' => directorDemo()->id])->assertUnprocessable()->assertJsonValidationErrors('rol');
    $id = enDemo($e['familia'], 'POST', '/conversaciones', $base + ['rol' => 'docente', 'con' => $e['docente']->id])->assertCreated()->json('id');
    Http::assertSent(fn ($q) => str_contains(json_encode($q->data(), JSON_UNESCAPED_UNICODE), '¿Puede ser en grupo?'));

    $bandeja = collect(enDemo($e['docente'], 'GET', '/conversaciones')->json('data'))->firstWhere('id', $id);
    expect($bandeja['sin_leer'])->toBe(1)->and($bandeja['ultimo'])->toBe('¿Puede ser en grupo?')->and($bandeja['ultimo_mio'])->toBeFalse()->and($bandeja['alumno_id'])->toBe($e['alumno']);
    $v = enDemo($e['docente'], 'GET', "/conversaciones/$id")->assertOk();
    expect($v->json('alumno'))->toBe('Iker')->and($v->json('con'))->toContain('Rosa');
    expect(collect(enDemo($e['docente'], 'GET', '/conversaciones')->json('data'))->firstWhere('id', $id)['sin_leer'])->toBe(0);
    // El tutor no participa en esa conversación.
    enDemo($e['tutor'], 'GET', "/conversaciones/$id")->assertNotFound();
});

it('el mensaje de fuera del horario no cuenta como leído antes de entregarse y avisa al entregarse', function () {
    $e = escenarioS38();
    Carbon::setTestNow(Carbon::parse('2027-04-07 10:00', 'America/Lima'));
    $id = enDemo($e['familia'], 'POST', '/conversaciones', ['alumno_id' => $e['alumno'], 'rol' => 'tutor', 'asunto' => 'Salida', 'mensaje' => 'Hola'])->assertCreated()->json('id');

    Carbon::setTestNow(Carbon::parse('2027-04-07 21:30', 'America/Lima')); // fuera de horario
    enDemo($e['familia'], 'POST', "/conversaciones/$id/mensajes", ['contenido' => 'Mañana llega tarde.'])->assertCreated()->assertJsonPath('entregado', false);
    Carbon::setTestNow(Carbon::parse('2027-04-07 22:00', 'America/Lima'));
    enDemo($e['tutor'], 'GET', "/conversaciones/$id")->assertOk(); // la tutora abre la conversación antes de la entrega
    Http::fake(['exp.host/*' => Http::response(['data' => [['status' => 'ok']]])]);

    Carbon::setTestNow(Carbon::parse('2027-04-08 07:31', 'America/Lima'));
    expect(collect(enDemo($e['tutor'], 'GET', '/conversaciones')->json('data'))->firstWhere('id', $id)['sin_leer'])->toBe(1);
    Artisan::call('com:programados');
    Http::assertSent(fn ($q) => str_contains(json_encode($q->data(), JSON_UNESCAPED_UNICODE), 'Mañana llega tarde.'));
    expect(dueno()->table('mensajes')->where('conversacion_id', $id)->whereNull('avisado_at')->count())->toBe(0);
    // Una segunda corrida no repite el aviso.
    Http::fake(['exp.host/*' => Http::response(['data' => [['status' => 'ok']]])]);
    Artisan::call('com:programados');
    Http::assertNothingSent();
});

it('una foto va sola en el mensaje y solo la descargan los de la conversación', function () {
    $e = escenarioS38();
    Carbon::setTestNow(Carbon::parse('2027-04-07 10:00', 'America/Lima'));
    $id = enDemo($e['familia'], 'POST', '/conversaciones', ['alumno_id' => $e['alumno'], 'rol' => 'tutor', 'asunto' => 'Cuaderno', 'mensaje' => 'Le envío la tarea.'])->assertCreated()->json('id');
    actuarComo($e['familia'], true, demoId());
    $archivo = test()->post('/api/v1/archivos', ['archivo' => UploadedFile::fake()->createWithContent('tarea.png', base64_decode(LOGO_PNG)), 'confidencial' => '1'],
        ['X-Institucion' => (string) demoId(), 'Accept' => 'application/json'])->assertCreated()->json('id');

    enDemo($e['familia'], 'POST', "/conversaciones/$id/mensajes", [])->assertUnprocessable()->assertJsonValidationErrors('contenido');
    enDemo($e['familia'], 'POST', "/conversaciones/$id/mensajes", ['archivo_id' => $archivo])->assertCreated();
    $ultimo = collect(enDemo($e['tutor'], 'GET', "/conversaciones/$id")->json('mensajes'))->last();
    expect($ultimo['es_imagen'])->toBeTrue()->and($ultimo['archivo_id'])->toBe($archivo);
    expect(collect(enDemo($e['tutor'], 'GET', '/conversaciones')->json('data'))->firstWhere('id', $id)['ultimo'])->toBe('Foto');

    // El enlace firmado se calcula con la hora real: se vuelve a hoy con los mensajes ya entregados.
    Carbon::setTestNow();
    dueno()->table('mensajes')->where('conversacion_id', $id)->update(['entregar_at' => now()->subMinute()]);
    enDemo($e['tutor'], 'GET', "/archivos/$archivo/enlace")->assertOk();
    enDemo($e['docente'], 'GET', "/archivos/$archivo/enlace")->assertForbidden();
    // Nadie adjunta un archivo ajeno.
    enDemo($e['tutor'], 'POST', "/conversaciones/$id/mensajes", ['contenido' => 'Reenvío', 'archivo_id' => $archivo])->assertUnprocessable()->assertJsonValidationErrors('archivo_id');
});

it('la familia recibe en la movilidad el paradero y el camino de la unidad para el mapa', function () {
    $db = dueno();
    $inst = demoId();
    $e = escenarioS38();
    $unidad = $db->table('mov_unidades')->insertGetId(['institucion_id' => $inst, 'placa' => 'M'.random_int(10000, 99999), 'capacidad' => 20]);
    $auxiliar = personaDemo('movilidad');
    $aux = $db->table('mov_conductores')->insertGetId(['institucion_id' => $inst, 'nombres' => 'Aux S38', 'numero_documento' => (string) random_int(30000000, 39999999), 'rol' => 'auxiliar', 'user_id' => $auxiliar->id]);
    $ruta = $db->table('mov_rutas')->insertGetId(['institucion_id' => $inst, 'nombre' => 'Ruta S38 '.uniqid(), 'turno' => 'manana', 'mov_unidad_id' => $unidad, 'auxiliar_id' => $aux]);
    $paradero = $db->table('mov_paraderos')->insertGetId(['institucion_id' => $inst, 'mov_ruta_id' => $ruta, 'nombre' => 'Óvalo', 'orden' => 1, 'latitud' => -12.121, 'longitud' => -77.030]);
    $anio = (int) $db->table('anios_escolares')->where('institucion_id', $inst)->where('anio', 2027)->value('id');
    $db->table('mov_asignaciones')->insert(['institucion_id' => $inst, 'alumno_id' => $e['alumno'], 'mov_ruta_id' => $ruta, 'mov_paradero_id' => $paradero, 'anio_escolar_id' => $anio]);

    $h = collect(enDemo($e['familia'], 'GET', '/familia/movilidad')->assertOk()->json('data'))->firstWhere('alumno_id', $e['alumno']);
    expect($h['paradero_ubicacion'])->toBe(['latitud' => -12.121, 'longitud' => -77.03])->and($h['en_vivo'])->toBeNull();

    $rec = enDemo($auxiliar, 'POST', "/movilidad/rutas/{$ruta}/recorridos", ['sentido' => 'ida'])->assertCreated()->json('recorrido_id');
    enDemo($auxiliar, 'POST', "/movilidad/recorridos/{$rec}/posiciones", ['posiciones' => [
        ['latitud' => -12.140, 'longitud' => -77.030, 'registrado_at' => now()->subSeconds(40)->toIso8601String()],
        ['latitud' => -12.135, 'longitud' => -77.030, 'registrado_at' => now()->subSeconds(20)->toIso8601String()],
    ]])->assertOk();
    $vivo = collect(enDemo($e['familia'], 'GET', '/familia/movilidad')->json('data'))->firstWhere('alumno_id', $e['alumno'])['en_vivo'];
    expect($vivo['trazo'])->toBe([[-12.14, -77.03], [-12.135, -77.03]])->and($vivo['llegada_min'])->toBeGreaterThan(0);

    // El aviso de cercanía abre la movilidad en la app.
    enDemo($auxiliar, 'POST', "/movilidad/recorridos/{$rec}/posiciones", ['posiciones' => [['latitud' => -12.1215, 'longitud' => -77.030]]])->assertOk();
    Http::assertSent(fn ($q) => str_contains(json_encode($q->data()), '"pantalla":"movilidad"'));
});
