<?php

use App\Modulos\SEG\Services\AlmacenArchivos;
use Illuminate\Http\UploadedFile;
use Illuminate\Support\Facades\Storage;

/*
| Vista de la app: el colegio la edita en la web y la app la lee con la marca de la plataforma.
*/

beforeEach(function () {
    Storage::fake(AlmacenArchivos::DISCO);
    $db = dueno();
    $sus = $db->table('suscripciones')->where('institucion_id', demoId())->value('id');
    $m = $db->table('modulos_catalogo')->where('codigo', 'ADM')->value('id');
    $db->table('suscripcion_modulos')->where('suscripcion_id', $sus)->where('modulo_id', $m)->update(['activo' => true]);
    // Cada prueba parte de la vista por defecto.
    $config = json_decode($db->table('instituciones')->where('id', demoId())->value('configuracion') ?? '{}', true) ?: [];
    unset($config['app']);
    $db->table('instituciones')->where('id', demoId())->update(['configuracion' => json_encode($config)]);
});

/** PNG de un color de $ancho × $alto sin depender de GD. */
function pngBanner(int $ancho, int $alto): string
{
    $fila = "\0".str_repeat("\x3a\x6f\x9f", $ancho);
    $trozo = fn (string $tipo, string $datos) => pack('N', strlen($datos)).$tipo.$datos.pack('N', crc32($tipo.$datos));

    return "\x89PNG\r\n\x1a\n".$trozo('IHDR', pack('NNCCCCC', $ancho, $alto, 8, 2, 0, 0, 0)).$trozo('IDAT', gzcompress(str_repeat($fila, $alto))).$trozo('IEND', '');
}

function vistaValida(array $cambios = []): array
{
    return array_replace_recursive([
        'bienvenida' => '¡Bienvenidos al cuarto bimestre!',
        'tarjetas' => [
            ['clave' => 'comunicado', 'visible' => true], ['clave' => 'pension', 'visible' => true], ['clave' => 'asistencia', 'visible' => true],
            ['clave' => 'notas', 'visible' => false], ['clave' => 'tareas', 'visible' => true], ['clave' => 'banner', 'visible' => true], ['clave' => 'servicios', 'visible' => true],
        ],
        'servicios_ocultos' => ['comedor'],
        'banner' => ['activo' => true, 'titulo' => 'Feria de ciencias', 'texto' => 'Este viernes en el patio central.', 'enlace' => 'https://colegio.example/feria', 'texto_enlace' => 'Ver programa',
            'desde' => now()->subDay()->toDateString(), 'hasta' => now()->addDays(3)->toDateString()],
    ], $cambios);
}

it('parte de la vista por defecto y la app recibe la marca de la plataforma', function () {
    dueno()->table('instituciones')->where('id', demoId())->update(['color_primario' => '#1d4ed8']);
    $r = enDemo(personaDemo('director'), 'GET', '/institucion/app')->assertOk();
    expect(collect($r->json('tarjetas'))->pluck('clave')->all())->toBe(['pension', 'asistencia', 'notas', 'tareas', 'comunicado', 'banner', 'servicios'])
        ->and(collect($r->json('tarjetas'))->every(fn ($t) => $t['visible']))->toBeTrue()
        ->and($r->json('banner.activo'))->toBeFalse()
        ->and($r->json('version'))->toBe(0);

    $app = enDemo(personaDemo('apoderado'), 'GET', '/app/vista')->assertOk();
    expect($app->json('marca.color_primario'))->toBe('#1d4ed8')
        ->and($app->json('banner'))->toBeNull()
        ->and($app->json('tarjetas'))->toHaveCount(7);
});

it('guarda la vista y la app la recibe con el orden, lo oculto y el banner vigente', function () {
    $director = personaDemo('director');
    $r = enDemo($director, 'PUT', '/institucion/app', vistaValida())->assertOk();
    expect($r->json('version'))->toBe(1)->and($r->json('banner.titulo'))->toBe('Feria de ciencias');

    $app = enDemo(personaDemo('apoderado'), 'GET', '/app/vista')->assertOk();
    expect($app->json('tarjetas'))->toBe(['comunicado', 'pension', 'asistencia', 'tareas', 'banner', 'servicios'])
        ->and($app->json('servicios_ocultos'))->toBe(['comedor'])
        ->and($app->json('bienvenida'))->toBe('¡Bienvenidos al cuarto bimestre!')
        ->and($app->json('banner'))->toMatchArray(['titulo' => 'Feria de ciencias', 'enlace' => 'https://colegio.example/feria', 'tiene_imagen' => false]);

    // Fuera de sus fechas el banner no llega a la app (sigue guardado para la web).
    enDemo($director, 'PUT', '/institucion/app', vistaValida(['banner' => ['desde' => now()->addDays(5)->toDateString(), 'hasta' => now()->addDays(9)->toDateString()]]))->assertOk();
    expect(enDemo(personaDemo('docente'), 'GET', '/app/vista')->json('banner'))->toBeNull();
    expect(enDemo($director, 'GET', '/institucion/app')->json('banner.titulo'))->toBe('Feria de ciencias');
});

it('valida enlaces, tarjetas y el título del anuncio, y solo quien configura el colegio la cambia', function () {
    $director = personaDemo('director');
    enDemo($director, 'PUT', '/institucion/app', vistaValida(['banner' => ['enlace' => 'javascript:alert(1)']]))->assertUnprocessable()->assertJsonValidationErrors('banner.enlace');
    enDemo($director, 'PUT', '/institucion/app', vistaValida(['tarjetas' => [0 => ['clave' => 'otra', 'visible' => true]]]))->assertUnprocessable();
    enDemo($director, 'PUT', '/institucion/app', vistaValida(['banner' => ['titulo' => null]]))->assertUnprocessable()->assertJsonValidationErrors('banner.titulo');
    enDemo($director, 'PUT', '/institucion/app', vistaValida(['servicios_ocultos' => ['teletransporte']]))->assertUnprocessable();
    enDemo($director, 'PUT', '/institucion/app', vistaValida(['banner' => ['desde' => '2026-12-10', 'hasta' => '2026-12-01']]))->assertUnprocessable()->assertJsonValidationErrors('banner.hasta');

    enDemo(personaDemo('apoderado'), 'PUT', '/institucion/app', vistaValida())->assertForbidden();
    enDemo(personaDemo('apoderado'), 'GET', '/institucion/app')->assertForbidden();
    enDemo(personaDemo('docente'), 'POST', '/institucion/app/banner')->assertForbidden();
});

it('sube y quita la imagen del banner, que ve todo el colegio', function () {
    $director = personaDemo('director');
    enDemo($director, 'PUT', '/institucion/app', vistaValida())->assertOk();
    actuarComo($director, true, demoId());
    $subida = test()->post('/api/v1/institucion/app/banner', ['imagen' => UploadedFile::fake()->createWithContent('feria.png', pngBanner(640, 240))],
        ['X-Institucion' => (string) demoId(), 'Accept' => 'application/json'])->assertOk();
    expect($subida->json('banner.tiene_imagen'))->toBeTrue()->and($subida->json('version'))->toBe(2);

    $img = enDemo(personaDemo('apoderado'), 'GET', '/app/vista/banner')->assertOk();
    expect($img->headers->get('Content-Type'))->toBe('image/png');

    actuarComo($director, true, demoId());
    test()->post('/api/v1/institucion/app/banner', ['imagen' => UploadedFile::fake()->createWithContent('chica.png', pngBanner(100, 50))],
        ['X-Institucion' => (string) demoId(), 'Accept' => 'application/json'])->assertUnprocessable()->assertJsonValidationErrors('imagen');

    expect(enDemo($director, 'DELETE', '/institucion/app/banner')->assertOk()->json('banner.tiene_imagen'))->toBeFalse();
    enDemo(personaDemo('apoderado'), 'GET', '/app/vista/banner')->assertNotFound();
});
