<?php

namespace App\Modulos\MOB\Http\Controllers;

use App\Modulos\MOB\Services\InicioOficina;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;

/**
 * S39 · Resumen de dirección y oficina en la app. Las aprobaciones rápidas (justificaciones y salidas
 * anticipadas) usan las rutas que ya existen, con sus propios permisos.
 */
class AppOficinaController
{
    public function __construct(private InicioOficina $inicio) {}

    public function inicio(Request $request): JsonResponse
    {
        return response()->json($this->inicio->resumen($request->user()));
    }
}
