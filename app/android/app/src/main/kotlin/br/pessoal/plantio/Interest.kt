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
 * Juros mensais e semestrais, avisados às 10h do dia em que devem cair na conta (uma vez cada).
 * O app manda os pagamentos dos próximos dois anos, com o valor estimado, sempre que os dados mudam.
 * O aviso com valor não aparece na tela bloqueada, só depois de desbloquear o celular. Se a pessoa escondeu os
 * valores no app, ele vem sem o valor.
 */
object Interest {
    const val ACTION = "br.pessoal.plantio.JUROS"
    private const val CHANNEL = "juros"
    private const val LATE = 2L // celular desligado no dia: ainda avisa até dois dias depois

    private data class Item(val id: Int, val date: LocalDate, val label: String, val amount: String?)

    private fun prefs(ctx: Context) = ctx.getSharedPreferences("juros", Context.MODE_PRIVATE)

    private fun items(ctx: Context): List<Item> = try {
        val a = JSONArray(prefs(ctx).getString("lista", "[]"))
        (0 until a.length()).map { a.getJSONObject(it) }.map {
            Item(it.getInt("id"), LocalDate.parse(it.getString("data")), it.optString("nome").ifBlank { "Um título" }, it.optString("valor").ifBlank { null })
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
            a.put(
                JSONObject().put("id", id).put("data", date)
                    .put("nome", ((m["nome"] as? String) ?: "").take(60))
                    .put("valor", ((m["valor"] as? String) ?: "").take(30)),
            )
        }
        prefs(ctx).edit().putString("lista", a.toString()).apply()
        schedule(ctx)
    }

    private fun key(it: Item) = "${it.id}:${it.date}"
    private fun notified(ctx: Context): MutableSet<String> = prefs(ctx).getStringSet("avisados", emptySet())!!.toMutableSet()

    /** O próximo aviso: às 10h do dia do pagamento, ou no próximo 10h se já passou. */
    private fun nextTime(ctx: Context, now: ZonedDateTime): ZonedDateTime? {
        val done = notified(ctx)
        val today = now.toLocalDate()
        var best: ZonedDateTime? = null
        for (it in items(ctx)) {
            if (key(it) in done) continue
            var t = it.date.atTime(10, 0).atZone(now.zone)
            if (!t.isAfter(now)) {
                t = today.atTime(10, 0).atZone(now.zone)
                if (!t.isAfter(now)) t = t.plusDays(1)
            }
            if (t.toLocalDate().isAfter(it.date.plusDays(LATE))) continue
            if (best == null || t.isBefore(best)) best = t
        }
        return best
    }

    private fun pending(ctx: Context) = PendingIntent.getBroadcast(
        ctx, 11, Intent(ctx, ReminderReceiver::class.java).setAction(ACTION),
        PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT,
    )

    fun schedule(ctx: Context) {
        val next = nextTime(ctx, ZonedDateTime.now())
        val am = ctx.getSystemService(AlarmManager::class.java)
        if (next == null) am.cancel(pending(ctx))
        else am.setAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, next.toInstant().toEpochMilli(), pending(ctx))
    }

    /** O alarme tocou: um aviso para cada título que paga juros hoje (ou pagou com o celular desligado). */
    fun check(ctx: Context) {
        val today = LocalDate.now()
        val done = notified(ctx)
        val list = items(ctx)
        for (it in list) {
            val days = ChronoUnit.DAYS.between(it.date, today)
            if (days !in 0..LATE || key(it) in done) continue
            post(ctx, it, days)
            done.add(key(it))
        }
        val keys = list.map { key(it) }.toSet()
        prefs(ctx).edit().putStringSet("avisados", done.filter { it in keys }.toSet()).apply()
        schedule(ctx)
    }

    private fun post(ctx: Context, it: Item, days: Long) {
        val nm = ctx.getSystemService(NotificationManager::class.java)
        nm.createNotificationChannel(NotificationChannel(CHANNEL, "Juros na conta", NotificationManager.IMPORTANCE_DEFAULT).apply {
            description = "Avisa no dia em que os juros mensais ou semestrais devem cair na conta"
        })
        val open = PendingIntent.getActivity(
            ctx, 12,
            Intent(ctx, MainActivity::class.java).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_SINGLE_TOP),
            PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT,
        )
        val title = when (days) {
            0L -> "Hoje devem cair juros na sua conta"
            1L -> "Ontem devem ter caído juros na sua conta"
            else -> "Há $days dias devem ter caído juros na sua conta"
        }
        val text = if (it.amount == null) it.label else "${it.label}: cerca de ${it.amount}, já sem imposto."
        fun builder() = Notification.Builder(ctx, CHANNEL)
            .setSmallIcon(R.drawable.ic_stat_plantio)
            .setColor(0xFF0F2340.toInt())
            .setContentIntent(open)
            .setAutoCancel(true)
        val b = builder().setContentTitle(title).setContentText(text).setStyle(Notification.BigTextStyle().bigText(text))
        if (it.amount == null) {
            b.setVisibility(Notification.VISIBILITY_PRIVATE)
                .setPublicVersion(builder().setContentTitle("Aviso do Plantio").setContentText("Abra o app para ver.").build())
        } else {
            b.setVisibility(Notification.VISIBILITY_SECRET) // tem valor: nada na tela bloqueada
        }
        nm.notify(60000 + it.id % 10000, b.build())
    }
}
