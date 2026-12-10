<?php

use App\Modulos\AUL\Services\Comunidad;
use App\Modulos\BIB\Services\Biblioteca;
use App\Modulos\CAL\Services\Tutoria;
use App\Modulos\COM\Services\Comunicados;
use App\Modulos\COM\Services\LibroReclamaciones;
use App\Modulos\COM\Services\Mensajeria;
use App\Modulos\Compartido\ContextoInstitucion;
use App\Modulos\Compartido\Correo\CorreoDePrueba;
use App\Modulos\Compartido\Correo\CorreoTransaccional;
use App\Modulos\Compartido\Monitoreo\Monitoreo;
use App\Modulos\DOC\Services\Expedientes;
use App\Modulos\LAB\Services\Laboratorios;
use App\Modulos\MDL\Services\ConectorMoodle;
use App\Modulos\MOV\Services\SeguimientoMovilidad;
use App\Modulos\PAG\Services\Convenios;
use App\Modulos\PLA\Services\MesaDeAyuda;
use App\Modulos\PLA\Services\Suspensiones;
use App\Modulos\SEG\Services\AlmacenArchivos;
use App\Modulos\SIT\Services\BibliotecaMedios;
use App\Modulos\TIE\Services\Tienda;
use Illuminate\Filesystem\AwsS3V3Adapter;
use Illuminate\Foundation\Inspiring;
use Illuminate\Support\Facades\Artisan;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Facades\Schedule;
use Illuminate\Support\Facades\Storage;

Artisan::command('inspire', function () {
    $this->comment(Inspiring::quote());
})->purpose('Display an inspiring quote');

// EDUN-207 / EDUN-237 · Crea los buckets si no existen: «objetos» (privado, archivos de los
// colegios) y «medios_sitio» (público, imágenes del sitio web).
Artisan::command('objetos:preparar', function () {
    foreach ([AlmacenArchivos::DISCO, BibliotecaMedios::DISCO] as $nombreDisco) {
        /** @var AwsS3V3Adapter $disco */
        $disco = Storage::disk($nombreDisco);
        $cliente = $disco->getClient();
        $bucket = config("filesystems.disks.{$nombreDisco}.bucket");
        if ($cliente->doesBucketExistV2($bucket, false)) {
            $this->info("El bucket «{$bucket}» ya existe.");

            continue;
        }
        $cliente->createBucket(['Bucket' => $bucket]);
        $this->info("Bucket «{$bucket}» creado.");
    }
})->purpose('Crea los buckets del almacenamiento de objetos si no existen');

// EDUN-208 · Envía un correo de prueba por la cola (en local llega a Mailpit: http://localhost:8026).
Artisan::command('correo:probar {email}', function (string $email) {
    $id = app(CorreoTransaccional::class)->enviar(new CorreoDePrueba, $email, 'prueba');
    $this->info("Correo en cola (bitácora #{$id}).");
})->purpose('Envía un correo de prueba por la cola');

// EDUN-206 · Revisión del monitoreo (la corre edunova-vigilancia.timer cada 5 minutos en el VPS).
Artisan::command('monitoreo:revisar', function (Monitoreo $monitoreo) {
    $problemas = $monitoreo->revisar();
    $problemas === [] ? $this->info('Todo en orden.') : $this->warn(implode(PHP_EOL, $problemas));

    return $problemas === [] ? 0 : 1;
})->purpose('Revisa la salud, los 5xx y la cola, y avisa al equipo técnico si algo falla');

// EDUN-31 · Alerta al 75 % del plazo y escalamiento de los tickets vencidos.
Artisan::command('soporte:vigilar-sla', function (CorreoTransaccional $correo) {
    $r = MesaDeAyuda::plataforma()->vigilar($correo);
    $this->info("Alertas: {$r['alertas']} · escalados: {$r['escalados']}");
})->purpose('Avisa al staff de los tickets al 75 % del plazo y escala los vencidos');

// EDUN-28 · Avisos de 7 y 3 días al promotor y suspensiones programadas para hoy.
Artisan::command('plataforma:suspensiones', function (Suspensiones $suspensiones) {
    $r = $suspensiones->procesar();
    $this->info("Avisos: {$r['avisos']} · suspendidos: {$r['suspendidos']}");
})->purpose('Envía los avisos de suspensión y suspende los colegios con fecha vencida');

// En el VPS, edunova-programador.timer corre «php artisan schedule:run» cada minuto.
Schedule::command('soporte:vigilar-sla')->everyFiveMinutes()->withoutOverlapping();
Schedule::command('plataforma:suspensiones')->dailyAt('07:00')->timezone('America/Lima');

// EDUN-103 · Alertas de riesgo: se evalúan cada mañana en cada colegio activo.
Artisan::command('cal:alertas', function () {
    $total = 0;
    foreach (DB::connection('plataforma')->table('instituciones')->whereIn('estado', ['activo', 'implementacion'])->pluck('id') as $inst) {
        $total += DB::transaction(function () use ($inst) {
            ContextoInstitucion::fijar((int) $inst);

            return app(Tutoria::class)->evaluarAlertas();
        });
    }
    $this->info("Alertas nuevas: {$total}");
})->purpose('Evalúa las reglas de riesgo académico en cada colegio');
Schedule::command('cal:alertas')->dailyAt('06:30')->timezone('America/Lima')->withoutOverlapping();

// EDUN-60 / EDUN-64 / EDUN-67 · Comunicados programados, recordatorio de eventos y reclamos por vencer.
Artisan::command('com:programados', function () {
    $n = 0;
    foreach (DB::connection('plataforma')->table('comunicados')->where('estado', 'programado')->where('programado_para', '<=', now())->distinct()->pluck('institucion_id') as $inst) {
        $n += DB::transaction(function () use ($inst) {
            ContextoInstitucion::fijar((int) $inst);

            return app(Comunicados::class)->enviarProgramados();
        });
    }
    // S38 · Mensajes de la familia escritos fuera del horario: el aviso sale cuando se entregan.
    $m = 0;
    foreach (DB::connection('plataforma')->table('mensajes')->whereNull('avisado_at')->where('entregar_at', '<=', now())->distinct()->pluck('institucion_id') as $inst) {
        $m += DB::transaction(function () use ($inst) {
            ContextoInstitucion::fijar((int) $inst);

            return app(Mensajeria::class)->avisarEntregados();
        });
    }
    $this->info("Destinatarios: {$n} · Mensajes avisados: {$m}");
})->purpose('Envía los comunicados programados y avisa los mensajes entregados fuera de horario');
Artisan::command('com:recordatorios', function () {
    foreach (DB::connection('plataforma')->table('instituciones')->whereIn('estado', ['activo', 'implementacion'])->pluck('id') as $inst) {
        DB::transaction(function () use ($inst) {
            ContextoInstitucion::fijar((int) $inst);
            app(Comunicados::class)->recordarEventos();
            app(LibroReclamaciones::class)->alertarPorVencer();
        });
    }
})->purpose('Recordatorio de eventos de mañana y reclamos por vencer');
Schedule::command('com:programados')->everyMinute()->withoutOverlapping();
Schedule::command('com:recordatorios')->dailyAt('08:00')->timezone('America/Lima')->withoutOverlapping();

// EDUN-86 · Convenios: recordatorio de cuota, cuotas vencidas e incumplidos (30 días).
Artisan::command('pag:convenios', function () {
    foreach (DB::connection('plataforma')->table('convenios_fraccionamiento')->where('estado', 'vigente')->distinct()->pluck('institucion_id') as $inst) {
        DB::transaction(function () use ($inst) {
            ContextoInstitucion::fijar((int) $inst);
            app(Convenios::class)->revisar();
        });
    }
})->purpose('Revisa las cuotas de los convenios de fraccionamiento');
Schedule::command('pag:convenios')->dailyAt('07:30')->timezone('America/Lima')->withoutOverlapping();

// EDUN-119 / EDUN-120 · Documentos de expedientes y contratos por vencer (30 y 7 días, y el día).
Artisan::command('doc:vencimientos', function () {
    $n = 0;
    foreach (DB::connection('plataforma')->table('instituciones')->whereIn('estado', ['activo', 'implementacion'])->pluck('id') as $inst) {
        $n += DB::transaction(function () use ($inst) {
            ContextoInstitucion::fijar((int) $inst);

            return app(Expedientes::class)->avisarVencimientos();
        });
    }
    $this->info("Documentos avisados: {$n}");
})->purpose('Avisa los documentos de expedientes que vencen');
Schedule::command('doc:vencimientos')->dailyAt('07:15')->timezone('America/Lima')->withoutOverlapping();

// EDUN-132 · Recordatorio de las clases en vivo que empiezan en los próximos 15 minutos.
Artisan::command('aul:recordatorios', function () {
    $n = 0;
    foreach (DB::connection('plataforma')->table('aula_clases_vivo')->whereNull('recordado_at')->whereBetween('inicio', [now(), now()->addMinutes(15)])->distinct()->pluck('institucion_id') as $inst) {
        $n += DB::transaction(function () use ($inst) {
            ContextoInstitucion::fijar((int) $inst);

            return app(Comunidad::class)->recordarClases();
        });
    }
    $this->info("Clases recordadas: {$n}");
})->purpose('Recuerda las clases en vivo que empiezan pronto');
Schedule::command('aul:recordatorios')->everyFiveMinutes()->withoutOverlapping();

// S30 · Sincronización con Moodle según la frecuencia de cada colegio (cursos, usuarios y notas).
Artisan::command('mdl:sincronizar', function () {
    $conexiones = DB::connection('plataforma')->table('moodle_conexiones')->where('estado', 'activo')
        ->where(fn ($q) => $q->whereNull('ultima_sincronizacion_at')->orWhereRaw('ultima_sincronizacion_at <= now() - make_interval(mins => frecuencia_minutos)'))->pluck('institucion_id');
    foreach ($conexiones as $inst) {
        DB::transaction(function () use ($inst) {
            ContextoInstitucion::fijar((int) $inst);
            app(ConectorMoodle::class)->sincronizarTodo();
        });
    }
    $this->info('Colegios sincronizados: '.count($conexiones));
})->purpose('Sincroniza los colegios con Moodle según su frecuencia');
Schedule::command('mdl:sincronizar')->everyFifteenMinutes()->withoutOverlapping();

// EDUN-167 · Recorridos en curso sin señal hace más de 3 minutos: alerta a movilidad.
Artisan::command('mov:vigilar', function () {
    $n = 0;
    foreach (DB::connection('plataforma')->table('mov_recorridos')->where('estado', 'en_curso')->distinct()->pluck('institucion_id') as $inst) {
        $n += DB::transaction(function () use ($inst) {
            ContextoInstitucion::fijar((int) $inst);

            return app(SeguimientoMovilidad::class)->vigilarSenal();
        });
    }
    $this->info("Alertas de señal: {$n}");
})->purpose('Alerta los recorridos sin señal');
Schedule::command('mov:vigilar')->everyMinute()->withoutOverlapping();

// EDUN-164 · Documentos de unidades y licencias por vencer; y purga de posiciones de más de 30 días.
Artisan::command('mov:vencimientos', function () {
    foreach (DB::connection('plataforma')->table('instituciones')->whereIn('estado', ['activo', 'implementacion'])->pluck('id') as $inst) {
        DB::transaction(function () use ($inst) {
            ContextoInstitucion::fijar((int) $inst);
            app(SeguimientoMovilidad::class)->avisarVencimientos();
        });
    }
    $purgadas = DB::connection('plataforma')->selectOne('select fn_purgar_posiciones(30) as n')->n ?? 0;
    $this->info("Posiciones purgadas: {$purgadas}");
})->purpose('Avisa documentos de movilidad por vencer y purga posiciones antiguas');
Schedule::command('mov:vencimientos')->dailyAt('06:45')->timezone('America/Lima')->withoutOverlapping();

// EDUN-153 / EDUN-157 · Aviso diario de libros vencidos y devolución automática de los digitales.
Artisan::command('bib:vencidos', function () {
    $n = 0;
    foreach (DB::connection('plataforma')->table('instituciones')->whereIn('estado', ['activo', 'implementacion'])->pluck('id') as $inst) {
        $n += DB::transaction(function () use ($inst) {
            ContextoInstitucion::fijar((int) $inst);

            return app(Biblioteca::class)->avisarVencidos();
        });
    }
    $this->info("Préstamos vencidos avisados: {$n}");
})->purpose('Avisa los préstamos de biblioteca vencidos');
Schedule::command('bib:vencidos')->dailyAt('08:15')->timezone('America/Lima')->withoutOverlapping();

// EDUN-181 · Pedidos de la tienda sin pagar a las 48 horas: se anulan y el stock vuelve.
Artisan::command('tie:vencidos', function () {
    $n = 0;
    foreach (DB::connection('plataforma')->table('tienda_pedidos')->where('estado', 'pendiente')->where('reservado_hasta', '<', now())->distinct()->pluck('institucion_id') as $inst) {
        $n += DB::transaction(function () use ($inst) {
            ContextoInstitucion::fijar((int) $inst);

            return app(Tienda::class)->anularVencidos();
        });
    }
    $this->info("Pedidos anulados: {$n}");
})->purpose('Anula los pedidos de la tienda sin pagar');
Schedule::command('tie:vencidos')->hourly()->withoutOverlapping();

// EDUN-193 · Materiales del laboratorio con stock bajo o por vencer (30 días): aviso diario.
Artisan::command('lab:alertas', function () {
    $n = 0;
    foreach (DB::connection('plataforma')->table('lab_materiales')->distinct()->pluck('institucion_id') as $inst) {
        $n += DB::transaction(function () use ($inst) {
            ContextoInstitucion::fijar((int) $inst);

            return app(Laboratorios::class)->alertas();
        });
    }
    $this->info("Materiales avisados: {$n}");
})->purpose('Avisa materiales de laboratorio con stock bajo o por vencer');
Schedule::command('lab:alertas')->dailyAt('07:45')->timezone('America/Lima')->withoutOverlapping();
