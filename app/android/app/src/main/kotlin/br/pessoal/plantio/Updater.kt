package br.pessoal.plantio

import android.app.Activity
import android.content.Context
import android.content.Intent
import android.net.Uri
import android.os.Build
import android.provider.Settings
import androidx.core.content.FileProvider
import org.json.JSONObject
import java.io.File
import java.io.FileOutputStream
import java.net.HttpURLConnection
import java.net.URL

/**
 * Atualizações pelo GitHub Releases.
 * O Android só aceita instalar por cima se o APK novo tiver a mesma assinatura,
 * então um arquivo adulterado não consegue substituir o app.
 */
object Updater {
    fun versionName(ctx: Context): String =
        ctx.packageManager.getPackageInfo(ctx.packageName, 0).versionName ?: "0"

    fun abi(): String = Build.SUPPORTED_ABIS.firstOrNull() ?: "arm64-v8a"

    private fun open(url: String): HttpURLConnection =
        (URL(url).openConnection() as HttpURLConnection).apply {
            connectTimeout = 15_000
            readTimeout = 30_000
            instanceFollowRedirects = true
            setRequestProperty("User-Agent", "Plantio-Android")
        }

    /** Última versão publicada: {tag, notes, assets:[{name,url,size}]} */
    fun latest(repo: String): Map<String, Any?> {
        val c = open("https://api.github.com/repos/$repo/releases/latest")
        c.setRequestProperty("Accept", "application/vnd.github+json")
        try {
            if (c.responseCode != 200) throw Exception("GitHub respondeu ${c.responseCode}")
            val j = JSONObject(c.inputStream.bufferedReader().use { it.readText() })
            val assets = j.optJSONArray("assets")
            val list = mutableListOf<Map<String, Any?>>()
            if (assets != null) for (i in 0 until assets.length()) {
                val a = assets.getJSONObject(i)
                list.add(mapOf("name" to a.optString("name"), "url" to a.optString("browser_download_url"), "size" to a.optLong("size")))
            }
            return mapOf("tag" to j.optString("tag_name"), "notes" to j.optString("body"), "assets" to list)
        } finally { c.disconnect() }
    }

    fun download(ctx: Context, url: String): String {
        val dir = File(ctx.cacheDir, "updates").apply { mkdirs() }
        dir.listFiles()?.forEach { it.delete() }
        val f = File(dir, "plantio.apk")
        val c = open(url)
        try {
            if (c.responseCode != 200) throw Exception("download respondeu ${c.responseCode}")
            c.inputStream.use { inp -> FileOutputStream(f).use { inp.copyTo(it, 64 * 1024) } }
        } finally { c.disconnect() }
        if (f.length() < 1_000_000) throw Exception("arquivo incompleto")
        return f.absolutePath
    }

    fun canInstall(ctx: Context) = ctx.packageManager.canRequestPackageInstalls()

    fun openInstallPermission(act: Activity) =
        act.startActivity(Intent(Settings.ACTION_MANAGE_UNKNOWN_APP_SOURCES, Uri.parse("package:${act.packageName}")))

    fun install(act: Activity, path: String) {
        val uri = FileProvider.getUriForFile(act, "${act.packageName}.fileprovider", File(path))
        act.startActivity(Intent(Intent.ACTION_VIEW)
            .setDataAndType(uri, "application/vnd.android.package-archive")
            .addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION or Intent.FLAG_ACTIVITY_NEW_TASK))
    }
}
