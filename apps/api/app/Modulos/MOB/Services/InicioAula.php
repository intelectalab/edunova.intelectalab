<?php

namespace App\Modulos\MOB\Services;

use App\Models\User;
use App\Modulos\ADM\Services\Horarios;
use App\Modulos\AUL\Services\Tareas;
use App\Modulos\CAL\Services\Asistencia;
use App\Modulos\PLA\Services\ModulosColegio;
use Illuminate\Support\Carbon;
use Illuminate\Support\Collection;
use Illuminate\Support\Facades\DB;

/**
 * S37 · Inicio del alumno y del docente en la app. El alumno ve sus pendientes del aula (tareas y
 * cuestionarios), sus préstamos y sus notas recientes; el docente, sus clases de hoy, las secciones con
 * asistencia por tomar y las entregas por revisar de todos sus cursos. Cada bloque, solo con su módulo.
 */
class InicioAula
{
    public function __construct(
        private ModulosColegio $modulos,
        private Asistencia $asistencia,
        private Horarios $horarios,
        private Tareas $tareas,
        private InicioFamilia $familia,
    ) {}

    // ── Alumno

    public function alumno(User $usuario): array
    {
        $a = DB::table('alumnos')->where('user_id', $usuario->id)->whereNull('eliminado_at')->first(['id', 'nombres', 'apellido_paterno', 'apellido_materno', 'foto_archivo_id']);
        $activos = array_values(array_filter(['AUL', 'BIB', 'CAL', 'ADM'], fn ($m) => $this->modulos->activo($m)));
        if (! $a) {
            return ['alumno' => null, 'pendientes' => ['tareas' => [], 'cuestionarios' => []], 'prestamos' => [], 'notas_recientes' => [], 'modulos' => $activos];
        }
        $id = (int) $a->id;
        $m = DB::table('matriculas as m')->join('anios_escolares as y', 'y.id', '=', 'm.anio_escolar_id')
            ->leftJoin('secciones as s', 's.id', '=', 'm.seccion_id')->leftJoin('grados as g', 'g.id', '=', 's.grado_id')
            ->where('m.alumno_id', $id)->where('m.estado', 'matriculado')->orderByDesc('y.anio')
            ->first(['m.seccion_id', DB::raw("g.nombre || ' ' || s.nombre as seccion")]);

        return [
            'alumno' => ['id' => $id, 'nombres' => $a->nombres, 'apellidos' => trim($a->apellido_paterno.' '.($a->apellido_materno ?? '')),
                'seccion' => $m?->seccion, 'tiene_foto' => (bool) $a->foto_archivo_id],
            'pendientes' => in_array('AUL', $activos, true) && $m?->seccion_id
                ? ['tareas' => $this->tareasPendientes($id, (int) $m->seccion_id), 'cuestionarios' => $this->cuestionariosPendientes($id, (int) $m->seccion_id)]
                : ['tareas' => [], 'cuestionarios' => []],
            'prestamos' => in_array('BIB', $activos, true) ? $this->prestamos($id) : [],
            'notas_recientes' => in_array('CAL', $activos, true) ? $this->familia->notasRecientes($id) : [],
            'modulos' => $activos,
        ];
    }

    /** Tareas publicadas sin entregar: las de las próximas dos semanas y las vencidas que aún aceptan entrega. */
    private function tareasPendientes(int $alumnoId, int $seccionId): array
    {
        return DB::table('aula_tareas as t')->join('aula_unidades as u', 'u.id', '=', 't.aula_unidad_id')->join('aula_cursos as ac', 'ac.id', '=', 'u.aula_curso_id')
            ->join('cargas_docentes as c', 'c.id', '=', 'ac.carga_docente_id')->join('areas_curriculares as ar', 'ar.id', '=', 'c.area_curricular_id')
            ->where('c.seccion_id', $seccionId)->where('ac.visible', true)->whereNotNull('t.publicada_at')
            ->whereNotExists(fn ($q) => $q->from('aula_entregas as e')->whereColumn('e.aula_tarea_id', 't.id')->where('e.alumno_id', $alumnoId))
            ->where('t.vence_at', '<=', now()->addDays(14))
            ->where(fn ($w) => $w->where('t.vence_at', '>=', now())->orWhere(fn ($x) => $x->where('t.acepta_tardias', true)->where('t.vence_at', '>=', now()->subDays(14))))
            ->orderBy('t.vence_at')->limit(10)
            ->get(['t.id', 't.titulo', 't.vence_at', 't.acepta_tardias', 'ac.id as curso_id', 'ar.nombre as curso'])
            ->map(fn ($t) => ['id' => (int) $t->id, 'titulo' => $t->titulo, 'vence_at' => $t->vence_at, 'curso_id' => (int) $t->curso_id, 'curso' => $t->curso,
                'atrasada' => Carbon::parse($t->vence_at)->isPast()])->all();
    }

    /** Cuestionarios abiertos con intentos por usar. */
    private function cuestionariosPendientes(int $alumnoId, int $seccionId): array
    {
        return DB::table('aula_cuestionarios as q')->join('aula_unidades as u', 'u.id', '=', 'q.aula_unidad_id')->join('aula_cursos as ac', 'ac.id', '=', 'u.aula_curso_id')
            ->join('cargas_docentes as c', 'c.id', '=', 'ac.carga_docente_id')->join('areas_curriculares as ar', 'ar.id', '=', 'c.area_curricular_id')
            ->where('c.seccion_id', $seccionId)->where('ac.visible', true)->whereNotNull('q.publicado_at')
            ->where(fn ($w) => $w->whereNull('q.abre_at')->orWhere('q.abre_at', '<=', now()))
            ->where(fn ($w) => $w->whereNull('q.cierra_at')->orWhere('q.cierra_at', '>=', now()))
            ->orderByRaw('q.cierra_at nulls last')->limit(10)
            ->get(['q.id', 'q.titulo', 'q.cierra_at', 'q.minutos', 'q.intentos_max', 'ac.id as curso_id', 'ar.nombre as curso'])
            ->map(function ($q) use ($alumnoId) {
                $usados = DB::table('aula_intentos')->where('aula_cuestionario_id', $q->id)->where('alumno_id', $alumnoId)->whereNotNull('enviado_at')->count();
                $extra = (int) DB::table('aula_intentos_extra')->where('aula_cuestionario_id', $q->id)->where('alumno_id', $alumnoId)->sum('cantidad');

                return ['id' => (int) $q->id, 'titulo' => $q->titulo, 'cierra_at' => $q->cierra_at, 'minutos' => $q->minutos ? (int) $q->minutos : null,
                    'curso_id' => (int) $q->curso_id, 'curso' => $q->curso, 'intentos_restantes' => max(0, (int) $q->intentos_max + $extra - $usados)];
            })
            ->filter(fn ($q) => $q['intentos_restantes'] > 0)->values()->all();
    }

    private function prestamos(int $alumnoId): array
    {
        return DB::table('bib_prestamos as p')->join('bib_ejemplares as e', 'e.id', '=', 'p.bib_ejemplar_id')->join('bib_libros as l', 'l.id', '=', 'e.bib_libro_id')
            ->where('p.lector_tipo', 'alumno')->where('p.lector_id', $alumnoId)->whereNull('p.devuelto_at')->orderBy('p.vence')
            ->get(['p.id', 'l.titulo', 'l.autor', 'p.vence'])
            ->map(fn ($x) => ['id' => (int) $x->id, 'titulo' => $x->titulo, 'autor' => $x->autor, 'vence' => (string) $x->vence, 'vencido' => $x->vence < now()->toDateString()])->all();
    }

    // ── Docente

    public function docente(User $usuario): array
    {
        $p = DB::table('personal')->where('user_id', $usuario->id)->first(['id', 'nombres', 'apellidos']);
        $activos = array_values(array_filter(['AUL', 'CAL', 'ADM'], fn ($m) => $this->modulos->activo($m)));
        $anio = (int) DB::table('anios_escolares')->orderByRaw("estado = 'abierto' desc")->orderByDesc('anio')->value('id');
        $hoy = now()->toDateString();
        $secciones = in_array('CAL', $activos, true) && $anio ? collect($this->asistencia->secciones($usuario, $anio)) : collect();
        $tomadas = $secciones->isEmpty() ? collect() : $this->seccionesConAsistencia($secciones->pluck('id')->map(fn ($i) => (int) $i)->all(), $hoy);

        return [
            'docente' => $p ? ['id' => (int) $p->id, 'nombres' => $p->nombres, 'apellidos' => $p->apellidos] : null,
            'clases_hoy' => $p && $anio && in_array('ADM', $activos, true) ? $this->clasesDeHoy((int) $p->id, $anio) : [],
            'secciones' => $secciones->map(fn ($s) => ['id' => (int) $s['id'], 'nombre' => $s['nombre'], 'asistencia_tomada' => $tomadas->contains((int) $s['id'])])->values()->all(),
            'tutor_de' => $p ? DB::table('secciones as s')->join('grados as g', 'g.id', '=', 's.grado_id')->where('s.tutor_personal_id', $p->id)->where('s.anio_escolar_id', $anio)
                ->orderBy('g.numero')->orderBy('s.nombre')->selectRaw("g.nombre || ' ' || s.nombre as nombre")->pluck('nombre')->all() : [],
            'por_revisar' => $p && in_array('AUL', $activos, true) ? $this->consultaPorRevisar((int) $p->id)->count() : 0,
            'modulos' => $activos,
            // La app pide «asistencia de hoy por tomar» solo si hoy hay clases.
            'dia_de_clases' => app(DiaDeClases::class)->hoy($anio ?: null),
        ];
    }

    /**
     * Secciones con la asistencia del día tomada: la registró el docente (web o app) o ya están todos sus alumnos.
     * Los ingresos por la puerta (carné o DNI) llenan la asistencia de a uno: no bastan para darla por tomada.
     *
     * @param  list<int>  $ids
     * @return Collection<int, int>
     */
    private function seccionesConAsistencia(array $ids, string $hoy)
    {
        $registros = DB::table('asistencias')->whereIn('seccion_id', $ids)->where('fecha', $hoy)->whereNull('horario_sesion_id')
            ->groupBy('seccion_id')->selectRaw("seccion_id, count(distinct alumno_id) as n, bool_or(origen in ('web', 'movil')) as del_docente")->get();
        $alumnos = DB::table('matriculas')->whereIn('seccion_id', $ids)->where('estado', 'matriculado')->groupBy('seccion_id')
            ->selectRaw('seccion_id, count(*) as n')->pluck('n', 'seccion_id');

        return $registros->filter(fn ($r) => $r->del_docente || (int) $r->n >= (int) ($alumnos[$r->seccion_id] ?? PHP_INT_MAX))
            ->pluck('seccion_id')->map(fn ($i) => (int) $i)->values();
    }

    private function clasesDeHoy(int $personalId, int $anioId): array
    {
        $dia = now()->dayOfWeekIso;
        if ($dia > 6) {
            return [];
        }

        return DB::table('horario_sesiones as h')->join('bloques_horarios as b', 'b.id', '=', 'h.bloque_horario_id')
            ->join('cargas_docentes as c', 'c.id', '=', 'h.carga_docente_id')->join('areas_curriculares as a', 'a.id', '=', 'c.area_curricular_id')
            ->join('secciones as s', 's.id', '=', 'h.seccion_id')->join('grados as g', 'g.id', '=', 's.grado_id')->leftJoin('ambientes as am', 'am.id', '=', 'h.ambiente_id')
            ->where('h.personal_id', $personalId)->where('h.anio_escolar_id', $anioId)->where('h.dia_semana', $dia)->orderBy('b.hora_inicio')
            ->get(['b.hora_inicio', 'b.hora_fin', 'a.nombre as area', 's.id as seccion_id', DB::raw("g.nombre || ' ' || s.nombre as seccion"), 'am.nombre as ambiente'])
            ->map(fn ($c) => ['inicio' => substr((string) $c->hora_inicio, 0, 5), 'fin' => substr((string) $c->hora_fin, 0, 5), 'area' => $c->area,
                'seccion_id' => (int) $c->seccion_id, 'seccion' => $c->seccion, 'ambiente' => $c->ambiente])->all();
    }

    /** Entregas sin revisar de los cursos del docente, las más antiguas primero. */
    public function porRevisar(User $usuario): array
    {
        $p = (int) DB::table('personal')->where('user_id', $usuario->id)->value('id');
        if (! $p) {
            return [];
        }
        $escalas = [];

        return $this->consultaPorRevisar($p)->orderBy('e.entregado_at')->limit(100)
            ->get(['e.id', 'e.alumno_id', 'e.entregado_at', 'e.tardia', 'e.texto', 'e.archivo_id', 't.id as tarea_id', 't.titulo as tarea', 'ac.id as curso_id', 'ar.nombre as area',
                DB::raw("g.nombre || ' ' || s.nombre as seccion"), DB::raw("a.apellido_paterno || ' ' || coalesce(a.apellido_materno, '') || ', ' || a.nombres as alumno")])
            ->map(function ($e) use (&$escalas) {
                $escalas[$e->curso_id] ??= $this->tareas->escala((int) $e->curso_id);

                return ['id' => (int) $e->id, 'curso_id' => (int) $e->curso_id, 'tarea_id' => (int) $e->tarea_id, 'tarea' => $e->tarea, 'curso' => "{$e->area} · {$e->seccion}",
                    'alumno_id' => (int) $e->alumno_id, 'alumno' => $e->alumno, 'entregado_at' => $e->entregado_at, 'tardia' => (bool) $e->tardia,
                    'texto' => $e->texto ? mb_substr($e->texto, 0, 600) : null, 'tiene_archivo' => $e->archivo_id !== null, 'escala' => $escalas[$e->curso_id]];
            })->all();
    }

    private function consultaPorRevisar(int $personalId)
    {
        return DB::table('aula_entregas as e')->join('aula_tareas as t', 't.id', '=', 'e.aula_tarea_id')->join('aula_unidades as u', 'u.id', '=', 't.aula_unidad_id')
            ->join('aula_cursos as ac', 'ac.id', '=', 'u.aula_curso_id')->join('cargas_docentes as c', 'c.id', '=', 'ac.carga_docente_id')
            ->join('areas_curriculares as ar', 'ar.id', '=', 'c.area_curricular_id')->join('secciones as s', 's.id', '=', 'c.seccion_id')->join('grados as g', 'g.id', '=', 's.grado_id')
            ->join('alumnos as a', 'a.id', '=', 'e.alumno_id')->where('c.personal_id', $personalId)->whereNull('e.revisado_at');
    }

    /** Horario propio: el del docente (sus bloques en todas las secciones) o el de la sección del alumno. */
    public function miHorario(User $usuario): ?array
    {
        $p = DB::table('personal')->where('user_id', $usuario->id)->value('id');
        if ($p) {
            $anio = (int) DB::table('anios_escolares')->orderByRaw("estado = 'abierto' desc")->orderByDesc('anio')->value('id');
            if (! DB::table('horario_sesiones')->where('personal_id', $p)->where('anio_escolar_id', $anio)->exists()) {
                return null;
            }
            $h = $this->horarios->ver($anio, null, (int) $p);

            return [
                'titulo' => 'Mi horario', 'modo' => 'docente', 'dias' => $h['dias'],
                'bloques' => array_map(fn ($b) => ['id' => (int) $b['id'], 'orden' => (int) $b['orden'], 'hora_inicio' => substr((string) $b['hora_inicio'], 0, 5),
                    'hora_fin' => substr((string) $b['hora_fin'], 0, 5), 'es_recreo' => (bool) $b['es_recreo']], $h['bloques']),
                'celdas' => array_map(fn ($c) => ['dia_semana' => (int) $c['dia_semana'], 'bloque_horario_id' => (int) $c['bloque_horario_id'],
                    'area' => $c['area'], 'docente' => $c['seccion'], 'ambiente' => $c['ambiente']], $h['celdas']),
            ];
        }
        $alumno = DB::table('alumnos')->where('user_id', $usuario->id)->value('id');

        return $alumno ? $this->familia->horario((int) $alumno) : null;
    }
}
