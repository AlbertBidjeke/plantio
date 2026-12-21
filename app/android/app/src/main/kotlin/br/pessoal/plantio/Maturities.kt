package br.pessoal.plantio

import android.app.AlarmManager
import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import org.json.JSONArray
import org.json.JSONObject
import java.time.LocalDate
import java.time.ZonedDateTime
import java.time.temporal.ChronoUnit

/**
 * Vencimento dos títulos, avisado às 10h: 30 dias, 7 dias e 1 dia antes (uma vez cada).
 * O app manda a lista (id, data, nome) sempre que os dados mudam. Nenhum valor vai para a notificação,
 * e a tela bloqueada só mostra "Um título vai vencer" (o nome aparece com o celular desbloqueado).
 */
object Maturities {
    const val ACTION = "br.pessoal.plantio.VENCIMENTO"
    private const val CHANNEL = "vencimentos"
    private val stages = listOf(30L, 7L, 1L)

    private data class Item(val id: Int, val date: LocalDate, val label: String)

    private fun prefs(ctx: Context) = ctx.getSharedPreferences("vencimentos", Context.MODE_PRIVATE)

    private fun items(ctx: Context): List<Item> = try {
        val a = JSONArray(prefs(ctx).getString("lista", "[]"))
        (0 until a.length()).map { a.getJSONObject(it) }.map {
            Item(it.getInt("id"), LocalDate.parse(it.getString("data")), it.optString("nome").ifBlank { "Um título" })
        }
    } catch (_: Exception) {
        emptyList()
    }

    fun hasAny(ctx: Context) = items(ctx).isNotEmpty()

    fun set(ctx: Context, list: List<Map<String, Any?>>) {
        val a = JSONArray()
        for (m in list) {
            val id = (m["id"] as? Number)?.toInt() ?: continue
            val date = m["data"] as? String ?: continue
            if (runCatching { LocalDate.parse(date) }.isFailure) continue
            a.put(JSONObject().put("id", id).put("data", date).put("nome", ((m["nome"] as? String) ?: "").take(60)))
        }
        prefs(ctx).edit().putString("lista", a.toString()).apply()
        schedule(ctx)
    }

    private fun key(it: Item, stage: Long) = "${it.id}:${it.date}:$stage"
    private fun notified(ctx: Context): MutableSet<String> = prefs(ctx).getStringSet("avisados", emptySet())!!.toMutableSet()

    /** O próximo aviso pendente: o dia do estágio às 10h, ou o próximo 10h se já passou. */
    private fun nextTime(ctx: Context, now: ZonedDateTime): ZonedDateTime? {
        val done = notified(ctx)
        var best: ZonedDateTime? = null
        for (it in items(ctx)) {
            if (it.date.isBefore(now.toLocalDate())) continue
            for (s in stages) {
                if (key(it, s) in done) continue
                var t = it.date.minusDays(s).atTime(10, 0).atZone(now.zone)
                if (t.isBefore(now)) {
                    t = now.toLocalDate().atTime(10, 0).atZone(now.zone)
                    if (!t.isAfter(now)) t = t.plusDays(1)
                }
                if (t.toLocalDate().isAfter(it.date)) continue
                if (best == null || t.isBefore(best)) best = t
            }
        }
        return best
    }

    private fun pending(ctx: Context) = PendingIntent.getBroadcast(
        ctx, 7, Intent(ctx, ReminderReceiver::class.java).setAction(ACTION),
        PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT,
    )

    fun schedule(ctx: Context) {
        val next = nextTime(ctx, ZonedDateTime.now())
        val am = ctx.getSystemService(AlarmManager::class.java)
        if (next == null) am.cancel(pending(ctx))
        else am.setAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, next.toInstant().toEpochMilli(), pending(ctx))
    }

    /** O alarme tocou: avisa o estágio mais próximo de cada título (uma vez só; os maiores que já passaram ficam marcados). */
    fun check(ctx: Context) {
        val today = LocalDate.now()
        val done = notified(ctx)
        val list = items(ctx)
        for (it in list) {
            val days = ChronoUnit.DAYS.between(today, it.date)
            if (days < 0) continue
            val due = stages.filter { days <= it }
            val pendingStages = due.filter { s -> key(it, s) !in done }
            if (pendingStages.isEmpty()) continue
            post(ctx, it, days)
            due.forEach { s -> done.add(key(it, s)) }
        }
        val keys = list.flatMap { i -> stages.map { s -> key(i, s) } }.toSet()
        prefs(ctx).edit().putStringSet("avisados", done.filter { it in keys }.toSet()).apply()
        schedule(ctx)
    }

    private fun post(ctx: Context, it: Item, days: Long) {
        val nm = ctx.getSystemService(NotificationManager::class.java)
        nm.createNotificationChannel(NotificationChannel(CHANNEL, "Vencimentos", NotificationManager.IMPORTANCE_DEFAULT).apply {
            description = "Avisa 30 dias, 7 dias e 1 dia antes de um título vencer"
        })
        val open = PendingIntent.getActivity(
            ctx, 8,
            Intent(ctx, MainActivity::class.java).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_SINGLE_TOP),
            PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT,
        )
        val whenText = when (days) {
            0L -> "hoje"
            1L -> "amanhã"
            else -> "em $days dias"
        }
        fun builder() = Notification.Builder(ctx, CHANNEL)
            .setSmallIcon(R.drawable.ic_stat_plantio)
            .setColor(0xFF0F2340.toInt())
            .setContentIntent(open)
            .setAutoCancel(true)
        val public = builder().setContentTitle("Um título vai vencer").setContentText("Abra o app para ver.").build()
        val n = builder()
            .setContentTitle("${it.label} vence $whenText")
            .setContentText("O dinheiro volta para a conta. Decida onde replantar.")
            .setVisibility(Notification.VISIBILITY_PRIVATE)
            .setPublicVersion(public)
            .build()
        nm.notify(40000 + it.id % 10000, n)
    }
}
