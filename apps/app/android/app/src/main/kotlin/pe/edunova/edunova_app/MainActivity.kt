package pe.edunova.edunova_app

import android.Manifest
import android.content.pm.PackageManager
import android.os.Build
import io.flutter.embedding.android.FlutterFragmentActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

/**
 * Pide el permiso de notificaciones (Android 13 o más). Sin él, el aviso fijo «Recorrido en curso» del servicio de
 * ubicación no se ve: el conductor no sabría que comparte su ubicación ni podría volver a la ruta desde el aviso.
 */
class MainActivity : FlutterFragmentActivity() {
    private var pendiente: MethodChannel.Result? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "pe.edunova/permisos").setMethodCallHandler { llamada, resultado ->
            if (llamada.method != "notificaciones") return@setMethodCallHandler resultado.notImplemented()
            if (Build.VERSION.SDK_INT < 33 || checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS) == PackageManager.PERMISSION_GRANTED) {
                resultado.success(true)
            } else if (pendiente != null) {
                resultado.success(false)
            } else {
                pendiente = resultado
                requestPermissions(arrayOf(Manifest.permission.POST_NOTIFICATIONS), CODIGO)
            }
        }
    }

    override fun onRequestPermissionsResult(codigo: Int, permisos: Array<out String>, resultados: IntArray) {
        super.onRequestPermissionsResult(codigo, permisos, resultados)
        if (codigo != CODIGO) return
        pendiente?.success(resultados.firstOrNull() == PackageManager.PERMISSION_GRANTED)
        pendiente = null
    }

    private companion object {
        const val CODIGO = 7301
    }
}
