<?php

namespace App\Modulos\MOB\Services;

use Illuminate\Support\Facades\DB;

/** Si hoy hay clases: de lunes a viernes, dentro de las fechas del año escolar y fuera de sus feriados. */
class DiaDeClases
{
    public function hoy(?int $anioId): bool
    {
        $ahora = now();
        if (! $anioId || $ahora->dayOfWeekIso > 5) {
            return false;
        }
        $fecha = $ahora->toDateString();
        $anio = DB::table('anios_escolares')->where('id', $anioId)->first(['fecha_inicio', 'fecha_fin']);
        if (! $anio || $fecha < (string) $anio->fecha_inicio || $fecha > (string) $anio->fecha_fin) {
            return false;
        }

        return ! DB::table('feriados')->where('anio_escolar_id', $anioId)->where('fecha', $fecha)->exists();
    }
}
