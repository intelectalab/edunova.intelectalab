<?php

namespace App\Modulos\MOB\Http\Controllers;

use App\Modulos\MOB\Services\InicioAula;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;

/**
 * S37 · App del alumno y del docente: inicio de cada uno, horario propio y entregas por revisar.
 * Revisar una entrega, tomar asistencia y registrar conducta usan las rutas que ya existen.
 */
class AppAulaController
{
    public function __construct(private InicioAula $inicio) {}

    public function alumno(Request $request): JsonResponse
    {
        return response()->json($this->inicio->alumno($request->user()));
    }

    public function docente(Request $request): JsonResponse
    {
        return response()->json($this->inicio->docente($request->user()));
    }

    public function porRevisar(Request $request): JsonResponse
    {
        return response()->json(['data' => $this->inicio->porRevisar($request->user())]);
    }

    public function miHorario(Request $request): JsonResponse
    {
        return response()->json(['horario' => $this->inicio->miHorario($request->user())]);
    }
}
