<?php

namespace App\Modulos\MOB\Services;

use Illuminate\Support\Carbon;
use Illuminate\Support\Facades\DB;

/** Si hay clases un día: de lunes a viernes, dentro de las fechas del año escolar y fuera de sus feriados. */
class DiaDeClases
{
    public function hoy(?int $anioId): bool
    {
        return $this->fecha(now()->toDateString(), $anioId);
    }

    /** Si la fecha (Y-m-d) es día de clases en ese año escolar. */
    public function fecha(string $fecha, ?int $anioId): bool
    {
        if (! $anioId || Carbon::parse($fecha)->dayOfWeekIso > 5) {
            return false;
        }
        $anio = DB::table('anios_escolares')->where('id', $anioId)->first(['fecha_inicio', 'fecha_fin']);
        if (! $anio || $fecha < (string) $anio->fecha_inicio || $fecha > (string) $anio->fecha_fin) {
            return false;
        }

        return ! DB::table('feriados')->where('anio_escolar_id', $anioId)->where('fecha', $fecha)->exists();
    }

    /** Si la fecha es día de clases para la sección (según su año escolar). */
    public function deSeccion(string $fecha, int $seccionId): bool
    {
        return $this->fecha($fecha, (int) DB::table('secciones')->where('id', $seccionId)->value('anio_escolar_id') ?: null);
    }
}
