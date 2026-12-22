package br.pessoal.plantio

import android.content.Context
import android.content.Intent
import android.net.Uri
import android.security.keystore.KeyGenParameterSpec
import android.security.keystore.KeyProperties
import android.util.Base64
import java.io.FileNotFoundException
import java.io.IOException
import java.security.KeyStore
import javax.crypto.Cipher
import javax.crypto.KeyGenerator
import javax.crypto.SecretKey
import javax.crypto.spec.GCMParameterSpec

/**
 * Cópia automática: um arquivo que a pessoa criou uma vez (no Drive, por exemplo) e que o app regrava quando algo muda.
 * O arquivo já chega aqui criptografado com a senha dela. A senha não fica guardada: fica a chave tirada dela,
 * trancada pelo cofre do Android (Keystore), que não sai deste aparelho nem vai no backup do celular.
 * O app só tem acesso a esse arquivo, a mais nada do Drive.
 */
object CopiaAuto {
    private const val COFRE = "plantio_copia"
    private const val FLAGS = Intent.FLAG_GRANT_READ_URI_PERMISSION or Intent.FLAG_GRANT_WRITE_URI_PERMISSION

    /** O arquivo sumiu ou o acesso a ele acabou: só a pessoa resolve, escolhendo o lugar de novo. */
    class Perdida : Exception("O arquivo da cópia não está mais lá.")

    private fun prefs(ctx: Context) = ctx.getSharedPreferences("copia_auto", Context.MODE_PRIVATE)
    private fun uri(ctx: Context) = prefs(ctx).getString("uri", null)?.let(Uri::parse)

    /** null: desligada. */
    fun estado(ctx: Context): Map<String, Any?>? {
        val u = uri(ctx) ?: return null
        val p = prefs(ctx)
        return mapOf(
            "onde" to onde(ctx, u), "local" to local(u), "ultima" to p.getString("ultima", null), "marca" to p.getString("marca", null),
            "falha_desde" to p.getString("falha_desde", null), "perdida" to (p.getBoolean("perdida", false) || !temAcesso(ctx, u)),
        )
    }

    private fun temAcesso(ctx: Context, u: Uri) = ctx.contentResolver.persistedUriPermissions.any { it.uri == u && it.isWritePermission }

    private fun local(u: Uri) = u.authority in setOf(
        "com.android.externalstorage.documents", "com.android.providers.downloads.documents", "com.android.providers.media.documents",
    )

    private fun onde(ctx: Context, u: Uri): String {
        if (local(u)) return "neste celular"
        val a = u.authority ?: return "no lugar escolhido"
        if (a.startsWith("com.google.android.apps.docs")) return "no Google Drive"
        return try {
            val pm = ctx.packageManager
            val info = pm.resolveContentProvider(a, 0)!!.applicationInfo
            "em ${pm.getApplicationLabel(info)}"
        } catch (_: Exception) {
            "no lugar escolhido"
        }
    }

    /** A pessoa acabou de criar o arquivo: grava a primeira cópia e só então passa a usar este lugar. */
    fun comeca(ctx: Context, novo: Uri, bytes: ByteArray, chave: String, marca: String, dia: String): Map<String, Any?>? {
        ctx.contentResolver.takePersistableUriPermission(novo, FLAGS) // sem acesso permanente, falha aqui e nada muda
        val antigo = uri(ctx)
        try {
            escreve(ctx, novo, bytes)
            grava(ctx, chave, marca, dia, novo)
        } catch (e: Exception) {
            if (novo != antigo) solta(ctx, novo)
            throw e
        }
        if (antigo != null && antigo != novo) solta(ctx, antigo)
        return estado(ctx)
    }

    /** Regrava a cópia. [chave]: só quando a senha mudou. */
    fun atualiza(ctx: Context, bytes: ByteArray, chave: String?, marca: String, dia: String): Map<String, Any?>? {
        val u = uri(ctx) ?: return null
        try {
            if (!temAcesso(ctx, u)) throw Perdida()
            try {
                escreve(ctx, u, bytes)
            } catch (e: SecurityException) {
                throw Perdida()
            } catch (e: FileNotFoundException) {
                if (local(u)) throw Perdida() // no Drive pode ser só falta de internet
                throw e
            }
        } catch (e: Exception) {
            val p = prefs(ctx)
            val ed = p.edit().putBoolean("perdida", e is Perdida)
            if (p.getString("falha_desde", null) == null) ed.putString("falha_desde", dia)
            ed.commit()
            throw e
        }
        grava(ctx, chave, marca, dia, null)
        return estado(ctx)
    }

    private fun grava(ctx: Context, chave: String?, marca: String, dia: String, novo: Uri?) {
        val ed = prefs(ctx).edit().putString("marca", marca).putString("ultima", dia).remove("falha_desde").remove("perdida")
        if (chave != null) ed.putString("chave", tranca(chave))
        if (novo != null) ed.putString("uri", novo.toString())
        if (!ed.commit()) throw IOException("Sem espaço no celular.")
    }

    fun chave(ctx: Context): String? = prefs(ctx).getString("chave", null)?.let(::destranca)

    /** Para de copiar. O arquivo fica onde está: ainda serve para restaurar. */
    fun desliga(ctx: Context) {
        uri(ctx)?.let { solta(ctx, it) }
        prefs(ctx).edit().clear().commit()
        try {
            KeyStore.getInstance("AndroidKeyStore").apply { load(null) }.deleteEntry(COFRE)
        } catch (_: Exception) { /* sem a chave trancada, o cofre vazio não abre nada */ }
    }

    private fun solta(ctx: Context, u: Uri) = try {
        ctx.contentResolver.releasePersistableUriPermission(u, FLAGS)
    } catch (_: SecurityException) { /* o acesso já tinha acabado */ }

    private fun escreve(ctx: Context, u: Uri, bytes: ByteArray) {
        // "wt" apaga o que sobraria de uma cópia maior; alguns apps só aceitam "rwt"
        val out = try {
            ctx.contentResolver.openOutputStream(u, "wt")
        } catch (e: SecurityException) {
            throw e
        } catch (e: Exception) {
            try { ctx.contentResolver.openOutputStream(u, "rwt") } catch (_: Exception) { throw e }
        } ?: throw IOException("O lugar escolhido não deixou gravar.")
        out.use { it.write(bytes); it.flush() }
    }

    // --- o cofre do Android ---

    private fun cofre(): SecretKey {
        val ks = KeyStore.getInstance("AndroidKeyStore").apply { load(null) }
        (ks.getKey(COFRE, null) as? SecretKey)?.let { return it }
        return KeyGenerator.getInstance(KeyProperties.KEY_ALGORITHM_AES, "AndroidKeyStore").run {
            init(
                KeyGenParameterSpec.Builder(COFRE, KeyProperties.PURPOSE_ENCRYPT or KeyProperties.PURPOSE_DECRYPT)
                    .setBlockModes(KeyProperties.BLOCK_MODE_GCM)
                    .setEncryptionPaddings(KeyProperties.ENCRYPTION_PADDING_NONE)
                    .setKeySize(256)
                    .build(),
            )
            generateKey()
        }
    }

    private fun tranca(s: String): String {
        val c = Cipher.getInstance("AES/GCM/NoPadding").apply { init(Cipher.ENCRYPT_MODE, cofre()) }
        return Base64.encodeToString(c.iv + c.doFinal(s.toByteArray()), Base64.NO_WRAP)
    }

    private fun destranca(s: String): String {
        val b = Base64.decode(s, Base64.NO_WRAP)
        val c = Cipher.getInstance("AES/GCM/NoPadding").apply { init(Cipher.DECRYPT_MODE, cofre(), GCMParameterSpec(128, b, 0, 12)) }
        return String(c.doFinal(b, 12, b.size - 12))
    }
}
