package br.com.pjepublicacoes.pje_publicacoes

import android.annotation.TargetApi
import android.content.ActivityNotFoundException
import android.content.ContentValues
import android.content.Intent
import android.net.Uri
import android.os.Build
import android.provider.MediaStore
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

/**
 * Canal "dignissimo/downloads": grava arquivos direto na pasta Downloads do
 * celular (sem a aba de compartilhar) e abre o arquivo baixado.
 */
class MainActivity : FlutterActivity() {
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "dignissimo/downloads")
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "salvar" -> {
                        // Android 10+ grava pela MediaStore, sem pedir permissão.
                        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.Q) {
                            result.success(null)
                            return@setMethodCallHandler
                        }
                        val nome = call.argument<String>("nome") ?: "arquivo"
                        val tipo = call.argument<String>("tipo") ?: "application/octet-stream"
                        val bytes = call.argument<ByteArray>("bytes")
                        if (bytes == null) {
                            result.error("sem_dados", "Arquivo vazio.", null)
                            return@setMethodCallHandler
                        }
                        try {
                            result.success(salvarEmDownloads(nome, tipo, bytes))
                        } catch (e: Exception) {
                            result.error("falhou", e.message ?: "Não consegui salvar.", null)
                        }
                    }
                    "abrir" -> {
                        val uri = Uri.parse(call.argument<String>("uri") ?: "")
                        val tipo = call.argument<String>("tipo") ?: "*/*"
                        val intent = Intent(Intent.ACTION_VIEW).apply {
                            setDataAndType(uri, tipo)
                            addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION or Intent.FLAG_ACTIVITY_NEW_TASK)
                        }
                        try {
                            startActivity(intent)
                            result.success(true)
                        } catch (e: ActivityNotFoundException) {
                            result.success(false)
                        }
                    }
                    else -> result.notImplemented()
                }
            }
    }

    /** Grava [bytes] em Downloads (Android 10+) e devolve o endereço e o nome final do arquivo. */
    @TargetApi(Build.VERSION_CODES.Q)
    private fun salvarEmDownloads(nome: String, tipo: String, bytes: ByteArray): Map<String, String> {
        val valores = ContentValues().apply {
            put(MediaStore.Downloads.DISPLAY_NAME, nome)
            put(MediaStore.Downloads.MIME_TYPE, tipo)
            put(MediaStore.Downloads.IS_PENDING, 1)
        }
        val resolver = contentResolver
        val uri = resolver.insert(MediaStore.Downloads.EXTERNAL_CONTENT_URI, valores)
            ?: throw IllegalStateException("Sem acesso à pasta Downloads.")
        resolver.openOutputStream(uri)?.use { it.write(bytes) }
            ?: throw IllegalStateException("Sem acesso à pasta Downloads.")
        valores.clear()
        valores.put(MediaStore.Downloads.IS_PENDING, 0)
        resolver.update(uri, valores, null, null)
        // nome final (o Android acrescenta "(1)" se já existir um igual)
        var nomeFinal = nome
        resolver.query(uri, arrayOf(MediaStore.Downloads.DISPLAY_NAME), null, null, null)?.use { c ->
            if (c.moveToFirst()) nomeFinal = c.getString(0) ?: nome
        }
        return mapOf("uri" to uri.toString(), "nome" to nomeFinal)
    }
}
