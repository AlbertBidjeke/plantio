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
import java.time.MonthDay
import java.time.ZonedDateTime
import java.time.temporal.ChronoUnit

/**
 * Aniversários das pessoas queridas, avisados às 9h: uma semana antes e no dia, todo ano, sem precisar abrir o app.
 * A tela bloqueada só mostra "Um aniversário está chegando" (o nome aparece com o celular desbloqueado).
 */
object Birthdays {
    const val ACTION = "br.pessoal.plantio.ANIVERSARIO"
    private const val CHANNEL = "aniversarios"
    private val stages = listOf(7L, 0L)

    private data class Item(val id: Int, val day: MonthDay, val name: String) {
        /** O próximo a partir de [from]; 29 de fevereiro cai no dia 28 nos anos sem o 29 (é o que o atYear faz). */
        fun next(from: LocalDate): LocalDate = day.atYear(from.year).let { if (it.isBefore(from)) day.atYear(from.year + 1) else it }
    }

    private fun prefs(ctx: Context) = ctx.getSharedPreferences("aniversarios", Context.MODE_PRIVATE)

    private fun items(ctx: Context): List<Item> = try {
        val a = JSONArray(prefs(ctx).getString("lista", "[]"))
        (0 until a.length()).map { a.getJSONObject(it) }.map { Item(it.getInt("id"), MonthDay.parse("--" + it.getString("dia")), it.optString("nome")) }
    } catch (_: Exception) {
        emptyList()
    }

    fun hasAny(ctx: Context) = items(ctx).isNotEmpty()

    fun set(ctx: Context, list: List<Map<String, Any?>>) {
        val a = JSONArray()
        for (m in list) {
            val id = (m["id"] as? Number)?.toInt() ?: continue
            val day = m["dia"] as? String ?: continue
            if (runCatching { MonthDay.parse("--$day") }.isFailure) continue
            a.put(JSONObject().put("id", id).put("dia", day).put("nome", ((m["nome"] as? String) ?: "").take(40)))
        }
        prefs(ctx).edit().putString("lista", a.toString()).apply()
        schedule(ctx)
    }

    private fun key(it: Item, date: LocalDate, stage: Long) = "${it.id}:$date:$stage"
    private fun notified(ctx: Context): MutableSet<String> = prefs(ctx).getStringSet("avisados", emptySet())!!.toMutableSet()

    /** O próximo aviso: às 9h do dia do estágio, ou no próximo 9h se ele já passou e o aniversário ainda não. */
    private fun nextTime(ctx: Context, now: ZonedDateTime): ZonedDateTime? {
        val done = notified(ctx)
        val today = now.toLocalDate()
        var best: ZonedDateTime? = null
        for (it in items(ctx)) {
            // este aniversário e o do ano que vem (para quando os avisos deste já saíram)
            val first = it.next(today)
            for (date in listOf(first, it.next(first.plusDays(1)))) {
                for (s in stages) {
                    if (key(it, date, s) in done) continue
                    var t = date.minusDays(s).atTime(9, 0).atZone(now.zone)
                    if (!t.isAfter(now)) {
                        t = today.atTime(9, 0).atZone(now.zone)
                        if (!t.isAfter(now)) t = t.plusDays(1)
                    }
                    if (t.toLocalDate().isAfter(date)) continue
                    if (best == null || t.isBefore(best)) best = t
                }
            }
        }
        return best
    }

    private fun pending(ctx: Context) = PendingIntent.getBroadcast(
        ctx, 9, Intent(ctx, ReminderReceiver::class.java).setAction(ACTION),
        PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT,
    )

    fun schedule(ctx: Context) {
        val next = nextTime(ctx, ZonedDateTime.now())
        val am = ctx.getSystemService(AlarmManager::class.java)
        if (next == null) am.cancel(pending(ctx))
        else am.setAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, next.toInstant().toEpochMilli(), pending(ctx))
    }

    /** O alarme tocou: um aviso por pessoa em cada estágio. */
    fun check(ctx: Context) {
        val today = LocalDate.now()
        val done = notified(ctx)
        val list = items(ctx)
        for (it in list) {
            val date = it.next(today)
            val days = ChronoUnit.DAYS.between(today, date)
            val due = stages.filter { s -> days <= s }
            if (due.none { s -> key(it, date, s) !in done }) continue
            post(ctx, it, days)
            due.forEach { s -> done.add(key(it, date, s)) }
        }
        // guarda só o que ainda importa: os avisos do próximo aniversário de cada um
        val keys = list.flatMap { i -> stages.map { s -> key(i, i.next(today), s) } }.toSet()
        prefs(ctx).edit().putStringSet("avisados", done.filter { it in keys }.toSet()).apply()
        schedule(ctx)
    }

    private fun post(ctx: Context, it: Item, days: Long) {
        val nm = ctx.getSystemService(NotificationManager::class.java)
        nm.createNotificationChannel(NotificationChannel(CHANNEL, "Aniversários", NotificationManager.IMPORTANCE_DEFAULT).apply {
            description = "Avisa uma semana antes e no dia do aniversário das pessoas que você cadastrou"
        })
        val open = PendingIntent.getActivity(
            ctx, 10,
            Intent(ctx, MainActivity::class.java).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_SINGLE_TOP),
            PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT,
        )
        fun builder() = Notification.Builder(ctx, CHANNEL)
            .setSmallIcon(R.drawable.ic_stat_plantio)
            .setColor(0xFF0F2340.toInt())
            .setContentIntent(open)
            .setAutoCancel(true)
        val public = builder().setContentTitle("Um aniversário está chegando").setContentText("Abra o app para ver.").build()
        val n = builder()
            .setContentTitle(
                when (days) {
                    0L -> "Hoje é aniversário de ${it.name}"
                    1L -> "Amanhã é aniversário de ${it.name}"
                    else -> "Aniversário de ${it.name} em $days dias"
                },
            )
            .setContentText(if (days == 0L) "Que tal dar os parabéns?" else "Ainda dá tempo de escolher o presente.")
            .setVisibility(Notification.VISIBILITY_PRIVATE)
            .setPublicVersion(public)
            .build()
        nm.notify(50000 + it.id % 10000, n)
    }
}
