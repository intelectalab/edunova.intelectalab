<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Support\Facades\DB;

/**
 * S38 · Mensajes en la app.
 *
 * - avisado_at: cuándo salió el aviso push del mensaje. Los mensajes de la familia fuera del horario de
 *   atención se entregan después (entregar_at) y el aviso sale recién entonces (com:programados).
 */
return new class extends Migration
{
    public function up(): void
    {
        DB::unprepared(<<<'SQL'
            ALTER TABLE mensajes ADD COLUMN IF NOT EXISTS avisado_at timestamptz;
            UPDATE mensajes SET avisado_at = entregar_at WHERE entregar_at <= now();
            CREATE INDEX IF NOT EXISTS mensajes_por_avisar ON mensajes (entregar_at) WHERE avisado_at IS NULL;
        SQL);
    }

    public function down(): void
    {
        DB::unprepared(<<<'SQL'
            DROP INDEX IF EXISTS mensajes_por_avisar;
            ALTER TABLE mensajes DROP COLUMN IF EXISTS avisado_at;
        SQL);
    }
};
