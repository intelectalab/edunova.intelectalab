<?php

namespace App\Modulos\MOB\Services;

use App\Models\User;
use App\Modulos\CAL\Services\Justificaciones;
use App\Modulos\PAG\Services\Morosidad;
use App\Modulos\PLA\Services\ModulosColegio;
use App\Modulos\POR\Services\PorteriaFamilia;
use App\Modulos\SEG\Services\Autorizacion;
use Illuminate\Support\Facades\DB;

/**
 * S39 · Resumen de dirección y oficina en la app: los indicadores del día y lo que espera una decisión.
 * Cada bloque sale solo si el colegio tiene su módulo y el usuario su permiso (así secretaría, tesorería,
 * coordinación o dirección ven lo suyo con la misma pantalla). Lo que no tiene permiso no viaja: queda en null.
 */
class InicioOficina
{
    public const LIMITE_PENDIENTES = 5;

    public function __construct(
        private ModulosColegio $modulos,
        private Autorizacion $autorizacion,
        private Justificaciones $justificaciones,
        private PorteriaFamilia $porteria,
        private Morosidad $morosidad,
    ) {}

    public function resumen(User $u): array
    {
        $puede = fn (string $modulo, string ...$permisos) => $this->modulos->activo($modulo) && collect($permisos)->contains(fn ($p) => $this->autorizacion->tiene($u, $p));

        return [
            'fecha' => now()->toDateString(),
            'asistencia' => $puede('CAL', 'cal.asistencia.ver') ? $this->asistenciaHoy() : null,
            'pagos' => $puede('PAG', 'pag.pagos.ver', 'pag.recaudacion.ver', 'pag.cobranza.ver') ? $this->pagos($u) : null,
            'justificaciones' => $puede('CAL', 'cal.asistencia.justificar') ? $this->justificaciones($u) : null,
            'salidas' => $puede('POR', 'por.salidas.autorizar') ? $this->salidas() : null,
            'tramites' => $puede('DOC', 'doc.tramites.ver') ? $this->tramites() : null,
            'conducta' => $puede('CAL', 'cal.conducta.ver') ? $this->conducta() : null,
            'admision' => $puede('ADM', 'adm.admision.ver') ? $this->admision() : null,
            'puede' => [
                'resolver_justificaciones' => $puede('CAL', 'cal.asistencia.justificar'),
                'autorizar_salidas' => $puede('POR', 'por.salidas.autorizar'),
            ],
        ];
    }

    /** Asistencia de hoy sobre los matriculados del año en curso: presentes (con tardanzas), faltas y sin registrar. */
    private function asistenciaHoy(): array
    {
        $hoy = now()->toDateString();
        // El año en curso: el abierto que contiene hoy; si no, el último abierto (como el resto de la plataforma).
        $anio = DB::table('anios_escolares')->where('estado', 'abierto')->where('fecha_inicio', '<=', $hoy)->where('fecha_fin', '>=', $hoy)->value('id')
            ?? DB::table('anios_escolares')->where('estado', 'abierto')->orderByDesc('anio')->value('id');
        $matriculados = (int) DB::table('matriculas')->where('estado', 'matriculado')->where('anio_escolar_id', $anio)->count();
        $c = DB::table('asistencias as x')->join('matriculas as m', fn ($j) => $j->on('m.alumno_id', '=', 'x.alumno_id')->where('m.estado', '=', 'matriculado')->where('m.anio_escolar_id', '=', $anio))
            ->where('x.fecha', $hoy)->selectRaw('x.estado, count(distinct x.alumno_id) as n')->groupBy('x.estado')->pluck('n', 'estado');
        $p = (int) ($c['P'] ?? 0);
        $t = (int) ($c['T'] ?? 0);
        $f = (int) ($c['F'] ?? 0);
        $j = (int) ($c['J'] ?? 0);
        $registrados = $p + $t + $f + $j;

        return [
            'matriculados' => $matriculados, 'presentes' => $p + $t, 'tardanzas' => $t, 'faltas' => $f, 'justificadas' => $j,
            'sin_registro' => max(0, $matriculados - $registrados),
            'porcentaje' => $registrados ? (int) round(($p + $t) * 100 / $registrados) : null,
            // Sábado, feriado o vacaciones: «sin registrar» no es un pendiente.
            'dia_de_clases' => app(DiaDeClases::class)->hoy($anio ? (int) $anio : null),
        ];
    }

    /** Recaudación del mes (pagos válidos) frente al mes anterior y la deuda vencida por tramo. */
    private function pagos(User $u): array
    {
        $ini = now()->startOfMonth();
        $mes = (float) DB::table('pagos')->where('estado', 'valido')->where('fecha', '>=', $ini)->sum('monto');
        $anterior = (float) DB::table('pagos')->where('estado', 'valido')->whereBetween('fecha', [$ini->copy()->subMonthNoOverflow(), now()->subMonthNoOverflow()])->sum('monto');
        $mora = $this->autorizacion->tiene($u, 'pag.cobranza.ver') ? $this->morosidad->resumen() : null;

        return [
            'recaudado_mes' => round($mes, 2),
            // Lo cobrado el mes anterior hasta el mismo día, para comparar con lo que va del mes.
            'recaudado_mes_anterior' => round($anterior, 2),
            'morosidad' => $mora === null ? null : [
                'familias' => array_sum(array_column($mora, 'familias')), 'deuda' => round(array_sum(array_column($mora, 'deuda')), 2), 'tramos' => $mora,
            ],
        ];
    }

    private function justificaciones(User $u): array
    {
        $pendientes = $this->justificaciones->bandeja($u, 'pendiente');

        return ['pendientes' => count($pendientes), 'lista' => array_slice(array_map(fn ($j) => [
            'id' => (int) $j['id'], 'alumno' => $j['alumno'], 'seccion' => $j['seccion'], 'desde' => $j['fecha_desde'], 'hasta' => $j['fecha_hasta'],
            'motivo' => $j['motivo'], 'faltas' => $j['faltas'], 'tiene_sustento' => $j['tiene_sustento'],
        ], $pendientes), 0, self::LIMITE_PENDIENTES)];
    }

    private function salidas(): array
    {
        $pendientes = $this->porteria->anticipadas(null, 'solicitada');

        return ['pendientes' => count($pendientes), 'lista' => array_slice(array_map(fn ($s) => [
            'id' => (int) $s['id'], 'alumno' => $s['alumno'], 'seccion' => $s['seccion'], 'fecha' => $s['fecha'], 'hora' => $s['hora'] ? substr((string) $s['hora'], 0, 5) : null,
            'motivo' => $s['motivo'], 'recoge' => $s['recoge'],
        ], $pendientes), 0, self::LIMITE_PENDIENTES)];
    }

    /** Trámites que esperan al colegio (los observados esperan a la familia y no cuentan). */
    private function tramites(): array
    {
        $porEstado = DB::table('tramites')->whereIn('estado', ['solicitado', 'en_revision', 'por_firmar'])->selectRaw('estado, count(*) as n')->groupBy('estado')->pluck('n', 'estado');

        return ['pendientes' => (int) $porEstado->sum(), 'por_firmar' => (int) ($porEstado['por_firmar'] ?? 0), 'nuevos' => (int) ($porEstado['solicitado'] ?? 0)];
    }

    private function conducta(): array
    {
        $q = DB::table('incidencias_conducta')->where('tipo', 'incidencia')->where('fecha', '>=', now()->subDays(6)->toDateString());

        return ['semana' => (int) (clone $q)->count(), 'graves' => (int) (clone $q)->where('gravedad', 'grave')->count()];
    }

    private function admision(): array
    {
        return [
            'nuevas_semana' => (int) DB::table('postulantes')->where('created_at', '>=', now()->subDays(7))->count(),
            'en_proceso' => (int) DB::table('postulantes')->whereIn('etapa', ['interesado', 'entrevista', 'evaluacion'])->count(),
        ];
    }
}
