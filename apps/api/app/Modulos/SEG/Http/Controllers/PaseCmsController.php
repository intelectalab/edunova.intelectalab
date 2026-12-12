<?php

namespace App\Modulos\SEG\Http\Controllers;

use App\Models\User;
use App\Modulos\SEG\Services\DosPasos;
use App\Modulos\SEG\Services\Sesion;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;
use Illuminate\Support\Facades\Cache;
use Illuminate\Support\Str;

/**
 * Ingreso único al Panel CMS: el superadmin que ya entró a la consola (con su segundo factor)
 * pide un pase y el sitio lo canjea por una sesión propia del CMS, sin volver a escribir la
 * contraseña. El pase es de un solo uso, dura un minuto y solo se guarda su huella.
 */
class PaseCmsController
{
    public const VIGENCIA_SEGUNDOS = 60;

    public function __construct(private Sesion $sesion, private DosPasos $dosPasos) {}

    public function emitir(Request $request): JsonResponse
    {
        $usuario = $request->user();
        if (! in_array('superadmin', $this->sesion->rolesPlataforma($usuario), true)) {
            return response()->json(['message' => 'No tienes acceso al Panel CMS.'], 403);
        }
        if (! in_array($this->dosPasos->estado($usuario, $usuario->currentAccessToken()), ['ok', 'no_requerido'], true)) {
            return response()->json(['message' => 'Confirma tu segundo factor antes de entrar al Panel CMS.'], 403);
        }

        $pase = Str::random(48);
        Cache::put(self::clave($pase), $usuario->id, self::VIGENCIA_SEGUNDOS);

        return response()->json(['pase' => $pase, 'vence_en' => self::VIGENCIA_SEGUNDOS]);
    }

    public function canjear(Request $request): JsonResponse
    {
        $datos = $request->validate(['pase' => ['required', 'string', 'size:48']]);
        $id = Cache::pull(self::clave($datos['pase']));
        $usuario = $id ? User::query()->find($id) : null;
        if (! $usuario || ! $usuario->activo || ! in_array('superadmin', $this->sesion->rolesPlataforma($usuario), true)) {
            return response()->json(['message' => 'El enlace al Panel CMS venció. Vuelve a abrirlo desde la consola.'], 422);
        }

        $token = $usuario->createToken('cms');
        $token->accessToken->forceFill(['dos_pasos_ok' => true])->save();

        return response()->json(['token' => $token->plainTextToken]);
    }

    private static function clave(string $pase): string
    {
        return 'pase-cms:'.hash('sha256', $pase);
    }
}
