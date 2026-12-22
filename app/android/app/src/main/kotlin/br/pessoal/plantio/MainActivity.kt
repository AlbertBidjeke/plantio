package br.pessoal.plantio

import android.Manifest
import android.content.Intent
import android.content.pm.PackageManager
import android.os.Build
import androidx.core.content.FileProvider
import java.io.File
import io.flutter.embedding.android.FlutterFragmentActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

/**
 * Ponte entre o app (Flutter) e o Android: pasta dos dados, cópia de segurança, lembrete do aporte,
 * avisos de vencimento e atualização do APK.
 * FlutterFragmentActivity é exigida pelo desbloqueio com a senha do celular (local_auth).
 */
class MainActivity : FlutterFragmentActivity() {
    private val notifReq = 5021
    private var notifThen: (() -> Unit)? = null
    private var notifResult: MethodChannel.Result? = null
    private val pickReq = 5031
    private var pickResult: MethodChannel.Result? = null
    private val copiaReq = 5041
    private var copiaResult: MethodChannel.Result? = null
    private var copiaPedido: Map<String, Any?>? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        consumeIntent(intent)
        limpaCompartilhados(maisDe = 24 * 60 * 60 * 1000L) // o relatório do consultor não tem senha: não fica guardado
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "plantio/native").setMethodCallHandler { call, result ->
            try {
                when (call.method) {
                    // --- dados e cópia de segurança ---
                    "dataDir" -> result.success(filesDir.absolutePath)
                    "shareFile" -> {
                        val nome = call.argument<String>("nome")!!.replace(Regex("[^A-Za-z0-9._-]"), "_")
                        val bytes = call.argument<ByteArray>("bytes")!!
                        limpaCompartilhados() // não deixa arquivos velhos no cache
                        val dir = File(cacheDir, "copias").apply { mkdirs() }
                        val f = File(dir, nome).apply { writeBytes(bytes) }
                        val uri = FileProvider.getUriForFile(this, "$packageName.fileprovider", f)
                        val send = Intent(Intent.ACTION_SEND).apply {
                            type = call.argument<String>("tipo") ?: "application/octet-stream"
                            putExtra(Intent.EXTRA_STREAM, uri)
                            putExtra(Intent.EXTRA_SUBJECT, call.argument<String>("assunto") ?: "Cópia do Plantio")
                            addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
                        }
                        startActivity(Intent.createChooser(send, call.argument<String>("titulo") ?: "Guardar a cópia do Plantio"))
                        result.success(true)
                    }
                    "limpaCompartilhados" -> { limpaCompartilhados(); result.success(true) }
                    // --- cópia automática ---
                    "copiaEstado" -> result.success(CopiaAuto.estado(this))
                    "copiaChave" -> result.success(CopiaAuto.chave(this))
                    "copiaDesliga" -> { CopiaAuto.desliga(this); result.success(true) }
                    "copiaEscolhe" -> {
                        val criar = Intent(Intent.ACTION_CREATE_DOCUMENT).apply {
                            addCategory(Intent.CATEGORY_OPENABLE)
                            type = "application/octet-stream"
                            putExtra(Intent.EXTRA_TITLE, call.argument<String>("nome"))
                            addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION or Intent.FLAG_GRANT_WRITE_URI_PERMISSION or Intent.FLAG_GRANT_PERSISTABLE_URI_PERMISSION)
                        }
                        @Suppress("DEPRECATION")
                        startActivityForResult(criar, copiaReq)
                        copiaResult?.success(null)
                        copiaResult = result
                        copiaPedido = call.arguments()
                    }
                    "copiaGrava" -> {
                        val bytes = call.argument<ByteArray>("bytes")!!
                        val chave = call.argument<String>("chave")
                        val marca = call.argument<String>("marca")!!
                        val dia = call.argument<String>("dia")!!
                        copia(result) { CopiaAuto.atualiza(applicationContext, bytes, chave, marca, dia) }
                    }
                    "pickFile" -> {
                        pickResult?.success(null)
                        pickResult = result
                        val open = Intent(Intent.ACTION_OPEN_DOCUMENT).apply {
                            addCategory(Intent.CATEGORY_OPENABLE)
                            type = "*/*"
                        }
                        @Suppress("DEPRECATION")
                        startActivityForResult(open, pickReq)
                    }
                    // --- lembrete mensal do aporte ---
                    "setReminder" -> {
                        val on = call.argument<Boolean>("on") == true
                        val day = call.argument<Int>("day") ?: 5
                        Reminder.setDone(this, call.argument<String>("feito"))
                        Reminder.setAmounts(this, call.argument<Map<String, Any?>>("valores") ?: emptyMap())
                        when {
                            !on -> { Reminder.set(this, false, day); result.success(false) }
                            notifGranted() -> { Reminder.set(this, true, day); result.success(true) }
                            Reminder.asked(this) -> { Reminder.set(this, true, day); result.success(false) }
                            else -> askNotif(result) { Reminder.set(this, true, day) }
                        }
                    }
                    "openedFromReminder" -> {
                        val v = Reminder.pendingOpen
                        Reminder.pendingOpen = false
                        result.success(v)
                    }
                    // --- aniversários: uma semana antes e no dia ---
                    "setBirthdays" -> {
                        val list = call.argument<List<Map<String, Any?>>>("lista") ?: emptyList()
                        when {
                            list.isEmpty() || notifGranted() || Reminder.asked(this) -> { Birthdays.set(this, list); result.success(notifGranted()) }
                            else -> askNotif(result) { Birthdays.set(this, list) }
                        }
                    }
                    // --- parabéns: abre o WhatsApp com a mensagem; a pessoa escolhe o contato e envia ---
                    "enviaTexto" -> result.success(enviaTexto(call.argument<String>("texto")!!.take(500)))
                    // --- atalhos dos bancos ---
                    "apps" -> background(result) { Bancos.lista(applicationContext) }
                    "iconeApp" -> {
                        val pacote = call.argument<String>("pacote")!!
                        background(result) { Bancos.icone(applicationContext, pacote) }
                    }
                    "abreApp" -> result.success(Bancos.abrir(this, call.argument<String>("pacote")!!))
                    // --- comprovante compartilhado pelo app do banco ---
                    "temComprovante" -> result.success(Comprovante.tem())
                    "lerComprovante" -> comprovante(result)
                    // --- vencimentos dos títulos: 30, 7 e 1 dia antes (sem valores) ---
                    "setMaturities" -> {
                        val list = call.argument<List<Map<String, Any?>>>("lista") ?: emptyList()
                        when {
                            list.isEmpty() || notifGranted() || Reminder.asked(this) -> { Maturities.set(this, list); result.success(notifGranted()) }
                            else -> askNotif(result) { Maturities.set(this, list) }
                        }
                    }
                    // --- juros mensais e semestrais: no dia do pagamento ---
                    "setInterest" -> {
                        val list = call.argument<List<Map<String, Any?>>>("lista") ?: emptyList()
                        when {
                            list.isEmpty() || notifGranted() || Reminder.asked(this) -> { Interest.set(this, list); result.success(notifGranted()) }
                            else -> askNotif(result) { Interest.set(this, list) }
                        }
                    }
                    // --- atualizações (GitHub) ---
                    "appInfo" -> result.success(mapOf("version" to Updater.versionName(this), "abi" to Updater.abi()))
                    "checkUpdate" -> {
                        val repo = call.argument<String>("repo")!!
                        background(result) { Updater.latest(repo) }
                    }
                    "downloadUpdate" -> {
                        val url = call.argument<String>("url")!!
                        background(result) { Updater.download(this, url) }
                    }
                    "installUpdate" -> {
                        val path = call.argument<String>("path")!!
                        if (!Updater.canInstall(this)) result.success("needPermission")
                        else { Updater.install(this, path); result.success("installing") }
                    }
                    "openInstallPermission" -> { Updater.openInstallPermission(this); result.success(true) }
                    else -> result.notImplemented()
                }
            } catch (e: Exception) {
                result.error("erro", e.message, null)
            }
        }
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        consumeIntent(intent)
    }

    private fun consumeIntent(i: Intent?) {
        if (i?.getBooleanExtra(Reminder.EXTRA_OPEN, false) == true) {
            Reminder.pendingOpen = true
            i.removeExtra(Reminder.EXTRA_OPEN)
        }
    }

    /** Cópias e relatórios preparados para compartilhar; [maisDe]: só os mais velhos que isso (ms). */
    private fun limpaCompartilhados(maisDe: Long = 0) {
        val agora = System.currentTimeMillis()
        File(cacheDir, "copias").listFiles()?.forEach { if (agora - it.lastModified() >= maisDe) it.delete() }
    }

    /** Roda fora da tela principal (internet) e devolve o resultado ao app. */
    private fun background(result: MethodChannel.Result, work: () -> Any?) {
        Thread {
            try {
                val r = work()
                runOnUiThread { result.success(r) }
            } catch (e: Exception) {
                runOnUiThread { result.error("rede", e.message, null) }
            }
        }.start()
    }

    private fun copia(result: MethodChannel.Result, work: () -> Any?) {
        Thread {
            try {
                val r = work()
                runOnUiThread { result.success(r) }
            } catch (e: Exception) {
                runOnUiThread { result.error(if (e is CopiaAuto.Perdida) "perdida" else "copia", e.message, null) }
            }
        }.start()
    }

    /** WhatsApp, WhatsApp Business ou, sem eles, o "Compartilhar" do celular. */
    private fun enviaTexto(texto: String): Boolean {
        fun envio() = Intent(Intent.ACTION_SEND).setType("text/plain").putExtra(Intent.EXTRA_TEXT, texto)
        for (pacote in listOf("com.whatsapp", "com.whatsapp.w4b")) {
            try {
                startActivity(envio().setPackage(pacote))
                return true
            } catch (_: android.content.ActivityNotFoundException) { /* não instalado: tenta o próximo */ }
        }
        startActivity(Intent.createChooser(envio(), "Dar parabéns"))
        return true
    }

    /** Lê o comprovante fora da tela principal; o erro já vem com a mensagem para a pessoa. */
    private fun comprovante(result: MethodChannel.Result) {
        Thread {
            try {
                val t = Comprovante.texto(applicationContext)
                runOnUiThread { result.success(t) }
            } catch (e: IllegalStateException) {
                runOnUiThread { result.error("comprovante", e.message, null) }
            } catch (_: Throwable) {
                runOnUiThread { result.error("comprovante", "Não consegui ler o comprovante.", null) }
            }
        }.start()
    }

    private fun notifGranted() = Build.VERSION.SDK_INT < 33 ||
        checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS) == PackageManager.PERMISSION_GRANTED

    private fun askNotif(result: MethodChannel.Result, then: () -> Unit) {
        Reminder.markAsked(this)
        notifResult = result
        notifThen = then
        requestPermissions(arrayOf(Manifest.permission.POST_NOTIFICATIONS), notifReq)
    }

    @Deprecated("Deprecated in Java")
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        @Suppress("DEPRECATION")
        super.onActivityResult(requestCode, resultCode, data)
        if (requestCode == copiaReq) {
            val r = copiaResult ?: return
            val pedido = copiaPedido
            copiaResult = null
            copiaPedido = null
            val novo = data?.data
            if (resultCode != RESULT_OK || novo == null || pedido == null) { r.success(null); return }
            copia(r) {
                CopiaAuto.comeca(applicationContext, novo, pedido["bytes"] as ByteArray, pedido["chave"] as String, pedido["marca"] as String, pedido["dia"] as String)
            }
            return
        }
        if (requestCode != pickReq) return
        val r = pickResult ?: return
        pickResult = null
        val uri = data?.data
        if (resultCode != RESULT_OK || uri == null) { r.success(null); return }
        Thread {
            try {
                // uma cópia do Plantio tem poucos KB; mais de 20 MB não é cópia (e não trava o celular)
                val bytes = contentResolver.openInputStream(uri)!!.use { inp ->
                    val out = java.io.ByteArrayOutputStream()
                    val buf = ByteArray(16384)
                    while (true) {
                        val n = inp.read(buf)
                        if (n < 0) break
                        out.write(buf, 0, n)
                        if (out.size() > 20 * 1024 * 1024) throw IllegalStateException("Arquivo grande demais")
                    }
                    out.toByteArray()
                }
                runOnUiThread { r.success(bytes) }
            } catch (e: Exception) {
                runOnUiThread { r.error("arquivo", e.message, null) }
            }
        }.start()
    }

    override fun onRequestPermissionsResult(requestCode: Int, permissions: Array<out String>, grantResults: IntArray) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        if (requestCode == notifReq) {
            val ok = notifGranted()
            notifThen?.invoke()
            notifThen = null
            notifResult?.success(ok)
            notifResult = null
        }
    }
}
