<?php

use App\Http\Controllers\SaludController;
use App\Modulos\ADM\Http\Controllers\AdmisionController;
use App\Modulos\ADM\Http\Controllers\AlumnosController;
use App\Modulos\ADM\Http\Controllers\AniosEscolaresController;
use App\Modulos\ADM\Http\Controllers\HorariosController;
use App\Modulos\ADM\Http\Controllers\InstitucionController;
use App\Modulos\ADM\Http\Controllers\MatriculasController;
use App\Modulos\ADM\Http\Controllers\PersonalController;
use App\Modulos\ADM\Http\Controllers\PlanEstudiosController;
use App\Modulos\AUL\Http\Controllers\AulaController;
use App\Modulos\BIB\Http\Controllers\BibliotecaController;
use App\Modulos\CAL\Http\Controllers\JustificacionesController;
use App\Modulos\CAL\Http\Controllers\NotasController;
use App\Modulos\CAL\Http\Controllers\SeguimientoController;
use App\Modulos\COD\Http\Controllers\ComedorController;
use App\Modulos\COM\Http\Controllers\ComunicacionController;
use App\Modulos\Compartido\Correo\EventosCorreoController;
use App\Modulos\DOC\Http\Controllers\DocumentosController;
use App\Modulos\DOC\Http\Controllers\TramitesController;
use App\Modulos\LAB\Http\Controllers\LaboratoriosController;
use App\Modulos\MDL\Http\Controllers\ConectorMoodleController;
use App\Modulos\MDL\Http\Controllers\MoodleController;
use App\Modulos\MOB\Http\Controllers\AppAulaController;
use App\Modulos\MOB\Http\Controllers\AppFamiliaController;
use App\Modulos\MOB\Http\Controllers\AppOficinaController;
use App\Modulos\MOB\Http\Controllers\VistaAppController;
use App\Modulos\MOV\Http\Controllers\AppPersonalController;
use App\Modulos\MOV\Http\Controllers\ConfiguracionMovilidadController;
use App\Modulos\PAG\Http\Controllers\CobranzaController;
use App\Modulos\PAG\Http\Controllers\ConfiguracionPagosController;
use App\Modulos\PAG\Http\Controllers\FinanzasController;
use App\Modulos\PLA\Http\Controllers\InstitucionesPlataformaController;
use App\Modulos\PLA\Http\Controllers\OperacionController;
use App\Modulos\PLA\Http\Controllers\SoporteController;
use App\Modulos\POR\Http\Controllers\PorteriaFamiliaController;
use App\Modulos\POR\Http\Controllers\SalidasController;
use App\Modulos\SAL\Http\Controllers\FichaSaludController;
use App\Modulos\SEG\Http\Controllers\AccesoController;
use App\Modulos\SEG\Http\Controllers\ArchivosController;
use App\Modulos\SEG\Http\Controllers\AuditoriaController;
use App\Modulos\SEG\Http\Controllers\DispositivosController;
use App\Modulos\SEG\Http\Controllers\DosPasosController;
use App\Modulos\SEG\Http\Controllers\FamiliaController;
use App\Modulos\SEG\Http\Controllers\InvitacionesController;
use App\Modulos\SEG\Http\Controllers\PaseCmsController;
use App\Modulos\SEG\Http\Controllers\SesionController;
use App\Modulos\SEG\Http\Controllers\UsuariosController;
use App\Modulos\SIA\Http\Controllers\SiagieController;
use App\Modulos\SIT\Http\Controllers\BlogSeoCmsController;
use App\Modulos\SIT\Http\Controllers\ChatbotCmsController;
use App\Modulos\SIT\Http\Controllers\EditorCmsController;
use App\Modulos\SIT\Http\Controllers\LandingController;
use App\Modulos\SIT\Http\Controllers\LeadsCmsController;
use App\Modulos\SIT\Http\Controllers\MediosCmsController;
use App\Modulos\SIT\Http\Controllers\PanelCmsController;
use App\Modulos\SIT\Http\Controllers\ReclamacionesCmsController;
use App\Modulos\SIT\Http\Controllers\ReclamacionesController;
use App\Modulos\SIT\Http\Controllers\SesionCmsController;
use App\Modulos\SIT\Http\Controllers\SitioCanalesController;
use App\Modulos\SIT\Http\Controllers\SitioLegalController;
use App\Modulos\SIT\Services\Integraciones;
use App\Modulos\TIE\Http\Controllers\TiendaController;
use Illuminate\Support\Facades\Route;

// Todas las rutas quedan bajo /api/v1 (bootstrap/app.php, apiPrefix).

Route::get('/salud', SaludController::class);

// EDUN-208 · Rebotes y quejas del proveedor de correo (firmado con HMAC).
Route::post('/correo/eventos', EventosCorreoController::class)->middleware('throttle:60,1');

// EDUN-35 · Sesión: ingreso con DNI o correo, elección de colegio, quién soy y salir.
Route::prefix('auth')->group(function () {
    Route::post('/ingresar', [SesionController::class, 'ingresar'])->middleware('throttle:ingreso');
    // Formas fáciles de entrar: recuperar la contraseña y acceso de demostración (servidor de pruebas).
    Route::post('/recuperar', [AccesoController::class, 'recuperar'])->middleware('throttle:5,1');
    Route::post('/restablecer', [AccesoController::class, 'restablecer'])->middleware('throttle:10,1');
    Route::get('/demo', [AccesoController::class, 'opcionesDemo']);
    Route::post('/demo', [AccesoController::class, 'entrarDemo'])->middleware('throttle:20,1');
    // Ingreso único al Panel CMS: el sitio canjea el pase que la consola pidió (un solo uso, 1 min).
    Route::post('/pase-cms/canjear', [PaseCmsController::class, 'canjear'])->middleware('throttle:ingreso');
    Route::middleware('auth:sanctum')->group(function () {
        Route::post('/colegio', [SesionController::class, 'elegirColegio']);
        Route::get('/yo', [SesionController::class, 'yo']);
        Route::post('/salir', [SesionController::class, 'salir']);
        Route::post('/pase-cms', [PaseCmsController::class, 'emitir'])->middleware('throttle:10,1');
        // EDUN-38 · Segundo factor (TOTP + códigos de respaldo).
        Route::middleware('throttle:30,1')->prefix('dos-pasos')->group(function () {
            Route::post('/iniciar', [DosPasosController::class, 'iniciar']);
            Route::post('/activar', [DosPasosController::class, 'activar']);
            Route::post('/verificar', [DosPasosController::class, 'verificar']);
            Route::post('/respaldos', [DosPasosController::class, 'respaldos']);
        });
        // EDUN-195 / EDUN-196 · App móvil: token de push del dispositivo y preferencias por tipo.
        Route::middleware('throttle:30,1')->group(function () {
            Route::post('/dispositivos', [DispositivosController::class, 'registrar']);
            Route::delete('/dispositivos', [DispositivosController::class, 'quitar']);
            Route::get('/notificaciones/preferencias', [DispositivosController::class, 'preferencias']);
            Route::put('/notificaciones/preferencias', [DispositivosController::class, 'guardarPreferencias']);
        });
    });
});

// EDUN-74 · Aviso de la pasarela del colegio (sin sesión: firma HMAC y token de la cuenta en la URL).
Route::post('/pasarela/webhook/{token}', [CobranzaController::class, 'webhook'])->where('token', '[A-Za-z0-9]{20,64}')->middleware('throttle:120,1');

// EDUN-66 · Libro de reclamaciones del colegio (público, sin sesión; el colegio por su subdominio).
Route::get('/colegios/{slug}/libro-reclamaciones', [ComunicacionController::class, 'colegioPublico'])->where('slug', '[a-z0-9-]{2,60}')->middleware('throttle:60,1');
Route::post('/colegios/{slug}/libro-reclamaciones', [ComunicacionController::class, 'reclamoPublico'])->where('slug', '[a-z0-9-]{2,60}')->middleware('throttle:5,1');

// EDUN-36 · Enlace de invitación (sin sesión, un solo uso).
Route::prefix('invitaciones/{token}')->where(['token' => '[A-Za-z0-9]{48}'])->middleware('throttle:ingreso')->group(function () {
    Route::get('/', [InvitacionesController::class, 'mostrar']);
    Route::post('/aceptar', [InvitacionesController::class, 'aceptar']);
});

// Consola de la plataforma (EDUN-24 a EDUN-26): staff de Edunova con segundo factor.
Route::middleware(['auth:sanctum', 'plataforma'])->prefix('plataforma')->group(function () {
    Route::get('/catalogos', [InstitucionesPlataformaController::class, 'catalogos']);
    Route::get('/instituciones', [InstitucionesPlataformaController::class, 'index']);
    Route::get('/instituciones/{institucion}', [InstitucionesPlataformaController::class, 'show'])->whereNumber('institucion');
    // EDUN-29 / EDUN-31 / EDUN-32 · Mesa de ayuda con SLA.
    Route::get('/tickets', [SoporteController::class, 'index']);
    Route::get('/tickets/{ticket}', [SoporteController::class, 'show'])->whereNumber('ticket');
    Route::post('/tickets/{ticket}/mensajes', [SoporteController::class, 'responder'])->whereNumber('ticket');
    Route::patch('/tickets/{ticket}', [SoporteController::class, 'actualizar'])->whereNumber('ticket');
    Route::get('/sla/cumplimiento', [SoporteController::class, 'cumplimiento']);
    // EDUN-30 · Parámetros legales (lectura para el staff; cambios, superadmin).
    Route::get('/parametros-legales', [OperacionController::class, 'parametros']);
    // EDUN-212 · Lista de implementación.
    Route::get('/instituciones/{institucion}/checklist', [OperacionController::class, 'checklist'])->whereNumber('institucion');
    Route::middleware('plataforma:superadmin')->group(function () {
        // EDUN-27 · Cobro mensual de Edunova a los colegios (solo superadmin).
        Route::get('/cobro-mensual', [OperacionController::class, 'cobroMensual']);
        Route::post('/cobro-mensual', [OperacionController::class, 'emitirCobroMensual'])->middleware('throttle:5,1');
        Route::patch('/facturas-saas/{factura}', [OperacionController::class, 'marcarFacturaSaas'])->whereNumber('factura');
        Route::post('/instituciones', [InstitucionesPlataformaController::class, 'store'])->middleware('throttle:20,1');
        Route::put('/instituciones/{institucion}/modulos/{modulo}', [InstitucionesPlataformaController::class, 'modulo'])->whereNumber('institucion')->where('modulo', '[A-Za-z]{2,10}');
        Route::put('/instituciones/{institucion}/aula', [InstitucionesPlataformaController::class, 'aula'])->whereNumber('institucion');
        Route::post('/parametros-legales', [OperacionController::class, 'guardarParametro']);
        Route::patch('/parametros-legales/{parametro}', [OperacionController::class, 'confirmarParametro'])->whereNumber('parametro');
        Route::put('/instituciones/{institucion}/checklist/{paso}', [OperacionController::class, 'marcarPaso'])->whereNumber('institucion')->where('paso', '[a-z_]+');
        // EDUN-28 · Suspensión por falta de pago y reactivación (y activar al terminar la implementación).
        Route::put('/instituciones/{institucion}/estado', [OperacionController::class, 'cambiarEstado'])->whereNumber('institucion');
        Route::post('/instituciones/{institucion}/suspension', [OperacionController::class, 'programarSuspension'])->whereNumber('institucion');
        Route::delete('/instituciones/{institucion}/suspension', [OperacionController::class, 'cancelarSuspension'])->whereNumber('institucion');
        // EDUN-34 · Exportación completa.
        Route::get('/instituciones/{institucion}/exportaciones', [OperacionController::class, 'exportaciones'])->whereNumber('institucion');
        Route::post('/instituciones/{institucion}/exportaciones', [OperacionController::class, 'exportar'])->whereNumber('institucion')->middleware('throttle:5,1');
        Route::get('/instituciones/{institucion}/exportaciones/{exportacion}/enlace', [OperacionController::class, 'descargarExportacion'])->whereNumber(['institucion', 'exportacion']);
        Route::post('/instituciones/{institucion}/promotores/{usuario}/invitacion', [InstitucionesPlataformaController::class, 'reinvitar'])->whereNumber(['institucion', 'usuario'])->middleware('throttle:10,1');
    });
});

// Rutas del colegio: sesión, colegio activo (RLS) y permiso por ruta (EDUN-39).
Route::middleware(['auth:sanctum', 'colegio'])->group(function () {
    Route::get('/alumnos', [AlumnosController::class, 'index'])->middleware('permiso:adm.alumnos.ver');
    // Sin permiso de ruta: la policy deja pasar al personal con adm.alumnos.ver y a la familia por propiedad.
    Route::get('/alumnos/{alumno}', [AlumnosController::class, 'show'])->whereNumber('alumno');

    // Sprint 13 · Estructura académica del año y alumnos (ADM).
    Route::middleware('modulo:ADM')->group(function () {
        // EDUN-45 / EDUN-46 · Plan de estudios, secciones y aulas.
        Route::get('/plan-estudios', [PlanEstudiosController::class, 'show'])->middleware('permiso:adm.plan_estudios.ver');
        Route::get('/secciones', [PlanEstudiosController::class, 'secciones'])->middleware('permiso:adm.plan_estudios.ver|adm.horarios.ver|adm.alumnos.ver');
        Route::middleware('permiso:adm.plan_estudios.editar')->group(function () {
            Route::post('/plan-estudios/grados', [PlanEstudiosController::class, 'generarGrados']);
            Route::put('/plan-estudios/grados/{grado}', [PlanEstudiosController::class, 'guardarGrado'])->whereNumber('grado');
            Route::post('/plan-estudios/copiar', [PlanEstudiosController::class, 'copiar']);
            Route::post('/secciones', [PlanEstudiosController::class, 'guardarSeccion']);
            Route::put('/secciones/{seccion}', [PlanEstudiosController::class, 'guardarSeccion'])->whereNumber('seccion');
            Route::delete('/secciones/{seccion}', [PlanEstudiosController::class, 'eliminarSeccion'])->whereNumber('seccion');
            Route::post('/secciones/copiar', [PlanEstudiosController::class, 'copiarSecciones']);
            Route::post('/ambientes', [PlanEstudiosController::class, 'crearAmbiente']);
        });

        // EDUN-47 · Personal.
        Route::get('/personal', [PersonalController::class, 'index'])->middleware('permiso:adm.personal.ver');
        Route::post('/personal', [PersonalController::class, 'store'])->middleware('permiso:adm.personal.crear');
        Route::put('/personal/{persona}', [PersonalController::class, 'update'])->whereNumber('persona')->middleware('permiso:adm.personal.editar');
        Route::post('/personal/{persona}/invitacion', [PersonalController::class, 'invitar'])->whereNumber('persona')->middleware(['permiso:adm.personal.crear', 'permiso:seg.usuarios.crear', 'throttle:10,1']);

        // EDUN-48 / EDUN-49 · Carga docente y horario.
        Route::get('/cargas', [HorariosController::class, 'cargas'])->middleware('permiso:adm.horarios.ver');
        Route::put('/cargas', [HorariosController::class, 'asignarCarga'])->middleware('permiso:adm.horarios.editar');
        Route::get('/bloques-horarios', [HorariosController::class, 'bloques'])->middleware('permiso:adm.horarios.ver');
        Route::put('/bloques-horarios', [HorariosController::class, 'guardarBloques'])->middleware('permiso:adm.horarios.editar');
        Route::get('/horarios', [HorariosController::class, 'ver'])->middleware('permiso:adm.horarios.ver');
        Route::put('/horarios/celda', [HorariosController::class, 'asignarCelda'])->middleware('permiso:adm.horarios.editar');
        Route::get('/horarios/pdf', [HorariosController::class, 'pdf'])->middleware(['permiso:adm.horarios.ver', 'throttle:20,1']);

        // EDUN-50 / EDUN-51 · Registro de alumnos e importación desde Excel.
        Route::get('/alumnos/{alumno}/ficha', [AlumnosController::class, 'ficha'])->whereNumber('alumno')->middleware('permiso:adm.alumnos.ver');
        Route::post('/alumnos', [AlumnosController::class, 'store'])->middleware('permiso:adm.alumnos.crear');
        Route::put('/alumnos/{alumno}', [AlumnosController::class, 'update'])->whereNumber('alumno')->middleware('permiso:adm.alumnos.editar');
        // EDUN-53 · Admisión por etapas.
        Route::get('/admision', [AdmisionController::class, 'tablero'])->middleware('permiso:adm.admision.ver');
        Route::get('/admision/postulantes/{postulante}/historia', [AdmisionController::class, 'historia'])->whereNumber('postulante')->middleware('permiso:adm.admision.ver');
        Route::post('/admision/postulantes', [AdmisionController::class, 'store'])->middleware('permiso:adm.admision.crear');
        Route::middleware('permiso:adm.admision.editar')->group(function () {
            Route::post('/admision/procesos', [AdmisionController::class, 'proceso']);
            Route::put('/admision/vacantes', [AdmisionController::class, 'vacantes']);
            Route::patch('/admision/postulantes/{postulante}/etapa', [AdmisionController::class, 'etapa'])->whereNumber('postulante');
            Route::post('/admision/postulantes/{postulante}/entrevistas', [AdmisionController::class, 'entrevista'])->whereNumber('postulante');
        });
        Route::post('/admision/postulantes/{postulante}/convertir', [AdmisionController::class, 'convertir'])->whereNumber('postulante')->middleware(['permiso:adm.admision.editar', 'permiso:adm.alumnos.crear']);

        // Sprint 14 · Ficha completa, matrícula, movimientos, carné, consentimientos y familias.
        Route::get('/alumnos/{alumno}/expediente', [MatriculasController::class, 'expediente'])->whereNumber('alumno')->middleware('permiso:adm.alumnos.ver');
        Route::post('/alumnos/{alumno}/apoderados/{apoderado}/invitacion', [MatriculasController::class, 'invitarApoderado'])->whereNumber(['alumno', 'apoderado'])->middleware(['permiso:adm.alumnos.editar', 'throttle:20,1']);
        Route::post('/alumnos/{alumno}/foto', [MatriculasController::class, 'foto'])->whereNumber('alumno')->middleware('permiso:adm.alumnos.editar');
        Route::get('/alumnos/{alumno}/carne', [MatriculasController::class, 'carne'])->whereNumber('alumno')->middleware('permiso:adm.alumnos.ver');
        Route::post('/alumnos/{alumno}/carne', [MatriculasController::class, 'regenerarCarne'])->whereNumber('alumno')->middleware('permiso:adm.alumnos.editar');
        Route::get('/carnes/pdf', [MatriculasController::class, 'carnesPdf'])->middleware(['permiso:adm.alumnos.ver', 'throttle:20,1']);
        Route::get('/carnes/{codigo}', [MatriculasController::class, 'buscarCarne'])->where('codigo', '[A-Za-z0-9]{6,24}')
            ->middleware('permiso:adm.alumnos.ver|cal.asistencia.registrar|por.ingresos.registrar|cod.comedor.gestionar');
        Route::get('/condiciones-economicas', [MatriculasController::class, 'condiciones'])->middleware('permiso:adm.matricula.ver');
        Route::post('/condiciones-economicas', [MatriculasController::class, 'publicarCondiciones'])->middleware('permiso:adm.matricula.editar');
        Route::post('/matriculas', [MatriculasController::class, 'store'])->middleware('permiso:adm.matricula.crear');
        Route::get('/matriculas/{matricula}/constancia', [MatriculasController::class, 'constancia'])->whereNumber('matricula')->middleware(['permiso:adm.matricula.ver', 'throttle:30,1']);
        Route::post('/matriculas/{matricula}/retiro', [MatriculasController::class, 'retiro'])->whereNumber('matricula')->middleware('permiso:adm.matricula.retirar');
        Route::post('/matriculas/{matricula}/cambio-seccion', [MatriculasController::class, 'cambioSeccion'])->whereNumber('matricula')->middleware('permiso:adm.matricula.editar');
        Route::get('/siagie/pendientes', [MatriculasController::class, 'pendientesSiagie'])->middleware('permiso:sia.nomina.importar|sia.plantillas.validar');
        Route::post('/siagie/pendientes/{pendiente}/atendido', [MatriculasController::class, 'atenderPendiente'])->whereNumber('pendiente')->middleware('permiso:sia.nomina.importar|sia.plantillas.validar');
        Route::get('/consentimientos', [MatriculasController::class, 'consentimientos'])->middleware('permiso:seg.consentimientos.ver');
        Route::post('/consentimientos', [MatriculasController::class, 'registrarConsentimiento'])->middleware('permiso:seg.consentimientos.registrar');
        Route::post('/consentimientos/textos', [MatriculasController::class, 'publicarTexto'])->middleware('permiso:seg.consentimientos.registrar');

        Route::middleware(['permiso:adm.alumnos.crear', 'permiso:adm.matricula.crear'])->group(function () {
            Route::get('/alumnos/importar/plantilla', [AlumnosController::class, 'plantilla']);
            Route::post('/alumnos/importar/vista-previa', [AlumnosController::class, 'vistaPrevia'])->middleware('throttle:20,1');
            Route::post('/alumnos/importar/confirmar', [AlumnosController::class, 'confirmarImportacion'])->middleware('throttle:10,1');
        });
    });

    // EDUN-33 · Soporte desde el colegio (director y promotor).
    Route::middleware('permiso:pla.tickets.ver')->prefix('soporte/tickets')->group(function () {
        Route::get('/', [SoporteController::class, 'misTickets']);
        Route::get('/{ticket}', [SoporteController::class, 'miTicket'])->whereNumber('ticket');
        Route::middleware('permiso:pla.tickets.crear')->group(function () {
            Route::post('/', [SoporteController::class, 'crear'])->middleware('throttle:20,1');
            Route::post('/{ticket}/mensajes', [SoporteController::class, 'responderColegio'])->whereNumber('ticket');
            Route::post('/{ticket}/calificacion', [SoporteController::class, 'calificar'])->whereNumber('ticket');
        });
    });

    // Familias y alumnos en la app (propiedad: solo sus hijos o él mismo).
    Route::prefix('me')->group(function () {
        Route::get('/familia', [FamiliaController::class, 'familia']);
        Route::post('/consentimientos', [FamiliaController::class, 'consentir'])->middleware('throttle:30,1');
        Route::get('/carne/{alumno}', [FamiliaController::class, 'carne'])->whereNumber('alumno');
    });

    // S36 · App de la familia: inicio con resumen, foto del hijo, asistencia del mes y horario (propiedad).
    // La app lee la marca de la plataforma y la vista elegida por el colegio (todo miembro del colegio).
    Route::get('/app/vista', [VistaAppController::class, 'app'])->middleware('throttle:120,1');
    Route::get('/app/vista/banner', [VistaAppController::class, 'imagen'])->middleware('throttle:120,1');
    Route::get('/app/familia', [AppFamiliaController::class, 'inicio'])->middleware('throttle:120,1');
    // S37 · App del alumno y del docente (inicio, horario propio y entregas por revisar).
    Route::get('/app/alumno', [AppAulaController::class, 'alumno'])->middleware('throttle:120,1');
    Route::get('/app/docente', [AppAulaController::class, 'docente'])->middleware('throttle:120,1');
    Route::get('/app/oficina', [AppOficinaController::class, 'inicio'])->middleware('throttle:120,1');
    Route::get('/mi/horario', [AppAulaController::class, 'miHorario'])->middleware(['modulo:ADM', 'throttle:60,1']);
    Route::get('/aula/por-revisar', [AppAulaController::class, 'porRevisar'])->middleware(['modulo:AUL', 'permiso:aul.tareas.calificar', 'throttle:120,1']);
    Route::get('/familia/alumnos/{alumno}/foto', [AppFamiliaController::class, 'foto'])->whereNumber('alumno')->middleware('throttle:120,1');
    Route::get('/familia/asistencia', [AppFamiliaController::class, 'asistencia'])->middleware(['modulo:CAL', 'throttle:120,1']);
    Route::get('/familia/notas-periodo', [AppFamiliaController::class, 'notas'])->middleware(['modulo:CAL', 'throttle:120,1']);
    Route::get('/familia/horario', [AppFamiliaController::class, 'horario'])->middleware(['modulo:ADM', 'throttle:60,1']);

    // EDUN-36 · Usuarios del colegio (SEG-02).
    Route::get('/usuarios', [UsuariosController::class, 'index'])->middleware('permiso:seg.usuarios.ver');
    Route::post('/usuarios', [UsuariosController::class, 'store'])->middleware(['permiso:seg.usuarios.crear', 'permiso:seg.roles.asignar', 'throttle:30,1']);
    Route::put('/usuarios/{usuario}/roles', [UsuariosController::class, 'roles'])->whereNumber('usuario')->middleware('permiso:seg.roles.asignar');
    Route::patch('/usuarios/{usuario}/estado', [UsuariosController::class, 'estado'])->whereNumber('usuario')->middleware('permiso:seg.usuarios.desactivar');
    Route::post('/usuarios/{usuario}/invitacion', [UsuariosController::class, 'invitacion'])->whereNumber('usuario')->middleware(['permiso:seg.usuarios.crear', 'throttle:10,1']);

    // EDUN-40 · Auditoría (SEG-03): solo lectura y exportación.
    Route::middleware('permiso:seg.auditoria.ver')->group(function () {
        Route::get('/auditoria', [AuditoriaController::class, 'index']);
        Route::get('/auditoria/opciones', [AuditoriaController::class, 'opciones']);
        Route::get('/auditoria/exportar', [AuditoriaController::class, 'exportar'])->middleware('throttle:20,1');
    });

    // EDUN-42 · Archivos con enlace firmado de 5 minutos.
    Route::post('/archivos', [ArchivosController::class, 'store'])->middleware('throttle:60,1');
    Route::get('/archivos/{archivo}/enlace', [ArchivosController::class, 'enlace'])->whereNumber('archivo');

    // EDUN-43 · Configuración de la institución (ADM-01). El logo lo ve todo el colegio.
    Route::get('/institucion/logo', [InstitucionController::class, 'logo']);
    Route::middleware('modulo:ADM')->group(function () {
        Route::get('/institucion', [InstitucionController::class, 'show'])->middleware('permiso:adm.configuracion.ver');
        Route::middleware('permiso:adm.configuracion.editar')->group(function () {
            Route::put('/institucion', [InstitucionController::class, 'update']);
            Route::put('/institucion/servicios', [InstitucionController::class, 'servicios']);
            Route::post('/institucion/logo', [InstitucionController::class, 'subirLogo'])->middleware('throttle:20,1');
            Route::delete('/institucion/logo', [InstitucionController::class, 'quitarLogo']);
            // Vista de la app: bienvenida, tarjetas del inicio, servicios visibles y banner de anuncios.
            Route::put('/institucion/app', [VistaAppController::class, 'update'])->middleware('throttle:30,1');
            Route::post('/institucion/app/banner', [VistaAppController::class, 'subirImagen'])->middleware('throttle:20,1');
            Route::delete('/institucion/app/banner', [VistaAppController::class, 'quitarImagen']);
        });
        Route::get('/institucion/app', [VistaAppController::class, 'show'])->middleware('permiso:adm.configuracion.ver');

        // EDUN-44 · Año escolar y periodos (ADM-02).
        Route::get('/anios-escolares', [AniosEscolaresController::class, 'index'])->middleware('permiso:adm.configuracion.ver|adm.plan_estudios.ver|adm.horarios.ver|adm.alumnos.ver');
        Route::get('/anios-escolares/{anio}', [AniosEscolaresController::class, 'show'])->whereNumber('anio')->middleware('permiso:adm.configuracion.ver');
        Route::post('/anios-escolares', [AniosEscolaresController::class, 'store'])->middleware('permiso:adm.configuracion.editar');
        Route::put('/anios-escolares/{anio}', [AniosEscolaresController::class, 'update'])->whereNumber('anio')->middleware('permiso:adm.configuracion.editar');
    });

    Route::post('/notificaciones/prueba', [DispositivosController::class, 'probar'])->middleware('throttle:30,1');

    // Sprint 16 · Configuración de pagos (PAG-02/03 y facturación).
    Route::middleware('modulo:PAG')->group(function () {
        // EDUN-69 / EDUN-70 · Conceptos y cronogramas.
        Route::get('/pagos/conceptos', [ConfiguracionPagosController::class, 'conceptos'])->middleware('permiso:pag.conceptos.ver');
        Route::get('/pagos/cronogramas', [ConfiguracionPagosController::class, 'cronogramas'])->middleware('permiso:pag.conceptos.ver');
        Route::middleware('permiso:pag.conceptos.editar')->group(function () {
            Route::post('/pagos/conceptos', [ConfiguracionPagosController::class, 'guardarConcepto']);
            Route::put('/pagos/conceptos/{concepto}', [ConfiguracionPagosController::class, 'guardarConcepto'])->whereNumber('concepto');
            Route::post('/pagos/cronogramas', [ConfiguracionPagosController::class, 'guardarCronograma']);
            Route::put('/pagos/cronogramas/{cronograma}', [ConfiguracionPagosController::class, 'guardarCronograma'])->whereNumber('cronograma');
            Route::delete('/pagos/cronogramas/{cronograma}', [ConfiguracionPagosController::class, 'eliminarCronograma'])->whereNumber('cronograma');
            Route::post('/pagos/cronogramas/copiar', [ConfiguracionPagosController::class, 'copiarCronogramas']);
            Route::post('/pagos/beneficios', [ConfiguracionPagosController::class, 'guardarTipoBeneficio']);
            Route::put('/pagos/beneficios/{beneficio}', [ConfiguracionPagosController::class, 'guardarTipoBeneficio'])->whereNumber('beneficio');
        });

        // EDUN-72 · Descuentos y becas: tesorería propone con sustento, dirección aprueba.
        Route::get('/pagos/beneficios', [ConfiguracionPagosController::class, 'beneficios'])->middleware('permiso:pag.conceptos.ver|pag.beneficios.aprobar');
        Route::post('/pagos/beneficios/asignaciones', [ConfiguracionPagosController::class, 'asignarBeneficio'])->middleware('permiso:pag.conceptos.editar|pag.beneficios.aprobar');
        Route::patch('/pagos/beneficios/asignaciones/{asignacion}', [ConfiguracionPagosController::class, 'resolverBeneficio'])->whereNumber('asignacion')->middleware('permiso:pag.beneficios.aprobar');
        Route::delete('/pagos/beneficios/asignaciones/{asignacion}', [ConfiguracionPagosController::class, 'quitarBeneficio'])->whereNumber('asignacion')->middleware('permiso:pag.beneficios.aprobar');

        // EDUN-81 · Morosidad.
        Route::get('/pagos/morosidad', [CobranzaController::class, 'morosidad'])->middleware('permiso:pag.cobranza.ver');
        Route::get('/pagos/morosidad/{apoderado}', [CobranzaController::class, 'historialCobranza'])->whereNumber('apoderado')->middleware('permiso:pag.cobranza.ver');
        Route::post('/pagos/morosidad/{apoderado}/gestiones', [CobranzaController::class, 'gestionCobranza'])->whereNumber('apoderado')->middleware('permiso:pag.cobranza.gestionar');
        Route::post('/pagos/morosidad/recordatorio', [CobranzaController::class, 'recordatorioMasivo'])->middleware(['permiso:pag.cobranza.gestionar', 'throttle:5,1']);

        // Sprint 22 · Convenios (EDUN-84/85/86/87).
        Route::get('/pagos/convenios', [FinanzasController::class, 'convenios'])->middleware('permiso:pag.convenios.ver');
        Route::get('/pagos/convenios/elegibles/{apoderado}', [FinanzasController::class, 'elegibles'])->whereNumber('apoderado')->middleware('permiso:pag.convenios.crear');
        Route::post('/pagos/convenios/simulacion', [FinanzasController::class, 'simular'])->middleware('permiso:pag.convenios.crear');
        Route::post('/pagos/convenios', [FinanzasController::class, 'crear'])->middleware('permiso:pag.convenios.crear');
        Route::post('/pagos/convenios/{convenio}/firma', [FinanzasController::class, 'firmaPapel'])->whereNumber('convenio')->middleware('permiso:pag.convenios.crear');
        Route::post('/pagos/convenios/{convenio}/aprobacion', [FinanzasController::class, 'aprobar'])->whereNumber('convenio')->middleware('permiso:pag.convenios.aprobar');
        Route::post('/pagos/convenios/{convenio}/anulacion', [FinanzasController::class, 'anular'])->whereNumber('convenio')->middleware('permiso:pag.convenios.anular');
        Route::get('/pagos/convenios/{convenio}/acta', [FinanzasController::class, 'acta'])->whereNumber('convenio')->middleware('permiso:pag.convenios.ver');
        Route::get('/familia/convenios', [FinanzasController::class, 'misConvenios']);
        Route::post('/familia/convenios/{convenio}/firma', [FinanzasController::class, 'firmarApp'])->whereNumber('convenio')->middleware('throttle:10,1');
        Route::post('/familia/convenios/{convenio}/cuotas/{cuota}/pago', [FinanzasController::class, 'pagarCuota'])->whereNumber('convenio')->whereNumber('cuota')->middleware('throttle:20,1');

        // Recaudación bancaria, conciliación en línea y reportes (EDUN-79/80/89/83).
        Route::get('/pagos/recaudacion', [FinanzasController::class, 'recaudacion'])->middleware('permiso:pag.recaudacion.ver');
        Route::post('/pagos/recaudacion/deudas', [FinanzasController::class, 'archivoDeudas'])->middleware(['permiso:pag.recaudacion.procesar', 'throttle:10,1']);
        Route::post('/pagos/recaudacion/pagos', [FinanzasController::class, 'archivoPagos'])->middleware(['permiso:pag.recaudacion.procesar', 'throttle:10,1']);
        Route::get('/pagos/recaudacion/{archivo}', [FinanzasController::class, 'lineas'])->whereNumber('archivo')->middleware('permiso:pag.recaudacion.ver');
        Route::get('/pagos/conciliacion', [FinanzasController::class, 'conciliacion'])->middleware('permiso:pag.pasarela.conciliar|pag.pasarela.ver');
        Route::post('/pagos/conciliacion', [FinanzasController::class, 'conciliar'])->middleware(['permiso:pag.pasarela.conciliar', 'throttle:10,1']);
        Route::post('/pagos/conciliacion/{transaccion}/excedente', [FinanzasController::class, 'resolverExcedente'])->whereNumber('transaccion')->middleware('permiso:pag.pasarela.conciliar');
        Route::get('/pagos/reportes', [FinanzasController::class, 'reportes'])->middleware('permiso:pag.reportes.ver');
        Route::get('/pagos/reportes/excel', [FinanzasController::class, 'reportesExcel'])->middleware(['permiso:pag.reportes.exportar', 'throttle:20,1']);

        // EDUN-82 · Estado de cuenta de la familia.
        Route::get('/familia/estado-cuenta', [CobranzaController::class, 'estadoCuenta']);

        // EDUN-75 / EDUN-76 · Caja.
        Route::get('/pagos/caja', [CobranzaController::class, 'caja'])->middleware('permiso:pag.caja.ver|pag.caja.abrir');
        Route::post('/pagos/cajas', [CobranzaController::class, 'crearCaja'])->middleware('permiso:pag.conceptos.editar');
        Route::post('/pagos/caja/abrir', [CobranzaController::class, 'abrir'])->middleware('permiso:pag.caja.abrir');
        Route::get('/pagos/caja/buscar', [CobranzaController::class, 'buscar'])->middleware('permiso:pag.pagos.registrar');
        Route::post('/pagos/caja/cobros', [CobranzaController::class, 'cobrar'])->middleware(['permiso:pag.pagos.registrar', 'throttle:60,1']);
        Route::post('/pagos/caja/externos/{pago}/anulacion', [CobranzaController::class, 'anularExterno'])->whereNumber('pago')->middleware('permiso:pag.comprobantes.anular');
        Route::post('/pagos/caja/cerrar', [CobranzaController::class, 'cerrar'])->middleware('permiso:pag.caja.cerrar');
        Route::get('/pagos/caja/sesiones/{sesion}/pdf', [CobranzaController::class, 'reporteCaja'])->whereNumber('sesion')->middleware('permiso:pag.caja.ver|pag.caja.cerrar');

        // EDUN-77 / EDUN-78 · Comprobantes electrónicos y notas de crédito.
        Route::get('/pagos/comprobantes', [CobranzaController::class, 'comprobantes'])->middleware('permiso:pag.comprobantes.ver');
        Route::get('/pagos/comprobantes/{comprobante}/{formato}', [CobranzaController::class, 'archivoComprobante'])->whereNumber('comprobante')->whereIn('formato', ['pdf', 'xml'])->middleware('permiso:pag.comprobantes.ver');
        Route::post('/pagos/comprobantes/{comprobante}/reenvio', [CobranzaController::class, 'reenviar'])->whereNumber('comprobante')->middleware('permiso:pag.comprobantes.reenviar');
        Route::post('/pagos/comprobantes/{comprobante}/correo', [CobranzaController::class, 'enviarCorreo'])->whereNumber('comprobante')->middleware(['permiso:pag.comprobantes.reenviar', 'throttle:20,1']);
        Route::post('/pagos/comprobantes/{comprobante}/nota-credito', [CobranzaController::class, 'notaCredito'])->whereNumber('comprobante')->middleware('permiso:pag.comprobantes.anular');
        Route::post('/pagos/comprobantes/{comprobante}/anulacion', [CobranzaController::class, 'anular'])->whereNumber('comprobante')->middleware('permiso:pag.comprobantes.anular');

        // EDUN-88 · Cuenta propia del colegio en la pasarela.
        Route::get('/pagos/pasarela', [CobranzaController::class, 'pasarela'])->middleware('permiso:pag.pasarela.ver');
        Route::post('/pagos/pasarela', [CobranzaController::class, 'guardarPasarela'])->middleware('permiso:pag.pasarela.configurar');
        Route::put('/pagos/pasarela/{cuenta}', [CobranzaController::class, 'guardarPasarela'])->whereNumber('cuenta')->middleware('permiso:pag.pasarela.configurar');
        Route::post('/pagos/pasarela/{cuenta}/prueba', [CobranzaController::class, 'probarPasarela'])->whereNumber('cuenta')->middleware(['permiso:pag.pasarela.configurar', 'throttle:10,1']);

        // EDUN-73 · La familia paga en línea (por propiedad: solo cargos de sus hijos).
        Route::get('/familia/pagos', [CobranzaController::class, 'misPagos']);
        Route::post('/familia/pagos/ordenes', [CobranzaController::class, 'crearOrden'])->middleware('throttle:20,1');
        Route::get('/familia/pagos/ordenes/{orden}', [CobranzaController::class, 'orden'])->where('orden', '[A-Za-z0-9-]{8,60}');
        Route::post('/familia/pagos/ordenes/{orden}/simulacion', [CobranzaController::class, 'simular'])->where('orden', '[A-Za-z0-9-]{8,60}')->middleware('throttle:20,1');
        Route::get('/familia/comprobantes/{comprobante}', [CobranzaController::class, 'miComprobante'])->whereNumber('comprobante');

        // EDUN-90 · Proveedores de facturación electrónica.
        Route::get('/pagos/proveedores-facturacion', [ConfiguracionPagosController::class, 'proveedores'])->middleware('permiso:pag.comprobantes.ver');
        Route::post('/pagos/proveedores-facturacion', [ConfiguracionPagosController::class, 'guardarProveedor'])->middleware('permiso:pag.comprobantes.emitir');
        Route::put('/pagos/proveedores-facturacion/{proveedor}', [ConfiguracionPagosController::class, 'guardarProveedor'])->whereNumber('proveedor')->middleware('permiso:pag.comprobantes.emitir');
    });

    // EDUN-55 · Ratificación de matrícula desde la app (por propiedad).
    Route::middleware('modulo:ADM')->group(function () {
        Route::get('/familia/ratificacion', [FamiliaController::class, 'ratificacion']);
        Route::post('/familia/ratificacion', [FamiliaController::class, 'ratificar'])->middleware('throttle:20,1');
        Route::get('/familia/constancias/{matricula}', [FamiliaController::class, 'constancia'])->whereNumber('matricula')->middleware('throttle:20,1');
    });

    // Sprint 18 · CAL: notas por competencia, actividades, cierre y reapertura.
    Route::middleware('modulo:CAL')->group(function () {
        Route::get('/notas/cargas', [NotasController::class, 'cargas'])->middleware('permiso:cal.notas.ver|cal.notas.registrar');
        Route::get('/notas/cargas/{carga}', [NotasController::class, 'grilla'])->whereNumber('carga')->middleware('permiso:cal.notas.ver|cal.notas.registrar');
        Route::put('/notas/cargas/{carga}/celda', [NotasController::class, 'guardar'])->whereNumber('carga')->middleware(['permiso:cal.notas.registrar', 'throttle:300,1']);
        Route::get('/notas/cargas/{carga}/actividades', [NotasController::class, 'actividades'])->whereNumber('carga')->middleware('permiso:cal.notas.ver|cal.notas.registrar');
        Route::post('/notas/cargas/{carga}/actividades', [NotasController::class, 'crearActividad'])->whereNumber('carga')->middleware('permiso:cal.notas.registrar');
        Route::put('/notas/actividades/{actividad}/notas', [NotasController::class, 'notasActividad'])->whereNumber('actividad')->middleware('permiso:cal.notas.registrar');
        Route::delete('/notas/actividades/{actividad}', [NotasController::class, 'eliminarActividad'])->whereNumber('actividad')->middleware('permiso:cal.notas.registrar');
        Route::get('/notas/periodos/{periodo}/avance', [NotasController::class, 'avance'])->whereNumber('periodo')->middleware('permiso:cal.notas.revisar');
        Route::post('/notas/periodos/{periodo}/recordatorio', [NotasController::class, 'recordar'])->whereNumber('periodo')->middleware(['permiso:cal.notas.revisar', 'throttle:5,1']);
        Route::post('/notas/periodos/{periodo}/cierre', [NotasController::class, 'cerrar'])->whereNumber('periodo')->middleware('permiso:cal.notas.cerrar');
        Route::post('/notas/periodos/{periodo}/reapertura', [NotasController::class, 'reabrir'])->whereNumber('periodo')->middleware('permiso:cal.notas.reabrir');

        // Sprint 19 · Asistencia (EDUN-94/95).
        Route::get('/asistencia/secciones', [SeguimientoController::class, 'secciones'])->middleware('permiso:cal.asistencia.registrar|cal.asistencia.ver');
        Route::get('/asistencia/secciones/{seccion}', [SeguimientoController::class, 'lista'])->whereNumber('seccion')->middleware('permiso:cal.asistencia.registrar|cal.asistencia.ver');
        Route::put('/asistencia/secciones/{seccion}', [SeguimientoController::class, 'guardar'])->whereNumber('seccion')->middleware(['permiso:cal.asistencia.registrar', 'throttle:120,1']);
        Route::post('/asistencia/qr', [SeguimientoController::class, 'qr'])->middleware(['permiso:cal.asistencia.registrar|por.ingresos.registrar', 'throttle:600,1']);
        Route::post('/asistencias/lote', [SeguimientoController::class, 'loteQr'])->middleware(['permiso:cal.asistencia.registrar|por.ingresos.registrar', 'throttle:120,1']);
        // EDUN-96 · Justificación de inasistencias.
        Route::get('/asistencia/justificaciones', [JustificacionesController::class, 'bandeja'])->middleware('permiso:cal.asistencia.justificar');
        Route::post('/asistencia/justificaciones/{justificacion}', [JustificacionesController::class, 'resolver'])->whereNumber('justificacion')->middleware('permiso:cal.asistencia.justificar');
        Route::get('/familia/justificaciones', [JustificacionesController::class, 'misJustificaciones']);
        Route::post('/familia/justificaciones', [JustificacionesController::class, 'solicitar'])->middleware('throttle:20,1');
        Route::get('/justificaciones/{justificacion}/sustento', [JustificacionesController::class, 'sustento'])->whereNumber('justificacion');

        // Conducta, tutoría y alertas (EDUN-101/102/103).
        Route::get('/tutoria/alumnos/{alumno}', [SeguimientoController::class, 'historial'])->whereNumber('alumno')->middleware('permiso:cal.conducta.ver|cal.conducta.registrar');
        Route::post('/tutoria/alumnos/{alumno}/conducta', [SeguimientoController::class, 'conducta'])->whereNumber('alumno')->middleware('permiso:cal.conducta.registrar');
        Route::post('/tutoria/alumnos/{alumno}/entrevistas', [SeguimientoController::class, 'entrevista'])->whereNumber('alumno')->middleware('permiso:cal.conducta.registrar');
        Route::get('/alertas', [SeguimientoController::class, 'alertas'])->middleware('permiso:cal.alertas.ver');
        Route::post('/alertas/evaluacion', [SeguimientoController::class, 'evaluarAlertas'])->middleware(['permiso:cal.alertas.gestionar', 'throttle:10,1']);
        Route::patch('/alertas/{alerta}', [SeguimientoController::class, 'seguirAlerta'])->whereNumber('alerta')->middleware('permiso:cal.alertas.gestionar');

        // Libretas, acta, méritos y recuperación (EDUN-99/104/105).
        Route::get('/libretas', [SeguimientoController::class, 'libretas'])->middleware('permiso:cal.libretas.ver');
        Route::post('/libretas', [SeguimientoController::class, 'generarLibretas'])->middleware(['permiso:cal.libretas.generar', 'throttle:10,1']);
        Route::post('/libretas/publicacion', [SeguimientoController::class, 'publicarLibretas'])->middleware('permiso:cal.libretas.publicar');
        Route::get('/actas/{seccion}', [SeguimientoController::class, 'acta'])->whereNumber('seccion')->middleware('permiso:cal.libretas.ver');
        Route::get('/actas/{seccion}/{formato}', [SeguimientoController::class, 'actaArchivo'])->whereNumber('seccion')->whereIn('formato', ['pdf', 'xlsx'])->middleware(['permiso:cal.libretas.ver', 'throttle:20,1']);
        Route::put('/recuperacion', [SeguimientoController::class, 'recuperacion'])->middleware('permiso:cal.notas.aprobar');

        // La familia ve notas y libretas publicadas, sin bloqueo por deuda (EDUN-100).
        Route::get('/familia/notas', [SeguimientoController::class, 'notasFamilia']);
        Route::get('/familia/libretas/{libreta}', [SeguimientoController::class, 'libretaFamilia'])->whereNumber('libreta');
    });

    // Sprint 20 · Integración SIAGIE por archivos (EDUN-106 a 111).
    Route::middleware('modulo:SIA')->prefix('siagie')->group(function () {
        Route::get('/procesos', [SiagieController::class, 'procesos'])->middleware('permiso:sia.nomina.importar|sia.plantillas.descargar');
        Route::get('/procesos/{proceso}', [SiagieController::class, 'proceso'])->whereNumber('proceso')->middleware('permiso:sia.nomina.importar|sia.plantillas.descargar');
        Route::get('/procesos/{proceso}/{cual}', [SiagieController::class, 'archivo'])->whereNumber('proceso')->whereIn('cual', ['original', 'resultado'])->middleware('permiso:sia.plantillas.descargar|sia.nomina.importar');
        Route::post('/nominas', [SiagieController::class, 'subirNomina'])->middleware(['permiso:sia.nomina.importar', 'throttle:20,1']);
        Route::get('/validacion', [SiagieController::class, 'validar'])->middleware('permiso:sia.plantillas.validar');
        Route::post('/plantillas', [SiagieController::class, 'generar'])->middleware(['permiso:sia.plantillas.generar', 'throttle:30,1']);
        Route::post('/plantillas/lote', [SiagieController::class, 'lote'])->middleware(['permiso:sia.plantillas.generar', 'throttle:5,1']);
        Route::get('/mapeos/{grado}', [SiagieController::class, 'mapeo'])->whereNumber('grado')->middleware('permiso:sia.plantillas.validar');
        Route::put('/mapeos/{grado}', [SiagieController::class, 'guardarMapeo'])->whereNumber('grado')->middleware('permiso:sia.plantillas.validar');
    });

    // Sprint 21 · COM: comunicados, mensajería, agenda, citas, reclamos y bitácora.
    Route::middleware('modulo:COM')->group(function () {
        Route::get('/comunicados', [ComunicacionController::class, 'comunicados'])->middleware('permiso:com.comunicados.ver');
        Route::post('/comunicados', [ComunicacionController::class, 'crearComunicado'])->middleware(['permiso:com.comunicados.enviar', 'throttle:20,1']);
        Route::post('/comunicados/vista-previa', [ComunicacionController::class, 'vistaPrevia'])->middleware('permiso:com.comunicados.crear|com.comunicados.enviar');
        Route::post('/comunicados/{comunicado}/anulacion', [ComunicacionController::class, 'anularComunicado'])->whereNumber('comunicado')->middleware('permiso:com.comunicados.enviar');
        Route::get('/comunicados/{comunicado}/lectura', [ComunicacionController::class, 'lectura'])->whereNumber('comunicado')->middleware('permiso:com.comunicados.ver');
        Route::post('/comunicados/{comunicado}/recordatorio', [ComunicacionController::class, 'recordarComunicado'])->whereNumber('comunicado')->middleware(['permiso:com.comunicados.enviar', 'throttle:5,1']);
        Route::get('/familia/comunicados', [ComunicacionController::class, 'comunicadosFamilia']);
        Route::post('/familia/comunicados/{destinatario}', [ComunicacionController::class, 'marcarComunicado'])->whereNumber('destinatario');

        Route::get('/conversaciones', [ComunicacionController::class, 'conversaciones']);
        Route::post('/conversaciones', [ComunicacionController::class, 'iniciarConversacion'])->middleware('throttle:20,1');
        Route::get('/conversaciones/{conversacion}', [ComunicacionController::class, 'conversacion'])->whereNumber('conversacion');
        Route::post('/conversaciones/{conversacion}/mensajes', [ComunicacionController::class, 'enviarMensaje'])->whereNumber('conversacion')->middleware('throttle:60,1');

        Route::get('/agenda', [ComunicacionController::class, 'eventos']);
        Route::post('/agenda', [ComunicacionController::class, 'guardarEvento'])->middleware('permiso:com.agenda.editar');
        Route::put('/agenda/{evento}', [ComunicacionController::class, 'guardarEvento'])->whereNumber('evento')->middleware('permiso:com.agenda.editar');
        Route::delete('/agenda/{evento}', [ComunicacionController::class, 'eliminarEvento'])->whereNumber('evento')->middleware('permiso:com.agenda.editar');

        Route::get('/citas', [ComunicacionController::class, 'citas']);
        Route::post('/citas', [ComunicacionController::class, 'solicitarCita'])->middleware('throttle:10,1');
        Route::patch('/citas/{cita}', [ComunicacionController::class, 'gestionarCita'])->whereNumber('cita');

        Route::get('/reclamos', [ComunicacionController::class, 'reclamos'])->middleware('permiso:com.reclamaciones.ver');
        Route::post('/reclamos/{reclamo}/respuesta', [ComunicacionController::class, 'responderReclamo'])->whereNumber('reclamo')->middleware('permiso:com.reclamaciones.responder');
        Route::get('/notificaciones/bitacora', [ComunicacionController::class, 'bitacora'])->middleware('permiso:com.comunicados.ver');
    });

    // EDUN-199 · App del personal: movilidad y enfermería.
    Route::middleware('modulo:MOV')->group(function () {
        Route::get('/movilidad/mis-rutas', [AppPersonalController::class, 'rutas'])->middleware('permiso:mov.movilidad.registrar|mov.seguimiento.transmitir');
        Route::post('/movilidad/rutas/{ruta}/recorridos', [AppPersonalController::class, 'iniciar'])->whereNumber('ruta')->middleware('permiso:mov.seguimiento.transmitir');
        Route::post('/movilidad/recorridos/{recorrido}/posiciones', [AppPersonalController::class, 'posiciones'])->whereNumber('recorrido')->middleware(['permiso:mov.seguimiento.transmitir', 'throttle:240,1']);
        Route::post('/movilidad/recorridos/{recorrido}/eventos', [AppPersonalController::class, 'evento'])->whereNumber('recorrido')->middleware('permiso:mov.movilidad.registrar');
        Route::post('/movilidad/recorridos/{recorrido}/fin', [AppPersonalController::class, 'finalizar'])->whereNumber('recorrido')->middleware('permiso:mov.seguimiento.transmitir');
        Route::post('/movilidad/eventos/lote', [AppPersonalController::class, 'eventosLote'])->middleware(['permiso:mov.movilidad.registrar', 'throttle:60,1']);

        // EDUN-161 / EDUN-162 · Configuración en la web: unidades, personal, rutas, paraderos y alumnos.
        Route::get('/movilidad/configuracion', [ConfiguracionMovilidadController::class, 'resumen'])->middleware('permiso:mov.movilidad.ver|mov.movilidad.gestionar');
        Route::get('/movilidad/rutas/{ruta}/alumnos', [ConfiguracionMovilidadController::class, 'alumnos'])->whereNumber('ruta')->middleware('permiso:mov.movilidad.ver|mov.movilidad.gestionar');
        Route::middleware('permiso:mov.movilidad.gestionar')->group(function () {
            Route::post('/movilidad/unidades', [ConfiguracionMovilidadController::class, 'guardarUnidad']);
            Route::put('/movilidad/unidades/{unidad}', [ConfiguracionMovilidadController::class, 'guardarUnidad'])->whereNumber('unidad');
            Route::delete('/movilidad/unidades/{unidad}', [ConfiguracionMovilidadController::class, 'eliminarUnidad'])->whereNumber('unidad');
            Route::post('/movilidad/personal', [ConfiguracionMovilidadController::class, 'guardarPersonal']);
            Route::put('/movilidad/personal/{persona}', [ConfiguracionMovilidadController::class, 'guardarPersonal'])->whereNumber('persona');
            Route::post('/movilidad/rutas', [ConfiguracionMovilidadController::class, 'guardarRuta']);
            Route::put('/movilidad/rutas/{ruta}', [ConfiguracionMovilidadController::class, 'guardarRuta'])->whereNumber('ruta');
            Route::put('/movilidad/rutas/{ruta}/paraderos', [ConfiguracionMovilidadController::class, 'guardarParaderos'])->whereNumber('ruta');
            Route::put('/movilidad/rutas/{ruta}/alumnos', [ConfiguracionMovilidadController::class, 'guardarAlumnos'])->whereNumber('ruta');
            Route::get('/movilidad/alumnos', [ConfiguracionMovilidadController::class, 'buscarAlumnos']);
        });
    });
    // EDUN-214 · Portería: lista del turno (para verificar sin señal) y salidas verificadas.
    Route::middleware('modulo:POR')->group(function () {
        Route::get('/porteria/lista', [SalidasController::class, 'lista'])->middleware(['permiso:por.salidas.verificar', 'throttle:30,1']);
        Route::get('/porteria/alumnos', [SalidasController::class, 'buscar'])->middleware('permiso:por.salidas.verificar');
        Route::get('/porteria/alumnos/{alumno}/pueden-recoger', [SalidasController::class, 'puedenRecoger'])->whereNumber('alumno')->middleware('permiso:por.salidas.verificar');
        Route::post('/porteria/salidas', [SalidasController::class, 'registrar'])->middleware(['permiso:por.salidas.verificar', 'throttle:120,1']);
        Route::post('/porteria/salidas/lote', [SalidasController::class, 'lote'])->middleware(['permiso:por.salidas.verificar', 'throttle:60,1']);
        Route::get('/porteria/salidas', [SalidasController::class, 'delDia'])->middleware('permiso:por.salidas.ver|por.salidas.verificar');
        // EDUN-189 · Salidas anticipadas: la familia las pide, secretaría o dirección las autoriza.
        Route::get('/porteria/anticipadas', [PorteriaFamiliaController::class, 'anticipadas'])->middleware('permiso:por.salidas.autorizar|por.salidas.ver');
        Route::post('/porteria/anticipadas', [PorteriaFamiliaController::class, 'registrarAnticipada'])->middleware('permiso:por.salidas.autorizar');
        Route::post('/porteria/anticipadas/{salida}/decision', [PorteriaFamiliaController::class, 'resolver'])->whereNumber('salida')->middleware('permiso:por.salidas.autorizar');
        Route::post('/porteria/anticipadas/{salida}/anulacion', [PorteriaFamiliaController::class, 'anular'])->whereNumber('salida')->middleware('permiso:por.salidas.autorizar');
        // EDUN-190 · Visitas.
        Route::get('/porteria/visitas', [PorteriaFamiliaController::class, 'visitas'])->middleware('permiso:por.visitas.ver|por.visitas.registrar');
        Route::post('/porteria/visitas', [PorteriaFamiliaController::class, 'registrarVisita'])->middleware(['permiso:por.visitas.registrar', 'throttle:60,1']);
        Route::post('/porteria/visitas/{visita}/salida', [PorteriaFamiliaController::class, 'salidaVisita'])->whereNumber('visita')->middleware('permiso:por.visitas.registrar');
        // EDUN-187 / EDUN-189 · La familia: autorizados a recoger y salidas anticipadas.
        Route::get('/familia/autorizados', [PorteriaFamiliaController::class, 'autorizados']);
        Route::post('/familia/autorizados', [PorteriaFamiliaController::class, 'guardarAutorizado'])->middleware('throttle:30,1');
        Route::put('/familia/autorizados/{autorizado}', [PorteriaFamiliaController::class, 'guardarAutorizado'])->whereNumber('autorizado')->middleware('throttle:30,1');
        Route::get('/familia/salidas', [PorteriaFamiliaController::class, 'salidasFamilia']);
        Route::post('/familia/salidas', [PorteriaFamiliaController::class, 'solicitar'])->middleware('throttle:20,1');
        Route::post('/familia/salidas/{salida}/anulacion', [PorteriaFamiliaController::class, 'anularFamilia'])->whereNumber('salida')->middleware('throttle:20,1');
    });
    // EDUN-176 · Enfermería: quién puede retirar a un alumno derivado (sin depender del módulo de portería).
    Route::get('/salud/alumnos/{alumno}/pueden-recoger', [SalidasController::class, 'puedenRecoger'])->whereNumber('alumno')->middleware('permiso:sal.salud.registrar');
    Route::get('/salud/alumnos', [AppPersonalController::class, 'buscarAlumno'])->middleware('permiso:sal.salud.registrar');
    Route::post('/salud/atenciones', [AppPersonalController::class, 'atender'])->middleware(['permiso:sal.salud.registrar', 'throttle:60,1']);
    Route::post('/salud/atenciones/lote', [AppPersonalController::class, 'atencionesLote'])->middleware(['permiso:sal.salud.registrar', 'throttle:30,1']);

    // EDUN-122 / EDUN-178 · La familia firma autorizaciones (del colegio o de campañas de salud).
    Route::get('/familia/autorizaciones', [DocumentosController::class, 'autorizacionesFamilia']);
    Route::post('/familia/autorizaciones/{autorizacion}/firma', [DocumentosController::class, 'firmar'])->whereNumber('autorizacion')->middleware('throttle:30,1');

    // S31 · Ficha de salud y campañas (EDUN-177, 178).
    Route::middleware('modulo:SAL')->group(function () {
        Route::get('/salud/fichas', [FichaSaludController::class, 'fichas'])->middleware('permiso:sal.salud.ver');
        Route::get('/salud/fichas/{alumno}', [FichaSaludController::class, 'ficha'])->whereNumber('alumno')->middleware('permiso:sal.salud.ver');
        Route::put('/salud/fichas/{alumno}', [FichaSaludController::class, 'guardarFicha'])->whereNumber('alumno')->middleware('permiso:sal.salud.registrar');
        Route::get('/salud/atenciones', [FichaSaludController::class, 'atenciones'])->middleware('permiso:sal.salud.ver');
        Route::get('/salud/campanas', [FichaSaludController::class, 'campanas'])->middleware('permiso:sal.salud.ver');
        Route::post('/salud/campanas', [FichaSaludController::class, 'crearCampana'])->middleware(['permiso:sal.salud.registrar', 'throttle:20,1']);
        Route::get('/salud/campanas/{campana}/autorizados', [FichaSaludController::class, 'autorizados'])->whereNumber('campana')->middleware('permiso:sal.salud.ver');
        Route::get('/familia/salud/{alumno}', [FichaSaludController::class, 'fichaFamilia'])->whereNumber('alumno');
        Route::put('/familia/salud/{alumno}', [FichaSaludController::class, 'guardarFichaFamilia'])->whereNumber('alumno')->middleware('throttle:20,1');
    });
    // S31 · Seguimiento de la movilidad: la familia (EDUN-166) y el monitor (EDUN-167).
    Route::middleware('modulo:MOV')->group(function () {
        Route::get('/familia/movilidad', [FichaSaludController::class, 'movilidadFamilia'])->middleware('throttle:120,1');
        Route::get('/movilidad/monitor', [FichaSaludController::class, 'monitor'])->middleware('permiso:mov.seguimiento.ver|mov.movilidad.ver');
    });

    // S32 · Comedor (EDUN-168 a 175).
    Route::middleware('modulo:COD')->prefix('comedor')->group(function () {
        Route::get('/menus', [ComedorController::class, 'semana'])->middleware('permiso:cod.comedor.ver|cod.nutricion.ver');
        Route::put('/menus', [ComedorController::class, 'guardarMenu'])->middleware('permiso:cod.comedor.gestionar');
        Route::post('/menus/{menu}/estado', [ComedorController::class, 'moverMenu'])->whereNumber('menu')->middleware('permiso:cod.comedor.gestionar|cod.nutricion.aprobar');
        Route::get('/planes', [ComedorController::class, 'planes'])->middleware('permiso:cod.comedor.ver');
        Route::post('/planes', [ComedorController::class, 'guardarPlan'])->middleware('permiso:cod.comedor.gestionar');
        Route::put('/planes/{plan}', [ComedorController::class, 'guardarPlan'])->whereNumber('plan')->middleware('permiso:cod.comedor.gestionar');
        Route::get('/inscripciones', [ComedorController::class, 'inscripciones'])->middleware('permiso:cod.comedor.ver');
        Route::post('/inscripciones', [ComedorController::class, 'inscribir'])->middleware('permiso:cod.comedor.gestionar');
        Route::post('/inscripciones/{inscripcion}/fin', [ComedorController::class, 'terminar'])->whereNumber('inscripcion')->middleware('permiso:cod.comedor.gestionar');
        Route::get('/lista', [ComedorController::class, 'lista'])->middleware('permiso:cod.comedor.gestionar');
        Route::post('/servidos', [ComedorController::class, 'servir'])->middleware(['permiso:cod.comedor.gestionar', 'throttle:240,1']);
        Route::get('/restricciones', [ComedorController::class, 'restricciones'])->middleware('permiso:sal.restricciones.ver');
        Route::post('/restricciones', [ComedorController::class, 'registrarRestriccion'])->middleware('permiso:sal.restricciones.registrar');
        Route::delete('/restricciones/{restriccion}', [ComedorController::class, 'retirarRestriccion'])->whereNumber('restriccion')->middleware('permiso:sal.restricciones.registrar');
        Route::post('/mediciones', [ComedorController::class, 'medir'])->middleware('permiso:cod.nutricion.aprobar');
        Route::get('/indicadores', [ComedorController::class, 'indicadores'])->middleware('permiso:cod.nutricion.ver');
        Route::post('/orientacion/{alumno}', [ComedorController::class, 'orientar'])->whereNumber('alumno')->middleware(['permiso:cod.nutricion.aprobar', 'throttle:30,1']);
    });
    Route::get('/familia/comedor', [ComedorController::class, 'familia'])->middleware('modulo:COD');

    // S33 · Biblioteca (EDUN-151 a 160). El catálogo lo ven también alumnos y familias.
    Route::middleware('modulo:BIB')->prefix('biblioteca')->group(function () {
        Route::get('/catalogo', [BibliotecaController::class, 'catalogo']);
        Route::get('/libros/{libro}', [BibliotecaController::class, 'ficha'])->whereNumber('libro');
        Route::post('/libros', [BibliotecaController::class, 'guardarLibro'])->middleware('permiso:bib.biblioteca.gestionar');
        Route::post('/libros/{libro}', [BibliotecaController::class, 'guardarLibro'])->whereNumber('libro')->middleware('permiso:bib.biblioteca.gestionar');
        Route::post('/libros/{libro}/ejemplares', [BibliotecaController::class, 'ejemplares'])->whereNumber('libro')->middleware('permiso:bib.biblioteca.gestionar');
        Route::get('/isbn/{isbn}', [BibliotecaController::class, 'isbn'])->where('isbn', '[0-9Xx-]{10,17}')->middleware(['permiso:bib.biblioteca.gestionar', 'throttle:30,1']);
        Route::post('/importacion', [BibliotecaController::class, 'importar'])->middleware(['permiso:bib.biblioteca.gestionar', 'throttle:10,1']);
        Route::match(['get', 'put'], '/reglas', [BibliotecaController::class, 'reglas'])->middleware('permiso:bib.biblioteca.gestionar');
        Route::post('/prestamos', [BibliotecaController::class, 'prestar'])->middleware(['permiso:bib.biblioteca.gestionar', 'throttle:240,1']);
        Route::post('/devoluciones', [BibliotecaController::class, 'devolver'])->middleware(['permiso:bib.biblioteca.gestionar', 'throttle:240,1']);
        Route::post('/prestamos/{prestamo}/renovacion', [BibliotecaController::class, 'renovar'])->whereNumber('prestamo')->middleware('permiso:bib.biblioteca.gestionar');
        Route::get('/prestamos', [BibliotecaController::class, 'prestamos'])->middleware('permiso:bib.biblioteca.ver');
        Route::get('/plan-lector', [BibliotecaController::class, 'plan'])->middleware('permiso:bib.plan_lector.ver');
        Route::post('/plan-lector', [BibliotecaController::class, 'agregarPlan'])->middleware('permiso:bib.plan_lector.editar');
        Route::get('/plan-lector/{plan}/avance', [BibliotecaController::class, 'avance'])->whereNumber('plan')->middleware('permiso:bib.plan_lector.ver');
        Route::put('/plan-lector/{plan}/avance/{alumno}', [BibliotecaController::class, 'marcarAvance'])->whereNumber('plan')->whereNumber('alumno')->middleware('permiso:bib.plan_lector.registrar');
        Route::post('/plan-lector/{plan}/recordatorio', [BibliotecaController::class, 'recordarPlan'])->whereNumber('plan')->middleware(['permiso:bib.plan_lector.editar', 'throttle:10,1']);
        Route::post('/inventario', [BibliotecaController::class, 'inventario'])->middleware('permiso:bib.biblioteca.gestionar');
        Route::patch('/ejemplares/{ejemplar}', [BibliotecaController::class, 'actualizarEjemplar'])->whereNumber('ejemplar')->middleware('permiso:bib.biblioteca.gestionar');
        Route::post('/etiquetas', [BibliotecaController::class, 'etiquetas'])->middleware(['permiso:bib.biblioteca.gestionar', 'throttle:20,1']);
        Route::get('/estadisticas', [BibliotecaController::class, 'estadisticas'])->middleware('permiso:bib.biblioteca.ver');
        Route::get('/mia', [BibliotecaController::class, 'familia']);
        Route::post('/reservas', [BibliotecaController::class, 'reservar'])->middleware('throttle:20,1');
        Route::post('/reservas/{reserva}/cancelacion', [BibliotecaController::class, 'cancelarReserva'])->whereNumber('reserva');
        Route::post('/digitales/{libro}/lectura', [BibliotecaController::class, 'leer'])->whereNumber('libro')->middleware('throttle:30,1');
        Route::post('/digitales/{libro}/devolucion', [BibliotecaController::class, 'devolverDigital'])->whereNumber('libro');
    });

    // S34 · Tienda escolar (EDUN-179 a 185). Comprar es siempre voluntario.
    Route::middleware('modulo:TIE')->prefix('tienda')->group(function () {
        Route::get('/productos', [TiendaController::class, 'productos'])->middleware('permiso:tie.productos.ver|tie.ventas.vender');
        Route::post('/productos', [TiendaController::class, 'guardarProducto'])->middleware('permiso:tie.productos.editar');
        Route::put('/productos/{producto}', [TiendaController::class, 'guardarProducto'])->whereNumber('producto')->middleware('permiso:tie.productos.editar');
        Route::post('/productos/{producto}/movimientos', [TiendaController::class, 'movimiento'])->whereNumber('producto')->middleware('permiso:tie.inventario.ajustar');
        Route::get('/productos/{producto}/kardex', [TiendaController::class, 'kardex'])->whereNumber('producto')->middleware('permiso:tie.inventario.ver');
        Route::get('/listas', [TiendaController::class, 'listas'])->middleware('permiso:tie.productos.ver');
        Route::put('/listas', [TiendaController::class, 'guardarLista'])->middleware('permiso:tie.productos.editar');
        Route::post('/listas/{lista}/publicacion', [TiendaController::class, 'publicarLista'])->whereNumber('lista')->middleware('permiso:tie.productos.editar');
        Route::get('/pedidos', [TiendaController::class, 'pedidos'])->middleware('permiso:tie.ventas.ver');
        Route::post('/pedidos/{pedido}/estado', [TiendaController::class, 'mover'])->whereNumber('pedido')->middleware('permiso:tie.ventas.entregar|tie.ventas.anular');
        Route::post('/ventas', [TiendaController::class, 'vender'])->middleware(['permiso:tie.ventas.vender', 'throttle:120,1']);
        Route::get('/reportes', [TiendaController::class, 'reportes'])->middleware('permiso:tie.ventas.ver');
        Route::get('/familia', [TiendaController::class, 'catalogoFamilia']);
        Route::post('/familia/pedidos', [TiendaController::class, 'pedir'])->middleware('throttle:20,1');
        Route::post('/familia/pedidos/{pedido}/pago', [TiendaController::class, 'pagar'])->whereNumber('pedido')->middleware('throttle:20,1');
    });

    // S35 · Laboratorios y talleres (EDUN-191 a 194).
    Route::middleware('modulo:LAB')->prefix('laboratorio')->group(function () {
        Route::get('/espacios', [LaboratoriosController::class, 'espacios'])->middleware('permiso:lab.reservas.ver');
        Route::post('/espacios', [LaboratoriosController::class, 'guardarEspacio'])->middleware('permiso:lab.reservas.gestionar');
        Route::put('/espacios/{espacio}', [LaboratoriosController::class, 'guardarEspacio'])->whereNumber('espacio')->middleware('permiso:lab.reservas.gestionar');
        Route::get('/reservas', [LaboratoriosController::class, 'reservas'])->middleware('permiso:lab.reservas.ver');
        Route::post('/reservas', [LaboratoriosController::class, 'reservar'])->middleware(['permiso:lab.reservas.reservar', 'throttle:30,1']);
        Route::post('/reservas/{reserva}/estado', [LaboratoriosController::class, 'moverReserva'])->whereNumber('reserva')->middleware('permiso:lab.reservas.reservar|lab.reservas.gestionar');
        Route::get('/equipos', [LaboratoriosController::class, 'equipos'])->middleware('permiso:lab.equipos.ver');
        Route::post('/equipos', [LaboratoriosController::class, 'guardarEquipo'])->middleware('permiso:lab.equipos.gestionar');
        Route::put('/equipos/{equipo}', [LaboratoriosController::class, 'guardarEquipo'])->whereNumber('equipo')->middleware('permiso:lab.equipos.gestionar');
        Route::post('/prestamos', [LaboratoriosController::class, 'prestar'])->middleware('permiso:lab.equipos.prestar');
        Route::post('/devoluciones', [LaboratoriosController::class, 'devolver'])->middleware('permiso:lab.equipos.prestar');
        Route::get('/materiales', [LaboratoriosController::class, 'materiales'])->middleware('permiso:lab.equipos.ver');
        Route::post('/materiales', [LaboratoriosController::class, 'guardarMaterial'])->middleware('permiso:lab.equipos.gestionar');
        Route::post('/materiales/{material}', [LaboratoriosController::class, 'guardarMaterial'])->whereNumber('material')->middleware('permiso:lab.equipos.gestionar');
        Route::post('/materiales/{material}/entrega', [LaboratoriosController::class, 'entregarMaterial'])->whereNumber('material')->middleware('permiso:lab.equipos.prestar');
        Route::get('/materiales/{material}/hoja', [LaboratoriosController::class, 'hoja'])->whereNumber('material')->middleware('permiso:lab.equipos.ver|lab.reservas.reservar');
        Route::get('/incidencias', [LaboratoriosController::class, 'incidencias'])->middleware('permiso:lab.reservas.ver');
        Route::post('/incidencias', [LaboratoriosController::class, 'reportar'])->middleware(['permiso:lab.reservas.reservar', 'throttle:20,1']);
        Route::post('/incidencias/{incidencia}/estado', [LaboratoriosController::class, 'atender'])->whereNumber('incidencia')->middleware('permiso:lab.equipos.gestionar');
    });

    // S25 · Trámites en línea (EDUN-113 a 118): catálogo, plantillas, bandeja, firma y la familia.
    Route::middleware('modulo:DOC')->group(function () {
        Route::get('/tramites/catalogo', [TramitesController::class, 'catalogo'])->middleware('permiso:doc.tramites.ver|doc.plantillas.editar');
        Route::post('/tramites/catalogo', [TramitesController::class, 'guardarTipo'])->middleware('permiso:doc.plantillas.editar');
        Route::put('/tramites/catalogo/{tipo}', [TramitesController::class, 'guardarTipo'])->whereNumber('tipo')->middleware('permiso:doc.plantillas.editar');
        Route::get('/documentos/plantillas', [TramitesController::class, 'plantillas'])->middleware('permiso:doc.plantillas.ver|doc.plantillas.editar');
        Route::post('/documentos/plantillas', [TramitesController::class, 'guardarPlantilla'])->middleware('permiso:doc.plantillas.editar');
        Route::put('/documentos/plantillas/{plantilla}', [TramitesController::class, 'guardarPlantilla'])->whereNumber('plantilla')->middleware('permiso:doc.plantillas.editar');
        Route::get('/documentos/plantillas/{plantilla}', [TramitesController::class, 'versionPlantilla'])->whereNumber('plantilla')->middleware('permiso:doc.plantillas.ver|doc.plantillas.editar');
        Route::post('/documentos/plantillas/{plantilla}/restaurar', [TramitesController::class, 'restaurarPlantilla'])->whereNumber('plantilla')->middleware('permiso:doc.plantillas.editar');
        Route::delete('/documentos/plantillas/{plantilla}', [TramitesController::class, 'quitarPlantilla'])->whereNumber('plantilla')->middleware('permiso:doc.plantillas.editar');
        Route::get('/documentos/plantillas/{plantilla}/vista-previa', [TramitesController::class, 'vistaPrevia'])->whereNumber('plantilla')->middleware(['permiso:doc.plantillas.ver|doc.plantillas.editar', 'throttle:30,1']);
        Route::match(['get', 'post'], '/documentos/mi-firma', [TramitesController::class, 'miFirma'])->middleware('permiso:doc.tramites.firmar');
        Route::post('/documentos/emitidos/{documento}/anulacion', [TramitesController::class, 'anularDocumento'])->whereNumber('documento')->middleware('permiso:doc.tramites.firmar');

        Route::get('/tramites', [TramitesController::class, 'bandeja'])->middleware('permiso:doc.tramites.ver');
        Route::post('/tramites/firmar', [TramitesController::class, 'firmar'])->middleware(['permiso:doc.tramites.firmar', 'throttle:20,1']);
        Route::get('/tramites/{tramite}', [TramitesController::class, 'detalle'])->whereNumber('tramite')->middleware('permiso:doc.tramites.ver');
        Route::post('/tramites/{tramite}/estado', [TramitesController::class, 'mover'])->whereNumber('tramite')->middleware('permiso:doc.tramites.atender');
        Route::post('/tramites/{tramite}/entrega', [TramitesController::class, 'entregar'])->whereNumber('tramite')->middleware(['permiso:doc.tramites.firmar', 'throttle:20,1']);
        Route::get('/tramites/{tramite}/adjuntos/{adjunto}', [TramitesController::class, 'adjunto'])->whereNumber('tramite')->whereNumber('adjunto')->middleware('permiso:doc.tramites.ver');
        Route::get('/tramites/{tramite}/documento', [TramitesController::class, 'documento'])->whereNumber('tramite')->middleware('permiso:doc.tramites.ver');

        Route::get('/familia/tramites/tipos', [TramitesController::class, 'tiposFamilia']);
        Route::get('/familia/tramites', [TramitesController::class, 'misTramites']);
        Route::post('/familia/tramites', [TramitesController::class, 'solicitar'])->middleware('throttle:20,1');
        Route::post('/familia/tramites/{tramite}/respuesta', [TramitesController::class, 'responder'])->whereNumber('tramite')->middleware('throttle:20,1');
        Route::get('/familia/tramites/{tramite}/documento', [TramitesController::class, 'documentoFamilia'])->whereNumber('tramite');

        // S26 · Expedientes del alumno y del personal (EDUN-119, 120).
        Route::get('/expedientes/vencimientos', [DocumentosController::class, 'porVencer'])->middleware('permiso:doc.expedientes.ver');
        Route::get('/expedientes/{tipo}/{titular}', [DocumentosController::class, 'expediente'])->whereIn('tipo', ['alumno', 'personal'])->whereNumber('titular')->middleware('permiso:doc.expedientes.ver');
        Route::post('/expedientes/{tipo}/{titular}', [DocumentosController::class, 'subir'])->whereIn('tipo', ['alumno', 'personal'])->whereNumber('titular')->middleware(['permiso:doc.expedientes.editar', 'throttle:60,1']);
        Route::patch('/expedientes/documentos/{documento}', [DocumentosController::class, 'actualizarDocumento'])->whereNumber('documento')->middleware('permiso:doc.expedientes.editar');
        Route::delete('/expedientes/documentos/{documento}', [DocumentosController::class, 'quitarDocumento'])->whereNumber('documento')->middleware('permiso:doc.expedientes.editar');
        Route::get('/expedientes/documentos/{documento}/archivo', [DocumentosController::class, 'archivoDocumento'])->whereNumber('documento')->middleware('permiso:doc.expedientes.ver');
        // EDUN-121 · Documentos institucionales con confirmación de lectura.
        Route::get('/documentos/institucionales', [DocumentosController::class, 'institucionales'])->middleware('permiso:doc.institucionales.ver|doc.institucionales.publicar');
        Route::post('/documentos/institucionales', [DocumentosController::class, 'publicar'])->middleware(['permiso:doc.institucionales.publicar', 'throttle:20,1']);
        Route::get('/documentos/institucionales/{documento}/lecturas', [DocumentosController::class, 'lecturas'])->whereNumber('documento')->middleware('permiso:doc.institucionales.ver|doc.institucionales.publicar');
        Route::post('/documentos/institucionales/{documento}/recordatorio', [DocumentosController::class, 'recordarLectura'])->whereNumber('documento')->middleware(['permiso:doc.institucionales.publicar', 'throttle:10,1']);
        Route::get('/documentos/institucionales/{documento}/archivo', [DocumentosController::class, 'archivoInstitucional'])->whereNumber('documento')->middleware('permiso:doc.institucionales.ver|doc.institucionales.publicar');
        Route::get('/familia/documentos', [DocumentosController::class, 'institucionalesFamilia']);
        Route::post('/familia/documentos/{documento}/lectura', [DocumentosController::class, 'leer'])->whereNumber('documento');
        Route::get('/familia/documentos/{documento}/archivo', [DocumentosController::class, 'archivoFamilia'])->whereNumber('documento');
        // EDUN-122 · Autorizaciones firmadas por los padres.
        Route::get('/autorizaciones', [DocumentosController::class, 'autorizaciones'])->middleware('permiso:doc.autorizaciones.ver');
        Route::get('/autorizaciones/secciones', [DocumentosController::class, 'secciones'])->middleware('permiso:doc.autorizaciones.crear');
        Route::post('/autorizaciones', [DocumentosController::class, 'crearAutorizacion'])->middleware(['permiso:doc.autorizaciones.crear', 'throttle:20,1']);
        Route::get('/autorizaciones/{autorizacion}', [DocumentosController::class, 'seguimiento'])->whereNumber('autorizacion')->middleware('permiso:doc.autorizaciones.ver');
        Route::post('/autorizaciones/{autorizacion}/recordatorio', [DocumentosController::class, 'recordarAutorizacion'])->whereNumber('autorizacion')->middleware(['permiso:doc.autorizaciones.crear', 'throttle:10,1']);
        Route::delete('/autorizaciones/{autorizacion}/firmas/{alumno}', [DocumentosController::class, 'anularFirma'])->whereNumber('autorizacion')->whereNumber('alumno')->middleware('permiso:doc.autorizaciones.crear');
    });

    // S27–S29 · Aula virtual a medida (EDUN-123 a 142). El acceso a cada curso lo resuelve Aula::rol().
    Route::middleware('modulo:AUL')->prefix('aula')->group(function () {
        Route::get('/cursos', [AulaController::class, 'cursos']);
        Route::get('/familia/tareas', [AulaController::class, 'tareasHijos']);
        Route::prefix('/cursos/{curso}')->whereNumber('curso')->group(function () {
            Route::get('/', [AulaController::class, 'curso']);
            Route::patch('/', [AulaController::class, 'configurar']);
            Route::post('/unidades', [AulaController::class, 'guardarUnidad']);
            Route::put('/unidades/{unidad}', [AulaController::class, 'guardarUnidad'])->whereNumber('unidad');
            Route::delete('/unidades/{unidad}', [AulaController::class, 'quitarUnidad'])->whereNumber('unidad');
            Route::post('/unidades/{unidad}/recursos', [AulaController::class, 'guardarRecurso'])->whereNumber('unidad')->middleware('throttle:60,1');
            Route::post('/unidades/{unidad}/recursos/{recurso}', [AulaController::class, 'guardarRecurso'])->whereNumber('unidad')->whereNumber('recurso')->middleware('throttle:60,1');
            Route::post('/unidades/{unidad}/encuesta', [AulaController::class, 'encuesta'])->whereNumber('unidad')->middleware('throttle:20,1');
            Route::delete('/recursos/{recurso}', [AulaController::class, 'quitarRecurso'])->whereNumber('recurso');
            Route::get('/recursos/{recurso}/archivo', [AulaController::class, 'archivoRecurso'])->whereNumber('recurso');
            Route::post('/recursos/{recurso}/avance', [AulaController::class, 'avanzar'])->whereNumber('recurso')->middleware('throttle:240,1');
            Route::post('/avisos', [AulaController::class, 'aviso'])->middleware('throttle:30,1');
            Route::delete('/avisos/{aviso}', [AulaController::class, 'quitarAviso'])->whereNumber('aviso');

            Route::post('/tareas', [AulaController::class, 'guardarTarea'])->middleware('throttle:60,1');
            Route::post('/tareas/{tarea}', [AulaController::class, 'guardarTarea'])->whereNumber('tarea')->middleware('throttle:60,1');
            Route::post('/tareas/{tarea}/publicacion', [AulaController::class, 'publicarTarea'])->whereNumber('tarea');
            Route::delete('/tareas/{tarea}', [AulaController::class, 'quitarTarea'])->whereNumber('tarea');
            Route::get('/tareas/{tarea}/archivo', [AulaController::class, 'archivoTarea'])->whereNumber('tarea');
            Route::post('/tareas/{tarea}/entrega', [AulaController::class, 'entregar'])->whereNumber('tarea')->middleware('throttle:30,1');
            Route::get('/tareas/{tarea}/entregas', [AulaController::class, 'entregas'])->whereNumber('tarea');
            Route::post('/tareas/{tarea}/entregas/{alumno}/revision', [AulaController::class, 'revisar'])->whereNumber('tarea')->whereNumber('alumno');
            Route::get('/tareas/{tarea}/entregas/{alumno}/archivo', [AulaController::class, 'archivoEntrega'])->whereNumber('tarea')->whereNumber('alumno');

            Route::get('/bancos', [AulaController::class, 'bancos']);
            Route::post('/bancos', [AulaController::class, 'crearBanco']);
            Route::get('/bancos/{banco}/preguntas', [AulaController::class, 'preguntas'])->whereNumber('banco');
            Route::post('/bancos/{banco}/preguntas', [AulaController::class, 'guardarPregunta'])->whereNumber('banco');
            Route::put('/bancos/{banco}/preguntas/{pregunta}', [AulaController::class, 'guardarPregunta'])->whereNumber('banco')->whereNumber('pregunta');
            Route::post('/bancos/{banco}/preguntas/{pregunta}/revision', [AulaController::class, 'revisarPregunta'])->whereNumber('banco')->whereNumber('pregunta');
            Route::post('/bancos/{banco}/ia', [AulaController::class, 'generarIa'])->whereNumber('banco')->middleware('throttle:10,1');

            Route::post('/cuestionarios', [AulaController::class, 'guardarCuestionario']);
            Route::put('/cuestionarios/{cuestionario}', [AulaController::class, 'guardarCuestionario'])->whereNumber('cuestionario');
            Route::get('/cuestionarios/{cuestionario}', [AulaController::class, 'cuestionario'])->whereNumber('cuestionario');
            Route::post('/cuestionarios/{cuestionario}/publicacion', [AulaController::class, 'publicarCuestionario'])->whereNumber('cuestionario');
            Route::post('/cuestionarios/{cuestionario}/intentos-extra', [AulaController::class, 'intentoExtra'])->whereNumber('cuestionario');
            Route::post('/cuestionarios/{cuestionario}/intento', [AulaController::class, 'iniciar'])->whereNumber('cuestionario')->middleware('throttle:30,1');
            Route::post('/cuestionarios/{cuestionario}/envio', [AulaController::class, 'enviar'])->whereNumber('cuestionario')->middleware('throttle:30,1');
            Route::get('/encuestas', [AulaController::class, 'encuestas']);

            Route::get('/foros', [AulaController::class, 'foros']);
            Route::post('/foros', [AulaController::class, 'crearForo']);
            Route::get('/foros/{foro}', [AulaController::class, 'mensajes'])->whereNumber('foro');
            Route::post('/foros/{foro}', [AulaController::class, 'escribir'])->whereNumber('foro')->middleware('throttle:60,1');
            Route::patch('/foros/{foro}/mensajes/{mensaje}', [AulaController::class, 'ocultarMensaje'])->whereNumber('foro')->whereNumber('mensaje');
            Route::get('/clases', [AulaController::class, 'clases']);
            Route::post('/clases', [AulaController::class, 'guardarClase']);
            Route::put('/clases/{clase}', [AulaController::class, 'guardarClase'])->whereNumber('clase');
            Route::get('/observaciones', [AulaController::class, 'observaciones']);
            Route::post('/observaciones', [AulaController::class, 'observar']);
            Route::get('/seguimiento', [AulaController::class, 'seguimiento']);
            Route::post('/seguimiento/{alumno}/aviso', [AulaController::class, 'avisarFamilia'])->whereNumber('alumno')->middleware('throttle:20,1');
        });
    });

    // EDUN-26 · Conector de Moodle: solo si el colegio eligió Moodle o ambas.
    Route::middleware('modulo:MDL')->group(function () {
        Route::get('/moodle/conexion', [ConectorMoodleController::class, 'show'])->middleware('permiso:mdl.conector.ver');
        Route::put('/moodle/conexion', [ConectorMoodleController::class, 'update'])->middleware('permiso:mdl.conector.configurar');
        // S30 · Moodle conectado (EDUN-143 a 149).
        Route::post('/moodle/conexion/prueba', [MoodleController::class, 'probar'])->middleware(['permiso:mdl.conector.configurar', 'throttle:20,1']);
        Route::post('/moodle/conexion/pausa', [MoodleController::class, 'pausar'])->middleware('permiso:mdl.conector.configurar');
        Route::post('/moodle/sso/secreto', [MoodleController::class, 'secreto'])->middleware(['permiso:mdl.conector.configurar', 'throttle:10,1']);
        Route::get('/moodle/sso', [MoodleController::class, 'sso'])->middleware('throttle:30,1');
        Route::get('/moodle/resumen', [MoodleController::class, 'resumen'])->middleware('permiso:mdl.conector.ver');
        Route::post('/moodle/sincronizacion', [MoodleController::class, 'sincronizar'])->middleware(['permiso:mdl.conector.sincronizar', 'throttle:10,1']);
        Route::get('/moodle/bitacora', [MoodleController::class, 'bitacora'])->middleware('permiso:mdl.conector.ver');
        Route::get('/moodle/notas', [MoodleController::class, 'notas'])->middleware('permiso:mdl.notas.ver|mdl.notas.aprobar');
        Route::post('/moodle/notas/resolucion', [MoodleController::class, 'resolverNotas'])->middleware('permiso:mdl.notas.aprobar');
        Route::get('/moodle/competencias', [MoodleController::class, 'competencias'])->middleware('permiso:mdl.notas.ver|mdl.notas.aprobar');
        Route::match(['get', 'put'], '/moodle/conversion', [MoodleController::class, 'conversion'])->middleware('permiso:mdl.conector.configurar');
        Route::get('/moodle/imagen', [MoodleController::class, 'imagen'])->middleware('permiso:mdl.conector.ver');
    });
});

// EDUN-226 · Panel CMS: solo el superadmin del SaaS. Los colegios no tienen CMS.
Route::middleware(['auth:sanctum', 'cms'])->prefix('cms')->group(function () {
    Route::get('/sesion', SesionCmsController::class);
    // EDUN-233 · Borrador y publicación.
    Route::get('/estado', [EditorCmsController::class, 'estado']);
    Route::get('/secciones/{clave}', [EditorCmsController::class, 'mostrar']);
    Route::put('/secciones/{clave}', [EditorCmsController::class, 'guardar']);
    Route::post('/publicar', [EditorCmsController::class, 'publicar']);
    // EDUN-237 · Biblioteca de medios.
    Route::get('/medios', [MediosCmsController::class, 'index']);
    Route::post('/medios', [MediosCmsController::class, 'store'])->middleware('throttle:30,1');
    Route::patch('/medios/{medio}', [MediosCmsController::class, 'update'])->whereNumber('medio');
    // EDUN-278 · Bandeja de solicitudes.
    Route::get('/leads', [LeadsCmsController::class, 'index']);
    Route::patch('/leads/{lead}', [LeadsCmsController::class, 'update'])->whereNumber('lead');
    // EDUN-282 · Exportar (CSV) y sincronizar con el CRM.
    Route::get('/leads/exportar', [LeadsCmsController::class, 'exportar'])->middleware('throttle:30,1');
    Route::post('/leads/sincronizar', [LeadsCmsController::class, 'sincronizar'])->middleware('throttle:10,1');

    // Sprint 10 · Dashboard, auditoría y restauración, usuarios, SEO y políticas.
    Route::get('/dashboard', [PanelCmsController::class, 'dashboard']);
    Route::get('/auditoria', [PanelCmsController::class, 'auditoria']);
    Route::get('/auditoria/exportar', [PanelCmsController::class, 'exportarAuditoria'])->middleware('throttle:30,1');
    Route::post('/auditoria/{registro}/restaurar', [PanelCmsController::class, 'restaurar'])->whereNumber('registro');
    Route::get('/usuarios', [PanelCmsController::class, 'usuarios']);
    Route::get('/seo', [PanelCmsController::class, 'paginasSeo']);
    Route::get('/seo/{slug}', [PanelCmsController::class, 'seo'])->where('slug', '[a-z0-9][a-z0-9-]{0,119}');
    Route::put('/seo/{slug}', [PanelCmsController::class, 'guardarSeo'])->where('slug', '[a-z0-9][a-z0-9-]{0,119}');
    Route::get('/politicas', [PanelCmsController::class, 'politicas']);
    // EDUN-403 · Tracking e integraciones (las claves nunca se devuelven).
    Route::get('/integraciones', [PanelCmsController::class, 'integraciones']);
    Route::put('/integraciones', [PanelCmsController::class, 'guardarIntegraciones']);
    Route::post('/integraciones/probar/{servicio}', [PanelCmsController::class, 'probarIntegracion'])->whereIn('servicio', Integraciones::PRUEBAS)->middleware('throttle:10,1');
    Route::post('/politicas/{tipo}', [PanelCmsController::class, 'publicarPolitica'])->whereIn('tipo', ['privacidad', 'terminos', 'seguridad', 'cookies']);

    // EDUN-368 · Blog de WordPress: lista, vista previa, mostrar u ocultar y sincronizar.
    Route::get('/blog', [BlogSeoCmsController::class, 'blog']);
    Route::post('/blog/sincronizar', [BlogSeoCmsController::class, 'sincronizarBlog'])->middleware('throttle:10,1');
    Route::get('/blog/{slug}', [BlogSeoCmsController::class, 'vistaPrevia'])->where('slug', '[a-z0-9][a-z0-9-]{0,199}');
    Route::patch('/blog/{slug}', [BlogSeoCmsController::class, 'visibilidad'])->where('slug', '[a-z0-9][a-z0-9-]{0,199}');
    // EDUN-412 · Asistente SEO con IA (proveedor configurable).
    Route::get('/seo-asistente', [BlogSeoCmsController::class, 'configuracionAsistente']);
    Route::put('/seo-asistente', [BlogSeoCmsController::class, 'guardarAsistente']);
    Route::post('/seo/{slug}/sugerencias', [BlogSeoCmsController::class, 'sugerir'])->where('slug', '[a-z0-9][a-z0-9-]{0,119}')->middleware('throttle:20,1');
    Route::post('/seo/{slug}/analisis', [BlogSeoCmsController::class, 'analizar'])->where('slug', '[a-z0-9][a-z0-9-]{0,119}');

    // EDUN-380 · Historial de sesiones del chatbot.
    Route::get('/chatbot/sesiones', [ChatbotCmsController::class, 'index']);
    Route::get('/chatbot/sesiones/{sesion}', [ChatbotCmsController::class, 'show'])->whereNumber('sesion');

    // EDUN-302 · Gestión de reclamaciones.
    Route::get('/reclamaciones', [ReclamacionesCmsController::class, 'index']);
    Route::get('/reclamaciones/{reclamacion}', [ReclamacionesCmsController::class, 'show'])->whereNumber('reclamacion');
    Route::patch('/reclamaciones/{reclamacion}', [ReclamacionesCmsController::class, 'update'])->whereNumber('reclamacion');
    Route::get('/reclamaciones/{reclamacion}/adjuntos/{indice}', [ReclamacionesCmsController::class, 'adjunto'])->whereNumber(['reclamacion', 'indice']);
});

// EDUN-118 · Verificación pública de documentos (QR): solo colegio, tipo, fecha y vigencia.
Route::get('/verificar/{codigo}', [TramitesController::class, 'verificar'])->where('codigo', '[A-Za-z0-9-]{6,24}')->middleware('throttle:30,1');

// Sitio público (sin sesión): solo contenido publicado.
Route::get('/sitio/landing', LandingController::class)->middleware('throttle:publico');

// Sprint 6 · Políticas vigentes (EDUN-287), demo con consentimiento (EDUN-267, EDUN-291) y
// preferencias de cookies (EDUN-306). El público solo inserta: no puede leer leads ni consentimientos.
Route::prefix('sitio')->group(function () {
    Route::get('/politicas/{tipo}', [SitioLegalController::class, 'politica'])
        ->whereIn('tipo', ['privacidad', 'terminos', 'seguridad', 'cookies'])->middleware('throttle:publico');
    Route::middleware(['visitante', 'throttle:formularios'])->group(function () {
        Route::post('/leads', [SitioLegalController::class, 'lead']);
        // EDUN-271 · Popup de salida.
        Route::post('/leads/popup', [SitioLegalController::class, 'leadPopup']);
        Route::post('/consentimientos/cookies', [SitioLegalController::class, 'cookies']);
        // EDUN-375 · Contacto dejado en el chatbot.
        Route::post('/chatbot/lead', [SitioCanalesController::class, 'leadChatbot']);
        // EDUN-380 · Conversación sin contacto (para el historial de sesiones del CMS).
        Route::post('/chatbot/sesion', [SitioCanalesController::class, 'sesionChatbot']);
        // EDUN-294 · Libro de Reclamaciones virtual.
        Route::post('/reclamaciones', [ReclamacionesController::class, 'store']);
    });
    // EDUN-363 · Blog desde WordPress (ya limpio y guardado por la API).
    Route::get('/blog', [SitioCanalesController::class, 'blog'])->middleware('throttle:publico');
    Route::get('/blog/{slug}', [SitioCanalesController::class, 'articulo'])->where('slug', '[a-z0-9][a-z0-9-]{0,199}')->middleware('throttle:publico');
    // EDUN-298 · Seguimiento: el límite de consultas fallidas lo aplica el controlador.
    Route::get('/reclamaciones/seguimiento', [ReclamacionesController::class, 'seguimiento'])->middleware(['visitante', 'throttle:publico']);
});
