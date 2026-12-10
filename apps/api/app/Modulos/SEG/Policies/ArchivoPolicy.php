<?php

namespace App\Modulos\SEG\Policies;

use App\Models\User;
use App\Modulos\SEG\Models\Archivo;
use App\Modulos\SEG\Services\Autorizacion;
use Illuminate\Support\Facades\DB;

/**
 * EDUN-42 · Quién descarga un archivo del colegio activo (el RLS ya impide ver los de otro).
 * Los archivos no confidenciales los descarga cualquier miembro; los confidenciales, solo
 * quien los subió o quien tiene seg.archivos.confidenciales. Los módulos con reglas propias
 * (expedientes, salud…) suman sus policies encima de esta.
 */
class ArchivoPolicy
{
    public function __construct(private Autorizacion $autorizacion) {}

    public function descargar(User $usuario, Archivo $archivo): bool
    {
        if (! $this->autorizacion->esMiembro($usuario)) {
            return false;
        }
        if (! $archivo->confidencial) {
            return true;
        }

        // S38 · La foto de un mensaje la ve quien participa en esa conversación.
        $deSuConversacion = DB::table('mensajes as m')->join('conversacion_participantes as p', 'p.conversacion_id', '=', 'm.conversacion_id')
            ->where('m.archivo_id', $archivo->id)->where('p.user_id', $usuario->id)->where(fn ($q) => $q->where('m.entregar_at', '<=', now())->orWhere('m.autor_id', $usuario->id))->exists();

        return $archivo->subido_por === $usuario->id || $deSuConversacion || $this->autorizacion->tiene($usuario, 'seg.archivos.confidenciales');
    }
}
