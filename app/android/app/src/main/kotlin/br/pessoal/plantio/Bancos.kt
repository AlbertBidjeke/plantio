package br.pessoal.plantio

import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.graphics.Bitmap
import android.graphics.Canvas
import android.graphics.Color
import android.graphics.drawable.AdaptiveIconDrawable
import java.io.ByteArrayOutputStream

/**
 * Atalhos para os apps dos bancos. Só a lista de apps que têm ícone na tela do celular, o ícone e o "abrir":
 * o Plantio não vê nada de dentro deles, e a lista não sai do aparelho.
 */
object Bancos {
    private const val LADO = 168

    fun lista(c: Context): List<Map<String, String>> {
        val pm = c.packageManager
        val abre = Intent(Intent.ACTION_MAIN).addCategory(Intent.CATEGORY_LAUNCHER)
        return pm.queryIntentActivities(abre, 0)
            .filter { it.activityInfo.packageName != c.packageName }
            .distinctBy { it.activityInfo.packageName }
            .map { mapOf("pacote" to it.activityInfo.packageName, "nome" to it.activityInfo.applicationInfo.loadLabel(pm).toString()) }
    }

    /** O ícone como um quadrado cheio (PNG), para o app recortar em círculo. null: o app não está no celular. */
    fun icone(c: Context, pacote: String): ByteArray? {
        val d = try { c.packageManager.getApplicationIcon(pacote) } catch (_: PackageManager.NameNotFoundException) { return null }
        val bmp = Bitmap.createBitmap(LADO, LADO, Bitmap.Config.ARGB_8888)
        val tela = Canvas(bmp)
        tela.drawColor(Color.WHITE)
        if (d is AdaptiveIconDrawable) {
            // as camadas têm 108 partes, e só as 72 do meio aparecem
            val sobra = LADO / 4
            for (camada in listOf(d.background, d.foreground)) {
                camada?.setBounds(-sobra, -sobra, LADO + sobra, LADO + sobra)
                camada?.draw(tela)
            }
        } else {
            val m = LADO * 15 / 100 // ícone antigo, de qualquer forma: cabe inteiro no círculo
            d.setBounds(m, m, LADO - m, LADO - m)
            d.draw(tela)
        }
        val out = ByteArrayOutputStream()
        bmp.compress(Bitmap.CompressFormat.PNG, 100, out)
        bmp.recycle()
        return out.toByteArray()
    }

    fun abrir(c: Context, pacote: String): Boolean {
        val i = c.packageManager.getLaunchIntentForPackage(pacote) ?: return false
        c.startActivity(i.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
        return true
    }
}
