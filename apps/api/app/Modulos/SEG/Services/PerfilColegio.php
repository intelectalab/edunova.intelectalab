<?php

namespace App\Modulos\SEG\Services;

use App\Models\User;
use App\Modulos\Compartido\ContextoInstitucion;
use App\Modulos\PLA\Services\ModulosColegio;
use Illuminate\Support\Facades\DB;

/**
 * Lo que la web y la app necesitan del colegio activo para armar el menú y la marca:
 * permisos del usuario, módulos encendidos, opción de aula (EDUN-26) y logo y color (EDUN-43).
 */
class PerfilColegio
{
    public function __construct(private Autorizacion $autorizacion, private ModulosColegio $modulos) {}

    /** @return array{permisos: list<string>, modulos: list<string>, aula_opcion: string, estado: string|null, marca: array{color_primario: string|null, tiene_logo: bool}, calendario: array<string, mixed>|null} */
    public function datos(User $usuario, int $institucionId): array
    {
        return DB::transaction(function () use ($usuario, $institucionId) {
            ContextoInstitucion::fijar($institucionId);
            $this->autorizacion->olvidar();
            $institucion = DB::table('instituciones')->where('id', $institucionId)->first(['estado', 'color_primario', 'logo_archivo_id']);
            $datos = [
                'permisos' => $this->autorizacion->permisos($usuario),
                'modulos' => $this->modulos->activos(),
                'aula_opcion' => $this->modulos->aulaOpcion(),
                'estado' => $institucion->estado ?? null,
                'marca' => [
                    'color_primario' => $institucion->color_primario ?? null,
                    'tiene_logo' => ($institucion->logo_archivo_id ?? null) !== null,
                ],
                'calendario' => $this->calendario(),
            ];
            $this->autorizacion->olvidar();

            return $datos;
        });
    }

    /**
     * El año escolar en curso y sus periodos (bimestres o trimestres), para que todos los roles vean en qué parte
     * del año están: el abierto o, si no hay, el que contiene la fecha de hoy. Null si el colegio aún no lo creó.
     *
     * @return array{anio: int, tipo_periodo: string, fecha_inicio: string, fecha_fin: string, periodos: list<array{numero: int, nombre: string, fecha_inicio: string, fecha_fin: string, estado: string}>}|null
     */
    private function calendario(): ?array
    {
        $hoy = now()->toDateString();
        $anio = DB::table('anios_escolares')->where('estado', 'abierto')->orderByDesc('anio')->first()
            ?? DB::table('anios_escolares')->where('fecha_inicio', '<=', $hoy)->where('fecha_fin', '>=', $hoy)->first();
        if (! $anio) {
            return null;
        }

        return [
            'anio' => (int) $anio->anio,
            'tipo_periodo' => $anio->tipo_periodo,
            'fecha_inicio' => (string) $anio->fecha_inicio,
            'fecha_fin' => (string) $anio->fecha_fin,
            'periodos' => DB::table('periodos')->where('anio_escolar_id', $anio->id)->orderBy('numero')
                ->get(['numero', 'nombre', 'fecha_inicio', 'fecha_fin', 'estado'])
                ->map(fn ($p) => ['numero' => (int) $p->numero, 'nombre' => $p->nombre, 'fecha_inicio' => (string) $p->fecha_inicio, 'fecha_fin' => (string) $p->fecha_fin, 'estado' => $p->estado])
                ->all(),
        ];
    }
}
