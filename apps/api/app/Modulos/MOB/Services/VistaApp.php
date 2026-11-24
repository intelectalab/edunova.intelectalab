<?php

namespace App\Modulos\MOB\Services;

use App\Modulos\Compartido\ContextoInstitucion;
use App\Modulos\SEG\Models\Archivo;
use App\Modulos\SEG\Services\AlmacenArchivos;
use App\Modulos\SEG\Services\Auditoria;
use Illuminate\Http\UploadedFile;
use Illuminate\Support\Facades\DB;

/**
 * Vista de la app: lo que el colegio decide desde la web sobre cómo se ve la app (mensaje de bienvenida,
 * orden y visibilidad de las tarjetas del inicio, servicios visibles y un banner de anuncios con fechas).
 * El color y el logo son los de la plataforma (instituciones.color_primario y logo_archivo_id).
 * Se guarda en instituciones.configuracion['app']; `version` sube en cada cambio para que la app y la
 * web vuelvan a pedir la imagen del banner.
 */
class VistaApp
{
    public const TARJETAS = ['pension', 'asistencia', 'notas', 'tareas', 'comunicado', 'banner', 'servicios'];

    public const SERVICIOS = ['movilidad', 'comedor', 'recojo', 'autorizaciones', 'tramites', 'salud', 'biblioteca'];

    public function __construct(private AlmacenArchivos $almacen, private Auditoria $auditoria) {}

    /** Configuración completa para el editor de la web. */
    public function leer(): array
    {
        $c = $this->guardada();

        return [
            'bienvenida' => $c['bienvenida'],
            'tarjetas' => $c['tarjetas'],
            'servicios_ocultos' => $c['servicios_ocultos'],
            'banner' => self::sinArchivo($c['banner']),
            'version' => $c['version'],
        ];
    }

    /**
     * Lo que la app necesita para pintarse: marca de la plataforma y la vista, con el banner solo si está
     * activo y dentro de sus fechas.
     */
    public function paraApp(): array
    {
        $i = DB::table('instituciones')->where('id', ContextoInstitucion::requerido())->first(['nombre', 'color_primario', 'logo_archivo_id']);
        $c = $this->guardada();
        $hoy = now()->toDateString();
        $b = $c['banner'];
        $vigente = $b['activo'] && ($b['titulo'] || $b['imagen_archivo_id'])
            && (! $b['desde'] || $b['desde'] <= $hoy) && (! $b['hasta'] || $b['hasta'] >= $hoy);

        return [
            'marca' => ['nombre' => $i->nombre, 'color_primario' => $i->color_primario ? trim($i->color_primario) : null, 'tiene_logo' => $i->logo_archivo_id !== null],
            'bienvenida' => $c['bienvenida'],
            'tarjetas' => array_values(array_map(fn ($t) => $t['clave'], array_filter($c['tarjetas'], fn ($t) => $t['visible']))),
            'servicios_ocultos' => $c['servicios_ocultos'],
            'banner' => $vigente ? self::sinArchivo($b) : null,
            'version' => $c['version'],
        ];
    }

    /** @param  array{bienvenida?: string|null, tarjetas: list<array{clave: string, visible: bool}>, servicios_ocultos: list<string>, banner: array<string, mixed>}  $d */
    public function guardar(array $d, int $usuarioId): array
    {
        $antes = $this->leer();
        $actual = $this->guardada();
        $nueva = self::normalizar([
            'bienvenida' => $d['bienvenida'] ?? null,
            'tarjetas' => $d['tarjetas'],
            'servicios_ocultos' => $d['servicios_ocultos'],
            'banner' => ['imagen_archivo_id' => $actual['banner']['imagen_archivo_id']] + $d['banner'],
            'version' => $actual['version'] + 1,
        ]);
        $this->escribir($nueva);
        $this->auditoria->registrar('vista_app_editada', 'instituciones', ContextoInstitucion::requerido(), $antes, $this->leer());

        return $this->leer();
    }

    public function guardarImagen(UploadedFile $imagen, int $usuarioId): array
    {
        $c = $this->guardada();
        $archivo = $this->almacen->guardar($imagen, $usuarioId);
        $c['banner']['imagen_archivo_id'] = $archivo->id;
        $c['version']++;
        $this->escribir($c);
        $this->auditoria->registrar('vista_app_banner', 'instituciones', ContextoInstitucion::requerido(), null, ['imagen_archivo_id' => $archivo->id]);

        return $this->leer();
    }

    public function quitarImagen(): array
    {
        $c = $this->guardada();
        if ($c['banner']['imagen_archivo_id']) {
            $c['banner']['imagen_archivo_id'] = null;
            $c['version']++;
            $this->escribir($c);
            $this->auditoria->registrar('vista_app_banner', 'instituciones', ContextoInstitucion::requerido(), null, ['imagen_archivo_id' => null]);
        }

        return $this->leer();
    }

    public function imagen(): ?Archivo
    {
        $id = $this->guardada()['banner']['imagen_archivo_id'];

        return $id ? Archivo::query()->find($id) : null;
    }

    /** Completa con los valores por defecto: cada tarjeta y servicio conocido una sola vez, en orden. */
    public static function normalizar(array $c): array
    {
        $tarjetas = [];
        foreach ($c['tarjetas'] ?? [] as $t) {
            $clave = is_array($t) ? ($t['clave'] ?? null) : null;
            if (in_array($clave, self::TARJETAS, true) && ! isset($tarjetas[$clave])) {
                $tarjetas[$clave] = ['clave' => $clave, 'visible' => (bool) ($t['visible'] ?? true)];
            }
        }
        foreach (self::TARJETAS as $clave) {
            $tarjetas[$clave] ??= ['clave' => $clave, 'visible' => true];
        }
        $b = is_array($c['banner'] ?? null) ? $c['banner'] : [];
        $texto = fn ($v, int $max) => is_string($v) && trim($v) !== '' ? mb_substr(trim($v), 0, $max) : null;

        return [
            'bienvenida' => $texto($c['bienvenida'] ?? null, 80),
            'tarjetas' => array_values($tarjetas),
            'servicios_ocultos' => array_values(array_intersect(self::SERVICIOS, (array) ($c['servicios_ocultos'] ?? []))),
            'banner' => [
                'activo' => (bool) ($b['activo'] ?? false),
                'titulo' => $texto($b['titulo'] ?? null, 80),
                'texto' => $texto($b['texto'] ?? null, 200),
                'enlace' => $texto($b['enlace'] ?? null, 300),
                'texto_enlace' => $texto($b['texto_enlace'] ?? null, 30),
                'desde' => $texto($b['desde'] ?? null, 10),
                'hasta' => $texto($b['hasta'] ?? null, 10),
                'imagen_archivo_id' => isset($b['imagen_archivo_id']) ? (int) $b['imagen_archivo_id'] : null,
            ],
            'version' => (int) ($c['version'] ?? 0),
        ];
    }

    private function guardada(): array
    {
        $fila = DB::table('instituciones')->where('id', ContextoInstitucion::requerido())->value('configuracion');
        $config = json_decode($fila ?? '{}', true) ?: [];

        return self::normalizar($config['app'] ?? []);
    }

    private function escribir(array $app): void
    {
        $id = ContextoInstitucion::requerido();
        DB::transaction(function () use ($id, $app) {
            $fila = DB::table('instituciones')->where('id', $id)->lockForUpdate()->value('configuracion');
            $config = json_decode($fila ?? '{}', true) ?: [];
            $config['app'] = $app;
            DB::table('instituciones')->where('id', $id)->update(['configuracion' => json_encode($config, JSON_UNESCAPED_UNICODE)]);
        });
    }

    private static function sinArchivo(array $b): array
    {
        $tiene = $b['imagen_archivo_id'] !== null;
        unset($b['imagen_archivo_id']);

        return $b + ['tiene_imagen' => $tiene];
    }
}
