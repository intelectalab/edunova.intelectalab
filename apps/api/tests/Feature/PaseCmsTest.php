<?php

use Database\Seeders\DemoSeeder;

/*
| Ingreso único al Panel CMS: la consola pide un pase y el sitio lo canjea por su sesión.
*/

function tokenPase(string $usuario): string
{
    return test()->postJson('/api/v1/auth/ingresar', ['usuario' => $usuario, 'password' => DemoSeeder::DEMO_PASSWORD])->assertOk()->json('token');
}

it('el superadmin con su segundo factor recibe un pase de un solo uso que abre el Panel CMS', function () {
    $token = tokenPase('superadmin@demo.edunova.pe');
    verificarToken($token);

    $pase = $this->withToken($token)->postJson('/api/v1/auth/pase-cms')->assertOk()->assertJsonPath('vence_en', 60)->json('pase');
    expect($pase)->toHaveLength(48);
    app('auth')->forgetGuards();

    $cms = $this->withHeaders(['Authorization' => ''])->postJson('/api/v1/auth/pase-cms/canjear', ['pase' => $pase])->assertOk()->json('token');
    app('auth')->forgetGuards();
    $this->withToken($cms)->getJson('/api/v1/cms/sesion')->assertOk()->assertJsonPath('usuario.rol', 'superadmin');

    // Un solo uso.
    app('auth')->forgetGuards();
    $this->withHeaders(['Authorization' => ''])->postJson('/api/v1/auth/pase-cms/canjear', ['pase' => $pase])->assertStatus(422);
});

it('sin el segundo factor confirmado no hay pase (el staff de la plataforma siempre lo necesita)', function () {
    $this->withToken(tokenPase('superadmin@demo.edunova.pe'))->postJson('/api/v1/auth/pase-cms')
        ->assertForbidden()->assertJson(['message' => 'Confirma tu segundo factor antes de entrar al Panel CMS.']);
});

it('un usuario de colegio no recibe pase y un pase inventado no sirve', function () {
    $token = tokenPase('director@demo.edunova.pe');
    verificarToken($token);
    $this->withToken($token)->postJson('/api/v1/auth/pase-cms')->assertForbidden();
    app('auth')->forgetGuards();

    $this->withHeaders(['Authorization' => ''])->postJson('/api/v1/auth/pase-cms/canjear', ['pase' => str_repeat('a', 48)])
        ->assertStatus(422)->assertJson(['message' => 'El enlace al Panel CMS venció. Vuelve a abrirlo desde la consola.']);
});
