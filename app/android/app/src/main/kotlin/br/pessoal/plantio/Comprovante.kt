package br.pessoal.plantio

import android.app.Activity
import android.content.Context
import android.content.Intent
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.graphics.Color
import android.graphics.pdf.PdfRenderer
import android.media.ExifInterface
import android.net.Uri
import android.os.Bundle
import android.os.ParcelFileDescriptor
import com.google.android.gms.tasks.Tasks
import com.google.mlkit.vision.common.InputImage
import com.google.mlkit.vision.text.Text
import com.google.mlkit.vision.text.TextRecognition
import com.google.mlkit.vision.text.latin.TextRecognizerOptions
import java.io.ByteArrayInputStream
import java.io.ByteArrayOutputStream
import java.io.File
import java.util.concurrent.TimeUnit
import kotlin.math.abs
import kotlin.math.min

/**
 * Comprovante que a pessoa compartilhou com o Plantio (foto, captura de tela, PDF ou texto).
 * Fica só na memória até ser lido, e a leitura é feita no próprio celular: nada é guardado nem enviado.
 */
object Comprovante {
    private const val MAX_BYTES = 20 * 1024 * 1024
    private const val MAX_PIXELS = 8_000_000L
    private const val MAX_PAGINAS = 3

    private class Recebido(val texto: String?, val bytes: ByteArray?, val pdf: Boolean, val erro: String?)

    private var pendente: Recebido? = null

    @Synchronized fun tem() = pendente != null
    @Synchronized private fun guarda(r: Recebido) { pendente = r }
    @Synchronized private fun tira(): Recebido? = pendente.also { pendente = null }

    /** Guarda o que veio no "Compartilhar". Roda fora da tela principal. */
    fun recebe(ctx: Context, i: Intent) {
        val r = try {
            @Suppress("DEPRECATION")
            val uri = i.getParcelableExtra<Uri>(Intent.EXTRA_STREAM)
            if (uri != null) {
                // só arquivos entregues por outro app; nunca um caminho direto (que poderia apontar para os dados do Plantio)
                if (uri.scheme != "content" || uri.authority?.startsWith(ctx.packageName) == true) throw IllegalStateException("Não consegui abrir o comprovante.")
                val tipo = ctx.contentResolver.getType(uri) ?: i.type ?: ""
                val bytes = le(ctx, uri)
                val pdf = tipo == "application/pdf" || (bytes.size > 4 && String(bytes, 0, 4, Charsets.ISO_8859_1) == "%PDF")
                Recebido(null, bytes, pdf, null)
            } else {
                val t = i.getCharSequenceExtra(Intent.EXTRA_TEXT)?.toString()?.take(20000)
                if (t.isNullOrBlank()) null else Recebido(t, null, false, null)
            }
        } catch (e: IllegalStateException) {
            Recebido(null, null, false, e.message)
        } catch (_: Exception) {
            Recebido(null, null, false, "Não consegui abrir o comprovante.")
        }
        if (r != null) guarda(r)
    }

    private fun le(ctx: Context, uri: Uri): ByteArray = ctx.contentResolver.openInputStream(uri)!!.use { inp ->
        val out = ByteArrayOutputStream()
        val buf = ByteArray(16384)
        while (true) {
            val n = inp.read(buf)
            if (n < 0) break
            out.write(buf, 0, n)
            if (out.size() > MAX_BYTES) throw IllegalStateException("O arquivo é grande demais para um comprovante.")
        }
        out.toByteArray()
    }

    /** O texto do comprovante, uma linha por linha do papel. null: não há comprovante esperando. Demora: fora da tela principal. */
    fun texto(ctx: Context): String? {
        val r = tira() ?: return null
        r.erro?.let { throw IllegalStateException(it) }
        r.texto?.let { return it }
        val bytes = r.bytes!!
        return if (r.pdf) pdf(ctx, bytes) else reconhece(imagem(bytes), giro(bytes))
    }

    private fun imagem(bytes: ByteArray): Bitmap {
        val o = BitmapFactory.Options().apply { inJustDecodeBounds = true }
        BitmapFactory.decodeByteArray(bytes, 0, bytes.size, o)
        if (o.outWidth <= 0 || o.outHeight <= 0) throw IllegalStateException("O arquivo não é uma imagem nem um PDF.")
        var s = 1
        while (o.outWidth.toLong() / s * (o.outHeight.toLong() / s) > MAX_PIXELS) s *= 2
        return BitmapFactory.decodeByteArray(bytes, 0, bytes.size, BitmapFactory.Options().apply { inSampleSize = s })
            ?: throw IllegalStateException("O arquivo não é uma imagem nem um PDF.")
    }

    /** Foto tirada com o celular deitado: o arquivo diz quanto girar. */
    private fun giro(bytes: ByteArray): Int = try {
        when (ExifInterface(ByteArrayInputStream(bytes)).getAttributeInt(ExifInterface.TAG_ORIENTATION, 1)) {
            ExifInterface.ORIENTATION_ROTATE_90 -> 90
            ExifInterface.ORIENTATION_ROTATE_180 -> 180
            ExifInterface.ORIENTATION_ROTATE_270 -> 270
            else -> 0
        }
    } catch (_: Exception) {
        0
    }

    private fun pdf(ctx: Context, bytes: ByteArray): String {
        // o leitor de PDF do Android precisa de um arquivo: ele é apagado assim que é aberto
        val f = File.createTempFile("comprovante", ".pdf", ctx.cacheDir)
        val fd = try {
            f.writeBytes(bytes)
            ParcelFileDescriptor.open(f, ParcelFileDescriptor.MODE_READ_ONLY)
        } finally {
            f.delete()
        }
        val leitor = try {
            PdfRenderer(fd)
        } catch (_: SecurityException) {
            fd.close()
            throw IllegalStateException("O PDF tem senha. Abra o comprovante, tire uma captura da tela e compartilhe a imagem.")
        } catch (_: Exception) {
            fd.close()
            throw IllegalStateException("Não consegui abrir o PDF.")
        }
        return leitor.use { pdf ->
            (0 until min(pdf.pageCount, MAX_PAGINAS)).joinToString("\n") { n ->
                pdf.openPage(n).use { pg ->
                    val escala = min(1800f / pg.width, 2600f / pg.height)
                    val b = Bitmap.createBitmap((pg.width * escala).toInt().coerceAtLeast(1), (pg.height * escala).toInt().coerceAtLeast(1), Bitmap.Config.ARGB_8888)
                    b.eraseColor(Color.WHITE)
                    pg.render(b, null, null, PdfRenderer.Page.RENDER_MODE_FOR_DISPLAY)
                    reconhece(b, 0)
                }
            }
        }
    }

    private fun reconhece(b: Bitmap, giro: Int): String {
        val leitor = TextRecognition.getClient(TextRecognizerOptions.DEFAULT_OPTIONS)
        try {
            return linhas(Tasks.await(leitor.process(InputImage.fromBitmap(b, giro)), 30, TimeUnit.SECONDS))
        } finally {
            leitor.close()
            b.recycle()
        }
    }

    /** O leitor separa em blocos; junta de novo o que está na mesma altura ("Valor aplicado" à esquerda, "R$ 2.000,00" à direita). */
    private fun linhas(t: Text): String {
        val pedacos = t.textBlocks.flatMap { it.lines }.mapNotNull { l -> l.boundingBox?.let { it to l.text } }.sortedBy { it.first.centerY() }
        val linhas = mutableListOf<MutableList<Pair<android.graphics.Rect, String>>>()
        for (p in pedacos) {
            val ultima = linhas.lastOrNull()
            val ref = ultima?.first()?.first
            if (ref != null && abs(ref.centerY() - p.first.centerY()) < min(ref.height(), p.first.height()) * 0.6) ultima.add(p)
            else linhas.add(mutableListOf(p))
        }
        return linhas.joinToString("\n") { l -> l.sortedBy { it.first.left }.joinToString("   ") { it.second } }
    }
}

/**
 * O destino do "Compartilhar": sem tela, só lê o arquivo (a permissão vale enquanto esta tela existe) e abre o app.
 * Separado da MainActivity para o Android nunca criar uma segunda cópia do app sobre os mesmos dados.
 */
class ReceberActivity : Activity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        val i = intent
        if (savedInstanceState != null || i?.action != Intent.ACTION_SEND) { finish(); return }
        Thread {
            Comprovante.recebe(applicationContext, i)
            runOnUiThread {
                startActivity(
                    Intent(this, MainActivity::class.java)
                        .setAction(Intent.ACTION_MAIN)
                        .addCategory(Intent.CATEGORY_LAUNCHER)
                        .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_SINGLE_TOP),
                )
                finish()
            }
        }.start()
    }
}
